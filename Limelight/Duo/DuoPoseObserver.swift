//
//  DuoPoseObserver.swift
//  Moonlight
//
//  Reports whether an iPhone Duo is in tabletop pose (hinge partly open, fold horizontal)
//  and where the fold is, in this view's coordinates.
//
//  APIs (iOS 27.1), signatures checked against developer.apple.com/documentation/uikit:
//    UIHingeInteraction(updateHandler:), UIHingeInteraction.Update.hinge, UIHinge.status,
//    UIView.reservedRegions(kind:options:) -> [UIView.ReservedRegion], .frame, .isActive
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

    private var partiallyOpen = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        autoresizingMask = [.flexibleWidth, .flexibleHeight]

        if #available(iOS 27.1, *) {
            addInteraction(UIHingeInteraction { [weak self] _, update in
                guard let self else { return }
                // hinge is nil on hardware without one
                self.partiallyOpen = update.hinge?.status == .partiallyOpen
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
        if #available(iOS 27.1, *), partiallyOpen {
            // A horizontal fold is wider than it is tall
            fold = reservedRegions(kind: .division)
                .first { $0.isActive && $0.frame.width > $0.frame.height }?
                .frame ?? .zero
        }

        let tabletop = !fold.isEmpty
            && fold.minY >= Self.minimumHalfHeight
            && bounds.height - fold.maxY >= Self.minimumHalfHeight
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
