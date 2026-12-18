//
//  DuoPoseObserver.swift
//  Moonlight
//
//  Reports whether an iPhone Duo is half folded like a laptop, where the fold is, and which
//  way to turn the layout so the video is on the half that stands up. This does not depend
//  on iOS rotating the interface: with a fold that runs top to bottom in the window, the
//  owner turns the layout a quarter turn itself.
//
//  An active division region means the device is partly open. CoreMotion gravity says
//  laptop or book, and which half is up. Setting deviceMotionBody to this view (iOS 27.0)
//  makes CoreMotion report gravity along this view's own axes, so nothing here has to know
//  where the sensor is mounted relative to the window.
//
//  APIs, checked against developer.apple.com: UIHingeInteraction(updateHandler:),
//  UIView.reservedRegions(kind:options:), UIView.ReservedRegion.frame and .isActive,
//  CMMotionManager.deviceMotionBody, CMDeviceMotion.gravity
//

import CoreMotion
import UIKit

/// An invisible view that must fill the view whose layout depends on the pose, and must
/// never be transformed itself, because gravity is measured along its axes.
@objc final class DuoPoseObserver: UIView {
    @objc private(set) var isTabletop = false
    /// The fold, including the system's margins. Zero when not in tabletop pose.
    @objc private(set) var foldFrame = CGRect.zero
    /// Quarter turns clockwise that put the video at the top of the layout on the right half:
    /// 0 top, 1 right, 2 bottom, 3 left.
    @objc private(set) var videoTurns = 0
    /// Gravity and the chosen pose, nil unless the device is partly folded
    @objc private(set) var statusLine: String?
    /// Called on the main queue after `isTabletop`, `foldFrame` or `videoTurns` changes
    @objc var onChange: (() -> Void)?
    /// Called on the main queue after `statusLine` changes
    @objc var onStatus: (() -> Void)?

    /// What gravity says about a partly folded device
    private struct Pose: Equatable {
        /// The fold is upright, so there is no half that stands up
        var book: Bool
        /// The video goes on the right or bottom half instead of the left or top one
        var far: Bool
    }

    /// Smallest usable size of each half
    private static let minimumHalfSize: CGFloat = 200
    private static let swapKey = "DuoSwapHalves"
    private static let updateInterval: TimeInterval = 0.1
    /// Readings in a row before a new pose replaces the current one, about half a second
    private static let samplesToChange = 5

    private let motion = CMMotionManager()
    private var gravity: CMAcceleration?
    private var vertical = false
    private var pose: Pose?
    private var candidate: Pose?
    private var candidateCount = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        autoresizingMask = [.flexibleWidth, .flexibleHeight]

        if #available(iOS 27.1, *) {
            // Apple says not to lay out from hinge updates, so they only trigger a new pass
            addInteraction(UIHingeInteraction { [weak self] _, _ in
                self?.setNeedsUpdateConstraints()
                self?.setNeedsLayout()
            })
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override class var requiresConstraintBasedLayout: Bool { true }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            setMotionActive(false)
        }
        setNeedsUpdateConstraints()
    }

    /// Has UIKit re-read the supported orientations. A landscape lock picked up on the outer
    /// display can otherwise stick on the inner one.
    @objc func refreshOrientations() {
        guard let window, let scene = window.windowScene else { return }
        if #available(iOS 16.0, *) {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            let app = UIApplication.shared
            let mask = app.delegate?.application?(app, supportedInterfaceOrientationsFor: window) ?? .all
            // A refusal is fine: the layout does not depend on the interface rotating
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        }
    }

    /// Puts the video on the other half, and remembers that for next time
    @objc func swapHalves() {
        let defaults = UserDefaults.standard
        defaults.set(!defaults.bool(forKey: Self.swapKey), forKey: Self.swapKey)
        evaluate()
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

    private func setMotionActive(_ active: Bool) {
        guard active != motion.isDeviceMotionActive else { return }

        if !active {
            motion.stopDeviceMotionUpdates()
            if #available(iOS 27.0, *) {
                motion.deviceMotionBody = nil
            }
            gravity = nil
            pose = nil
            candidate = nil
            return
        }

        guard motion.isDeviceMotionAvailable else { return }
        if #available(iOS 27.0, *) {
            motion.deviceMotionBody = self
        }
        motion.deviceMotionUpdateInterval = Self.updateInterval
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let data, self.motion.isDeviceMotionActive else { return }
            self.gravity = data.gravity
            self.updatePose()
            self.evaluate()
        }
    }

    /// Reads the pose from gravity. CoreMotion's y axis points up this view, x to its right.
    /// Ambiguous readings keep what we had, and never count as a book: splitting a stream
    /// that didn't need it is easier to live with than not splitting one that did.
    private func updatePose() {
        guard let gravity else { return }

        // Along the fold, and across it towards the right or bottom half
        let along = abs(vertical ? gravity.y : gravity.x)
        let across = vertical ? gravity.x : -gravity.y

        let wasBook = pose?.book ?? false
        let book = wasBook
            ? along > 0.6 && along > 1.5 * abs(across)
            : along > 0.75 && along > 2 * abs(across)

        // In a laptop pose the half that stands up is opposite where gravity points. A half
        // lying nearly flat gives a small reading that says nothing.
        var far = pose?.far ?? false
        if across > 0.4 {
            far = false
        } else if across < -0.4 {
            far = true
        }

        let next = Pose(book: book, far: far)
        if pose == nil || next == pose {
            pose = next
            candidate = nil
            return
        }
        if next != candidate {
            candidate = next
            candidateCount = 0
        }
        candidateCount += 1
        if candidateCount >= Self.samplesToChange {
            pose = next
            candidate = nil
        }
    }

    private func evaluate() {
        var division: CGRect?
        if #available(iOS 27.1, *) {
            // Read on every pass, so UIKit tracks the regions and calls us when they change
            division = reservedRegions(kind: .division).first { $0.isActive }?.frame
        }

        var tabletop = false
        var fold = CGRect.zero
        var turns = videoTurns
        var status: String?

        if let division, window != nil {
            let isVertical = division.height > division.width
            if isVertical != vertical {
                // The interface rotated. The last reading is along the old axes, so wait
                // for the next one.
                vertical = isVertical
                gravity = nil
                pose = nil
                candidate = nil
            }
            setMotionActive(true)

            let before = isVertical ? division.minX : division.minY
            let after = isVertical ? bounds.width - division.maxX : bounds.height - division.maxY
            let book = pose?.book ?? false
            var chosen = book ? "book, full screen" : "halves too small, full screen"

            if !book && before >= Self.minimumHalfSize && after >= Self.minimumHalfSize {
                tabletop = true
                fold = division

                let swapped = UserDefaults.standard.bool(forKey: Self.swapKey)
                let far = (pose?.far ?? false) != swapped
                turns = isVertical ? (far ? 1 : 3) : (far ? 2 : 0)

                let side = ["top", "right", "bottom", "left"][turns]
                chosen = "laptop, video \(side)\(swapped ? " (swapped)" : "")"
            }

            let reading = gravity.map { String(format: "g %+.1f %+.1f %+.1f", $0.x, $0.y, $0.z) } ?? "g none"
            status = "\(reading) · \(chosen)"
        } else {
            setMotionActive(false)
        }

        let layoutChanged = tabletop != isTabletop || fold != foldFrame || turns != videoTurns
        let statusChanged = status != statusLine
        guard layoutChanged || statusChanged else { return }
        isTabletop = tabletop
        foldFrame = fold
        videoTurns = turns
        statusLine = status

        // Don't change the layout from inside a layout or constraint pass
        DispatchQueue.main.async { [weak self] in
            if layoutChanged {
                self?.onChange?()
            }
            if statusChanged {
                self?.onStatus?()
            }
        }
    }
}
