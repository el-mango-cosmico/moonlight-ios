//
//  DuoPoseObserver.swift
//  Moonlight
//
//  Reports whether an iPhone Duo is in tabletop pose (an active, horizontal fold) and
//  where the fold is, in this view's coordinates. A division region is only active while
//  the device is partly open, and Apple says not to use hinge updates for layout, so the
//  hinge is only watched for the on-screen readout.
//
//  APIs (iOS 27.1), signatures checked against developer.apple.com/documentation/uikit:
//    UIHingeInteraction(updateHandler:), UIHingeInteraction.Update.hinge, UIHinge.status,
//    UIHinge.angle, UIView.reservedRegions(kind:options:) -> [UIView.ReservedRegion],
//    .frame, .isActive, .includeInactive
//

import UIKit

/// An invisible view that must fill the view whose layout depends on the pose.
@objc final class DuoPoseObserver: UIView {
    @objc private(set) var isTabletop = false
    /// The fold, including the system's margins. Zero when not in tabletop pose.
    @objc private(set) var foldFrame = CGRect.zero
    /// Called on the main queue after `isTabletop` or `foldFrame` changes.
    @objc var onChange: (() -> Void)?

    /// Smallest usable height above and below the fold.
    private static let minimumHalfHeight: CGFloat = 200

    // For the temporary readout
    private var hingeText = "no update yet"
    private var failure = "not checked yet"
    private var geometryText = "not requested yet"
    private var orientationTaps = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        autoresizingMask = [.flexibleWidth, .flexibleHeight]

        if #available(iOS 27.1, *) {
            addInteraction(UIHingeInteraction { [weak self] _, update in
                guard let self else { return }
                // hinge is nil on hardware without one
                if let hinge = update.hinge {
                    let status: String
                    switch hinge.status {
                    case .closed: status = "closed"
                    case .partiallyOpen: status = "partiallyOpen"
                    case .fullyOpen: status = "fullyOpen"
                    default: status = "unknown"
                    }
                    self.hingeText = "\(status), \(Int((hinge.angle * 180 / .pi).rounded())) deg"
                } else {
                    self.hingeText = "nil"
                }
                self.setNeedsUpdateConstraints()
                self.setNeedsLayout()
            })
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override class var requiresConstraintBasedLayout: Bool { true }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsUpdateConstraints()
    }

    /// Has UIKit re-read the supported orientations and rotate to match the device.
    @objc func refreshOrientations() {
        guard let window else { return }
        if !UIDevice.current.isGeneratingDeviceOrientationNotifications {
            // For the readout
            UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        }
        if #available(iOS 16.0, *) {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            requestGeometry(delegateMask(window), name: "allowed")
        }
    }

    /// TEMPORARY: portrait, then upside down, then back to everything allowed
    @objc func tryNextOrientation() {
        guard let window else { return }
        if #available(iOS 16.0, *) {
            let requests: [(String, UIInterfaceOrientationMask)] = [
                ("portrait", .portrait),
                ("upside down", .portraitUpsideDown),
                ("allowed", delegateMask(window)),
            ]
            let (name, mask) = requests[orientationTaps % requests.count]
            orientationTaps += 1
            requestGeometry(mask, name: name)
        }
    }

    @available(iOS 16.0, *)
    private func requestGeometry(_ mask: UIInterfaceOrientationMask, name: String) {
        guard let scene = window?.windowScene else { return }
        // UIKit only calls back on failure
        geometryText = "\(name): no error"
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { [weak self] error in
            let message = error.localizedDescription
            DispatchQueue.main.async {
                self?.geometryText = "\(name): \(message)"
            }
        }
    }

    private func delegateMask(_ window: UIWindow) -> UIInterfaceOrientationMask {
        let app = UIApplication.shared
        return app.delegate?.application?(app, supportedInterfaceOrientationsFor: window) ?? .all
    }

    /// TEMPORARY: who allows which orientations (P portrait, U upside down, L and R landscape)
    private func orientationLines(_ window: UIWindow) -> [String] {
        func letters(_ mask: UIInterfaceOrientationMask) -> String {
            let all: [(UIInterfaceOrientationMask, String)] = [
                (.portrait, "P"), (.portraitUpsideDown, "U"), (.landscapeLeft, "L"), (.landscapeRight, "R"),
            ]
            return all.filter { mask.contains($0.0) }.map { $0.1 }.joined()
        }
        func line(_ role: String, _ controller: UIViewController) -> String {
            "\(role) \(type(of: controller)): \(letters(controller.supportedInterfaceOrientations))"
        }

        var lines = ["app delegate: \(letters(delegateMask(window)))"]
        // The stream's controller and its containers, ending at the root
        var responder: UIResponder? = next
        while let current = responder {
            if let controller = current as? UIViewController {
                lines.append(line("vc", controller))
            }
            responder = current.next
        }
        var presented = window.rootViewController?.presentedViewController
        while let controller = presented {
            lines.append(line("presented", controller))
            presented = controller.presentedViewController
        }
        // Raw UIDeviceOrientation: how the phone is held
        lines.append("device orientation \(UIDevice.current.orientation.rawValue)")
        lines.append("geometry request \(geometryText)")
        return lines
    }

    /// TEMPORARY: what the tabletop check sees, shown on screen for the next device run
    @objc func readout() -> String {
        func size(_ value: CGSize) -> String {
            "\(Int(value.width.rounded()))x\(Int(value.height.rounded()))"
        }
        func sizeClass(_ value: UIUserInterfaceSizeClass) -> String {
            value == .regular ? "regular" : value == .compact ? "compact" : "unspecified"
        }

        var lines = ["view \(size(bounds.size))"]
        if let window, let scene = window.windowScene {
            let orientation = scene.effectiveGeometry.interfaceOrientation
            lines.append("window \(size(window.bounds.size)), \(orientation.isPortrait ? "portrait" : "landscape") (\(orientation.rawValue))")
            lines.append("screen \(size(scene.screen.bounds.size)), native \(size(scene.screen.nativeBounds.size))")
            lines += orientationLines(window)
        }
        lines.append("size class h \(sizeClass(traitCollection.horizontalSizeClass)), v \(sizeClass(traitCollection.verticalSizeClass))")
        lines.append("hinge \(hingeText)")
        if #available(iOS 27.1, *) {
            let kinds: [(String, UIView.ReservedRegion.Kind)] = [("division", .division), ("occlusion", .occlusion)]
            for (name, kind) in kinds {
                let regions = reservedRegions(kind: kind, options: .includeInactive)
                if regions.isEmpty {
                    lines.append("\(name): none")
                }
                for region in regions {
                    let frame = region.frame
                    lines.append("\(name) \(region.isActive ? "active" : "inactive") x \(Int(frame.minX)) y \(Int(frame.minY)) \(size(frame.size))")
                }
            }
        }
        lines.append(isTabletop ? "tabletop YES" : "tabletop NO: \(failure)")
        return lines.joined(separator: "\n")
    }

    // UIKit tracks reserved regions read here and calls this again when they change
    override func updateConstraints() {
        evaluate()
        super.updateConstraints()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        evaluate()
    }

    private func evaluate() {
        var fold = CGRect.zero
        var failed = "needs iOS 27.1"
        if #available(iOS 27.1, *) {
            // Read on every pass, so UIKit tracks the regions and calls us when they change
            let active = reservedRegions(kind: .division).filter { $0.isActive }
            // A horizontal fold is wider than it is tall
            fold = active.first { $0.frame.width > $0.frame.height }?.frame ?? .zero
            failed = active.isEmpty ? "no active division region" : "the fold is vertical"
        }

        var tabletop = !fold.isEmpty
        if tabletop {
            let above = fold.minY
            let below = bounds.height - fold.maxY
            tabletop = above >= Self.minimumHalfHeight && below >= Self.minimumHalfHeight
            failed = tabletop ? "" : "\(Int(above)) pt above and \(Int(below)) pt below the fold, need \(Int(Self.minimumHalfHeight))"
        }
        failure = failed
        if !tabletop {
            fold = .zero
        }

        guard tabletop != isTabletop || fold != foldFrame else { return }
        isTabletop = tabletop
        foldFrame = fold

        // Don't change the layout from inside a layout or constraint pass
        DispatchQueue.main.async { [weak self] in
            self?.onChange?()
        }
    }
}
