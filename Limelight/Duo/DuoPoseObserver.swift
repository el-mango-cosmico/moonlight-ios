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
//  laptop or book. Setting deviceMotionBody to this view (iOS 27.0) makes CoreMotion report
//  gravity along this view's own axes, so nothing here has to know how the sensor's axes
//  map to the window.
//
//  Gravity describes only the half that holds the motion sensor. If it runs clearly across
//  the fold, that half is standing and gets the video. If not, that half lies flat and the
//  video goes on the other one. Which side the sensor is on is learned while it stands.
//
//  Once split, the layout stays when the phone is opened flat. It ends when the phone is
//  turned (gravity no longer points from the video to the controls), closed, or the stream
//  ends. The rotation lock also ignores turning.
//
//  APIs, checked against developer.apple.com: UIHingeInteraction(updateHandler:),
//  UIHingeInteraction.Update.hinge, UIHinge.angle and .status,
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
    /// Keeps the split as it is, however the phone is turned
    @objc private(set) var isLocked = false
    /// Swapping halves corrects a wrong guess, so it needs a folded, unlocked phone
    @objc private(set) var canSwap = false
    /// Called on the main queue after any of the above changes
    @objc var onChange: (() -> Void)?

    /// What gravity says about a partly folded device
    private struct Pose: Equatable {
        /// The fold is upright, so there is no half that stands up
        var book: Bool
        /// The half holding the motion sensor is the one standing up
        var standing: Bool
        /// The video goes on the right or bottom half instead of the left or top one
        var far: Bool
    }

    /// Smallest usable size of each half
    private static let minimumHalfSize: CGFloat = 200
    /// Set by the swap button when gravity's left and right turn out to be reversed
    private static let reverseKey = "DuoGravityReversed"
    /// Which side the motion sensor's half is on, for a landscapeLeft interface
    private static let sensorKey = "DuoSensorFar"
    private static let updateInterval: TimeInterval = 0.1
    /// Readings in a row before a new pose replaces the current one, about half a second
    private static let samplesToChange = 5
    /// Past this hinge angle the phone is being opened flat. The standing half tips back,
    /// which must not look like the halves trading places.
    private static let openAngle = CGFloat.pi * 3 / 4

    private let motion = CMMotionManager()
    private var gravity: CMAcceleration?
    private var vertical = false
    private var pose: Pose?
    private var candidate: Pose?
    private var candidateCount = 0
    private var hingeAngle: CGFloat = 0
    private var hingeClosed = false
    private var hingeFullyOpen = false
    /// Our size while folded and split. Closing the phone moves us to a screen of another size.
    private var splitSize = CGSize.zero
    /// Readings in a row that show a flat phone has been turned away from the split
    private var turnedCount = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        autoresizingMask = [.flexibleWidth, .flexibleHeight]

        if #available(iOS 27.1, *) {
            // Apple says not to lay out from hinge updates, so they only trigger a new pass
            addInteraction(UIHingeInteraction { [weak self] _, update in
                self?.hingeAngle = update.hinge?.angle ?? 0
                self?.hingeClosed = update.hinge?.status == .closed
                self?.hingeFullyOpen = update.hinge?.status == .fullyOpen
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

    /// Freezes the split against turning, or releases it
    @objc func toggleLock() {
        guard isTabletop else { return }
        isLocked.toggle()
        turnedCount = 0
        evaluate()
        // Called from a button, not a layout pass, and the layout itself may not change
        onChange?()
    }

    /// Puts the video on the other half, and remembers what was wrong. Only for a fold that
    /// runs top to bottom in the window; otherwise the interface has already rotated to match.
    @objc func swapHalves() {
        guard var current = pose, vertical, canSwap else { return }
        current.far.toggle()
        if current.standing {
            // Gravity pointed the wrong way
            let defaults = UserDefaults.standard
            defaults.set(!defaults.bool(forKey: Self.reverseKey), forKey: Self.reverseKey)
            sensorFar = current.far
        } else {
            // The sensor is in the other half
            sensorFar = !current.far
        }
        pose = current
        candidate = nil
        evaluate()
    }

    /// Whether the motion sensor's half is the right one. It is one physical half, so turning
    /// the interface half way round moves it to the other side of the view.
    private var sensorFar: Bool {
        get { UserDefaults.standard.bool(forKey: Self.sensorKey) != interfaceFlipped }
        set { UserDefaults.standard.set(newValue != interfaceFlipped, forKey: Self.sensorKey) }
    }

    private var interfaceFlipped: Bool {
        window?.windowScene?.effectiveGeometry.interfaceOrientation == .landscapeRight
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
            self.gravityChanged()
        }
    }

    private var activeDivision: CGRect? {
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division).first { $0.isActive }?.frame
        }
        return nil
    }

    private func gravityChanged() {
        guard !isLocked else { return }

        if activeDivision == nil || hingeFullyOpen {
            // Opened flat: turning the phone is the only thing that ends the split
            candidate = nil
            turnedCount = isTurnedAway ? turnedCount + 1 : 0
            if turnedCount >= Self.samplesToChange {
                pose = nil
            }
        } else {
            turnedCount = 0
            if isTabletop && pose != nil && hingeAngle > Self.openAngle && !isTurnedAway {
                candidate = nil
            } else {
                updatePose()
            }
        }
        evaluate()
    }

    /// Gravity clearly disagrees with the video being on the upper half. A phone lying nearly
    /// flat says nothing either way.
    private var isTurnedAway: Bool {
        guard let gravity else { return false }
        let size = hypot(gravity.x, gravity.y)
        guard size > 0.6 else { return false }

        // Which way is down for this layout, from the video towards the controls, along
        // this view's axes (x right, y up) for 0 to 3 quarter turns
        let downs: [(x: Double, y: Double)] = [(0, -1), (-1, 0), (0, 1), (1, 0)]
        let down = downs[videoTurns]
        let reversed = videoTurns % 2 != 0 && UserDefaults.standard.bool(forKey: Self.reverseKey)
        let agreement = (gravity.x * down.x + gravity.y * down.y) / size

        // More than 60 degrees off
        return (reversed ? -agreement : agreement) < 0.5
    }

    private static func turns(vertical: Bool, far: Bool) -> Int {
        vertical ? (far ? 1 : 3) : (far ? 2 : 0)
    }

    /// Reads the pose from gravity. CoreMotion's y axis points up this view, x to its right.
    /// Ambiguous readings never count as a book: splitting a stream that didn't need it is
    /// easier to live with than not splitting one that did.
    private func updatePose() {
        guard let gravity else { return }

        // Along the fold, and across it towards the right or bottom half
        let along = abs(vertical ? gravity.y : gravity.x)
        let across = vertical ? gravity.x : -gravity.y

        let wasBook = pose?.book ?? false
        let book = wasBook
            ? along > 0.6 && along > 1.5 * abs(across)
            : along > 0.75 && along > 2 * abs(across)

        let standing = abs(across) > ((pose?.standing ?? false) ? 0.5 : 0.6)
        let far: Bool
        if !vertical {
            // The interface has rotated to match, so the top half stands. Only turn over if
            // gravity clearly says the window is upside down, as with Rotation Lock on.
            far = across < -0.75
        } else if standing {
            // A standing half is opposite where gravity points
            far = (across < 0) != UserDefaults.standard.bool(forKey: Self.reverseKey)
        } else {
            far = !sensorFar
        }

        let next = Pose(book: book, standing: standing, far: far)
        if pose == nil {
            adopt(next)
            return
        }
        if next == pose {
            candidate = nil
            return
        }
        if next != candidate {
            candidate = next
            candidateCount = 0
        }
        candidateCount += 1
        if candidateCount >= Self.samplesToChange {
            adopt(next)
        }
    }

    private func adopt(_ next: Pose) {
        pose = next
        candidate = nil
        if vertical && next.standing && !next.book {
            sensorFar = next.far
        }
    }

    private func evaluate() {
        // Read on every pass, so UIKit tracks the regions and calls us when they change
        let division = activeDivision

        var tabletop = false
        var fold = CGRect.zero
        var turns = videoTurns

        // The split made so far, if it can outlast the fold
        let kept = isTabletop && window != nil && !hingeClosed && bounds.size == splitSize ? pose : nil

        // Fully open is not folded, whether or not a division region is still reported
        let flat = division == nil || hingeFullyOpen

        if let kept, isLocked || flat {
            tabletop = true
            fold = foldFrame
            turns = Self.turns(vertical: vertical, far: kept.far)
        } else if let division, !flat, window != nil {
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

            if !book && before >= Self.minimumHalfSize && after >= Self.minimumHalfSize {
                tabletop = true
                fold = division
                // Before the first reading: the video on the left or top half
                turns = Self.turns(vertical: isVertical, far: pose?.far ?? false)
                splitSize = bounds.size
            }
        } else {
            setMotionActive(false)
        }

        if !tabletop {
            isLocked = false
        }
        let swap = tabletop && !flat && !isLocked

        guard tabletop != isTabletop || fold != foldFrame || turns != videoTurns || swap != canSwap else { return }
        isTabletop = tabletop
        foldFrame = fold
        videoTurns = turns
        canSwap = swap

        // Don't change the layout from inside a layout or constraint pass
        DispatchQueue.main.async { [weak self] in
            self?.onChange?()
        }
    }
}
