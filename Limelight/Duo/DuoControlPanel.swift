//
//  DuoControlPanel.swift
//  Moonlight
//
//  The tabletop layout of an iPhone Duo stream: video above the fold; below it a status
//  strip and controls. "Above" is in this view's own coordinates. The owner turns the whole
//  view when the fold runs top to bottom in the window.
//

import AVFoundation
import UIKit

private enum DuoStyle {
    static let background = color(0x0E1116)
    static let control = color(0x171B22)
    static let border = color(0x2A3038)
    static let accent = color(0x3DDBD9)
    static let amber = color(0xE8B75A)
    static let danger = color(0xFF8A80)
    static let text = color(0xC9D1D9)

    private static func color(_ rgb: Int) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                green: CGFloat((rgb >> 8) & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255,
                alpha: 1)
    }

    static func button(symbol: String?, title: String?, tint: UIColor, border: UIColor = DuoStyle.border) -> UIButton {
        let button = UIButton(type: .system)
        if let symbol {
            button.setImage(UIImage(systemName: symbol), for: .normal)
        }
        if let title {
            button.setTitle(symbol == nil ? title : "  " + title, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        }
        button.tintColor = tint
        button.backgroundColor = control
        button.layer.cornerRadius = 10
        button.layer.borderWidth = 1
        button.layer.borderColor = border.cgColor
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }
}

private final class DuoDimView: UIView {
    var onEscape: (() -> Void)?

    override func accessibilityPerformEscape() -> Bool {
        onEscape?()
        return true
    }
}

private final class DuoChip: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textAlignment = .center
        adjustsFontSizeToFitWidth = true
        minimumScaleFactor = 0.6
        layer.cornerRadius = 6
        layer.masksToBounds = true
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        show("–")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + 14, height: size.height + 10)
    }

    /// What the number is, for VoiceOver
    var name = ""

    func show(_ value: String, warning: Bool = false, color: UIColor = DuoStyle.text) {
        text = value
        accessibilityLabel = name
        accessibilityValue = warning ? value + ", warning" : value
        textColor = warning ? DuoStyle.amber : color
        backgroundColor = warning ? DuoStyle.amber.withAlphaComponent(0.18) : DuoStyle.control
    }
}

/// Covers the whole stream screen, but only its own controls take touches, so the
/// video above the fold keeps receiving them.
@objc final class DuoControlPanel: UIView {
    /// Extra space kept free on each side of the fold, on top of the system's margins
    private static let foldMargin: CGFloat = 8
    private static let stripHeight: CGFloat = 52
    /// A chip turns amber above these
    private static let latencyWarningMs = 30
    private static let dropWarningPercent: Float = 2

    /// The fold in this view's coordinates
    @objc var foldFrame = CGRect.zero {
        didSet {
            guard foldFrame != oldValue else { return }
            stripTop.constant = foldFrame.maxY + Self.foldMargin
            setNeedsLayout()
        }
    }

    /// The window's safe area, turned into this view's coordinates. UIKit's own safe area
    /// insets can't be relied on in a turned view.
    @objc var contentInsets = UIEdgeInsets.zero {
        didSet {
            guard contentInsets != oldValue else { return }
            stripLeading.constant = contentInsets.left
            stripTrailing.constant = -contentInsets.right
            setNeedsLayout()
        }
    }

    /// Whether the strip moves up out of the keyboard's way. Off in a turned view, where
    /// the keyboard comes in from a side.
    @objc var followsKeyboard = true {
        didSet { stripAboveKeyboard.isActive = followsKeyboard }
    }

    @objc var onDisconnect: (() -> Void)?
    /// Opens or closes the system keyboard. The button only uses it to close one.
    @objc var onToggleKeyboard: (() -> Void)?
    /// A character typed on our own keyboard, and whether Shift applies to it
    @objc var onCharacter: ((unichar, Bool) -> Void)?
    /// A Windows key code going down or up on our own keyboard
    @objc var onKey: ((Int16, Bool) -> Void)?
    @objc var onSwapHalves: (() -> Void)?
    /// Asks the owner to call `showStats`, about once a second
    @objc var onStatsNeeded: (() -> Void)?

    private let videoAspectRatio: CGSize
    private let lowerBackground = UIView()

    private let strip = UIView()
    private var stripTop: NSLayoutConstraint!
    private var stripLeading: NSLayoutConstraint!
    private var stripTrailing: NSLayoutConstraint!
    private var stripAboveKeyboard: NSLayoutConstraint!
    private let disconnectButton = DuoStyle.button(symbol: "power", title: "Disconnect",
                                                   tint: DuoStyle.danger,
                                                   border: DuoStyle.danger.withAlphaComponent(0.6))
    private let keyboardButton = DuoStyle.button(symbol: "keyboard", title: nil, tint: DuoStyle.text)
    private let statsButton = DuoStyle.button(symbol: "chart.bar", title: nil, tint: DuoStyle.text)
    private let swapButton = DuoStyle.button(symbol: "arrow.up.arrow.down", title: nil, tint: DuoStyle.text)
    private let fpsChip = DuoChip()
    private let latencyChip = DuoChip()
    private let dropChip = DuoChip()
    private let videoChip = DuoChip()
    private let chips = UIStackView()
    private var statsTimer: Timer?
    private var systemKeyboardVisible = false
    private var confirmView: UIView?
    private let gamepad = DuoGamepadView()
    /// Takes the controller's place. The system keyboard can't follow a turned layout.
    private let keys = DuoKeyboardView()

    /// Off until the stream is connected, so nothing is sent to the host early
    @objc var inputEnabled = false {
        didSet {
            gamepad.isUserInteractionEnabled = inputEnabled
            keys.isUserInteractionEnabled = inputEnabled
        }
    }

    @objc init(videoWidth: Int, videoHeight: Int) {
        videoAspectRatio = videoWidth > 0 && videoHeight > 0
            ? CGSize(width: videoWidth, height: videoHeight)
            : CGSize(width: 16, height: 9)
        super.init(frame: .zero)

        lowerBackground.backgroundColor = DuoStyle.background
        addSubview(lowerBackground)
        gamepad.isUserInteractionEnabled = false
        addSubview(gamepad)
        keys.isHidden = true
        keys.isUserInteractionEnabled = false
        keys.onCharacter = { [weak self] character, shift in self?.onCharacter?(character, shift) }
        keys.onKey = { [weak self] code, down in self?.onKey?(code, down) }
        addSubview(keys)
        setUpStrip()

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(keyboardWillShow),
                           name: UIResponder.keyboardWillShowNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardWillHide),
                           name: UIResponder.keyboardWillHideNotification, object: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    @objc(attachController:swapABXY:)
    func attach(controllerSupport: ControllerSupport, swapABXY: Bool) {
        gamepad.output = DuoGamepadOutput(controllerSupport)
        gamepad.swapABXY = swapABXY
    }

    /// The swap button only makes sense while the owner has turned the panel
    @objc var canSwap = false {
        didSet { swapButton.isHidden = !canSwap }
    }

    /// Lets go of every held control, for when the controls are about to move
    @objc func releaseControls() {
        gamepad.releaseAll()
        keys.releaseAll()
    }

    /// Swaps the controller for our keyboard, or back. Either way nothing stays held.
    private func showKeys(_ shown: Bool) {
        releaseControls()
        keys.isHidden = !shown
        gamepad.isHidden = shown
        updateKeyboardButton()
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// Where the video goes: aspect-fit and centred above the fold
    @objc func videoFrame(in bounds: CGRect) -> CGRect {
        let above = CGRect(x: bounds.minX, y: bounds.minY,
                           width: bounds.width,
                           height: max(0, foldFrame.minY - Self.foldMargin))
        return AVMakeRect(aspectRatio: videoAspectRatio, insideRect: above)
    }

    @objc func showStats(fps: Float, latencyMs: Int, droppedPercent: Float, height: Int, codec: String) {
        fpsChip.show(String(format: "%.0f fps", fps), color: DuoStyle.accent)
        latencyChip.show(latencyMs < 0 ? "– ms" : "\(latencyMs) ms",
                         warning: latencyMs > Self.latencyWarningMs)
        dropChip.show(String(format: "%.1f%% drop", droppedPercent),
                      warning: droppedPercent > Self.dropWarningPercent)
        videoChip.show("\(height)p \(codec)")
    }

    // MARK: - Strip

    private func setUpStrip() {
        strip.backgroundColor = DuoStyle.background
        strip.translatesAutoresizingMaskIntoConstraints = false
        addSubview(strip)

        for (chip, name) in [(fpsChip, "Frame rate"), (latencyChip, "Network latency"),
                             (dropChip, "Dropped frames"), (videoChip, "Video")] {
            chip.name = name
            chips.addArrangedSubview(chip)
        }
        chips.spacing = 6
        chips.alignment = .center
        chips.translatesAutoresizingMaskIntoConstraints = false

        disconnectButton.accessibilityLabel = "Disconnect"
        keyboardButton.accessibilityLabel = "Keyboard"
        statsButton.accessibilityLabel = "Hide stats"
        swapButton.accessibilityLabel = "Swap video and controls"
        swapButton.isHidden = !canSwap
        disconnectButton.addTarget(self, action: #selector(disconnectTapped), for: .touchUpInside)
        keyboardButton.addTarget(self, action: #selector(keyboardTapped), for: .touchUpInside)
        statsButton.addTarget(self, action: #selector(statsTapped), for: .touchUpInside)
        swapButton.addTarget(self, action: #selector(swapTapped), for: .touchUpInside)

        for view in [disconnectButton, chips, swapButton, keyboardButton, statsButton] as [UIView] {
            strip.addSubview(view)
        }

        // The strip sits just under the fold, and moves up if the keyboard needs the room
        stripTop = strip.topAnchor.constraint(equalTo: topAnchor)
        stripTop.priority = .defaultHigh
        stripLeading = strip.leadingAnchor.constraint(equalTo: leadingAnchor)
        stripTrailing = strip.trailingAnchor.constraint(equalTo: trailingAnchor)
        stripAboveKeyboard = strip.bottomAnchor.constraint(lessThanOrEqualTo: keyboardLayoutGuide.topAnchor)
        let chipsCentered = chips.centerXAnchor.constraint(equalTo: strip.centerXAnchor)
        chipsCentered.priority = .defaultHigh

        NSLayoutConstraint.activate([
            stripTop,
            stripAboveKeyboard,
            stripLeading,
            stripTrailing,
            strip.heightAnchor.constraint(equalToConstant: Self.stripHeight),

            disconnectButton.leadingAnchor.constraint(equalTo: strip.leadingAnchor, constant: 12),
            disconnectButton.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            disconnectButton.heightAnchor.constraint(equalToConstant: 44),
            disconnectButton.widthAnchor.constraint(equalToConstant: 128),

            statsButton.trailingAnchor.constraint(equalTo: strip.trailingAnchor, constant: -12),
            statsButton.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            statsButton.widthAnchor.constraint(equalToConstant: 44),
            statsButton.heightAnchor.constraint(equalToConstant: 44),

            keyboardButton.trailingAnchor.constraint(equalTo: statsButton.leadingAnchor, constant: -8),
            keyboardButton.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            keyboardButton.widthAnchor.constraint(equalToConstant: 44),
            keyboardButton.heightAnchor.constraint(equalToConstant: 44),

            swapButton.trailingAnchor.constraint(equalTo: keyboardButton.leadingAnchor, constant: -8),
            swapButton.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            swapButton.widthAnchor.constraint(equalToConstant: 44),
            swapButton.heightAnchor.constraint(equalToConstant: 44),

            chipsCentered,
            chips.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            chips.leadingAnchor.constraint(greaterThanOrEqualTo: disconnectButton.trailingAnchor, constant: 8),
            chips.trailingAnchor.constraint(lessThanOrEqualTo: swapButton.leadingAnchor, constant: -8),
        ])
    }

    @objc private func swapTapped() {
        onSwapHalves?()
    }

    @objc private func keyboardTapped() {
        // A system keyboard can still be up, from the three-finger tap or from before folding
        if systemKeyboardVisible {
            onToggleKeyboard?()
        } else {
            showKeys(keys.isHidden)
        }
    }

    @objc private func statsTapped() {
        chips.isHidden.toggle()
        statsButton.accessibilityLabel = chips.isHidden ? "Show stats" : "Hide stats"
    }

    @objc private func keyboardWillShow() {
        // The keyboard covers the controller, so nothing may stay held. Never show two.
        systemKeyboardVisible = true
        showKeys(false)
    }

    @objc private func keyboardWillHide() {
        systemKeyboardVisible = false
        updateKeyboardButton()
    }

    private func updateKeyboardButton() {
        let visible = systemKeyboardVisible || !keys.isHidden
        keyboardButton.tintColor = visible ? DuoStyle.accent : DuoStyle.text
        keyboardButton.layer.borderColor = (visible ? DuoStyle.accent : DuoStyle.border).cgColor
    }

    // MARK: - Disconnect confirmation

    // A card on the lower half, rather than a system alert, so it stays under the thumbs
    @objc private func disconnectTapped() {
        guard confirmView == nil else { return }
        if systemKeyboardVisible {
            onToggleKeyboard?()
        }
        showKeys(false)

        let dim = DuoDimView()
        dim.onEscape = { [weak self] in self?.dismissConfirm() }
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        dim.accessibilityViewIsModal = true

        let title = UILabel()
        title.text = "End stream?"
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.textColor = .white
        let message = UILabel()
        message.text = "Your game keeps running on the PC."
        message.font = .systemFont(ofSize: 14)
        message.textColor = DuoStyle.text
        message.numberOfLines = 0

        let keep = DuoStyle.button(symbol: nil, title: "Keep playing", tint: .white)
        let end = DuoStyle.button(symbol: nil, title: "Disconnect", tint: DuoStyle.danger,
                                  border: DuoStyle.danger.withAlphaComponent(0.6))
        keep.addTarget(self, action: #selector(dismissConfirm), for: .touchUpInside)
        end.addTarget(self, action: #selector(confirmDisconnect), for: .touchUpInside)

        let buttons = UIStackView(arrangedSubviews: [keep, end])
        buttons.spacing = 12
        buttons.distribution = .fillEqually

        let card = UIStackView(arrangedSubviews: [title, message, buttons])
        card.axis = .vertical
        card.spacing = 12
        card.isLayoutMarginsRelativeArrangement = true
        card.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20)
        card.backgroundColor = DuoStyle.control
        card.layer.cornerRadius = 16
        card.translatesAutoresizingMaskIntoConstraints = false
        dim.addSubview(card)
        addSubview(dim)
        confirmView = dim

        let width = card.widthAnchor.constraint(equalToConstant: 320)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            width,
            card.widthAnchor.constraint(lessThanOrEqualTo: dim.widthAnchor, constant: -32),
            card.centerXAnchor.constraint(equalTo: dim.centerXAnchor),
            card.bottomAnchor.constraint(equalTo: dim.bottomAnchor, constant: -24 - contentInsets.bottom),
            keep.heightAnchor.constraint(equalToConstant: 44),
        ])
        setNeedsLayout()
        UIAccessibility.post(notification: .screenChanged, argument: title)
    }

    @objc private func dismissConfirm() {
        confirmView?.removeFromSuperview()
        confirmView = nil
    }

    @objc private func confirmDisconnect() {
        dismissConfirm()
        onDisconnect?()
    }

    // MARK: - View lifecycle

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            showKeys(false)
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        statsTimer?.invalidate()
        statsTimer = nil

        if window == nil {
            dismissConfirm()
        } else {
            statsTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                self?.onStatsNeeded?()
            }
            onStatsNeeded?()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        let top = foldFrame.maxY + Self.foldMargin
        let lower = CGRect(x: 0, y: top, width: bounds.width, height: max(0, bounds.height - top))
        lowerBackground.frame = lower
        confirmView?.frame = lower

        let padTop = top + Self.stripHeight
        gamepad.frame = CGRect(x: contentInsets.left,
                               y: padTop,
                               width: max(0, bounds.width - contentInsets.left - contentInsets.right),
                               height: max(0, bounds.height - contentInsets.bottom - padTop))
        keys.frame = gamepad.frame
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        subviews.contains { !$0.isHidden && $0.frame.contains(point) }
    }
}

// MARK: - Controller

/// Sends input the same way OnScreenControls.m does: update the on-screen controller's
/// state through ControllerSupport, then updateFinished.
private final class DuoGamepadOutput {
    private let support: ControllerSupport
    private let controller: Controller

    init(_ support: ControllerSupport) {
        self.support = support
        controller = support.getOscController()
    }

    func set(_ flags: Int32, pressed: Bool) {
        if pressed {
            support.setButtonFlag(controller, flags: flags)
        } else {
            support.clearButtonFlag(controller, flags: flags)
        }
        support.updateFinished(controller)
    }

    func dpad(_ flags: Int32) {
        support.clearButtonFlag(controller, flags: UP_FLAG | DOWN_FLAG | LEFT_FLAG | RIGHT_FLAG)
        if flags != 0 {
            support.setButtonFlag(controller, flags: flags)
        }
        support.updateFinished(controller)
    }

    func leftTrigger(_ value: UInt8) {
        support.updateLeftTrigger(controller, left: value)
        support.updateFinished(controller)
    }

    func rightTrigger(_ value: UInt8) {
        support.updateRightTrigger(controller, right: value)
        support.updateFinished(controller)
    }

    func stick(left: Bool, x: Int16, y: Int16) {
        if left {
            support.updateLeftStick(controller, x: x, y: y)
        } else {
            support.updateRightStick(controller, x: x, y: y)
        }
        support.updateFinished(controller)
    }
}

/// A control that knows how to let go
private class DuoControl: UIView {
    func letGo() {}

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = DuoStyle.control
        layer.borderWidth = 1
        layer.borderColor = DuoStyle.border.cgColor
        isAccessibilityElement = true
        accessibilityTraits = [.button, .allowsDirectInteraction]
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

private final class DuoButton: DuoControl {
    var onChange: ((Bool) -> Void)?
    private var touches = Set<UITouch>()
    private let label = UILabel()

    init(_ title: String, name: String, color: UIColor = DuoStyle.text) {
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        accessibilityLabel = name
        label.text = title
        label.textColor = color
        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.textAlignment = .center
        addSubview(label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds
    }

    private func setPressed(_ pressed: Bool) {
        backgroundColor = pressed ? DuoStyle.border : DuoStyle.control
        onChange?(pressed)
    }

    override func letGo() {
        guard !touches.isEmpty else { return }
        touches.removeAll()
        setPressed(false)
    }

    private func end(_ ended: Set<UITouch>) {
        guard !touches.isEmpty else { return }
        touches.subtract(ended)
        if touches.isEmpty {
            setPressed(false)
        }
    }

    override func touchesBegan(_ began: Set<UITouch>, with event: UIEvent?) {
        let wasIdle = touches.isEmpty
        touches.formUnion(began)
        if wasIdle {
            setPressed(true)
        }
    }

    override func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
        end(ended)
    }

    override func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
        end(cancelled)
    }
}

private final class DuoStick: DuoControl {
    /// Matches OnScreenControls.m
    private static let deadZone: CGFloat = 0.1
    private static let clickInterval: TimeInterval = 0.1

    var onMove: ((Int16, Int16) -> Void)?
    var onClick: ((Bool) -> Void)?

    private let knob = UIView()
    private var touch: UITouch?
    private var lastRelease: TimeInterval = 0
    private var clicked = false

    init(name: String) {
        super.init(frame: .zero)
        accessibilityLabel = name
        accessibilityTraits = .allowsDirectInteraction
        knob.backgroundColor = DuoStyle.border
        knob.isUserInteractionEnabled = false
        addSubview(knob)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.width / 2
        let size = bounds.width / 2
        knob.bounds = CGRect(x: 0, y: 0, width: size, height: size)
        knob.layer.cornerRadius = size / 2
        if touch == nil {
            knob.center = CGPoint(x: bounds.midX, y: bounds.midY)
        }
    }

    override func letGo() {
        guard touch != nil else { return }
        touch = nil
        lastRelease = ProcessInfo.processInfo.systemUptime
        knob.center = CGPoint(x: bounds.midX, y: bounds.midY)
        onMove?(0, 0)
        if clicked {
            clicked = false
            onClick?(false)
        }
    }

    override func touchesBegan(_ began: Set<UITouch>, with event: UIEvent?) {
        guard touch == nil, let first = began.first else { return }
        touch = first
        // Tap, then touch again quickly, to click the stick
        if first.timestamp - lastRelease < Self.clickInterval {
            clicked = true
            onClick?(true)
        }
    }

    override func touchesMoved(_ moved: Set<UITouch>, with event: UIEvent?) {
        guard let touch, moved.contains(touch), bounds.width > 0 else { return }
        let radius = bounds.width / 2
        let point = touch.location(in: self)
        var x = min(max((point.x - bounds.midX) / radius, -1), 1)
        var y = min(max((point.y - bounds.midY) / radius, -1), 1)
        knob.center = CGPoint(x: bounds.midX + x * radius / 2, y: bounds.midY + y * radius / 2)
        if abs(x) < Self.deadZone { x = 0 }
        if abs(y) < Self.deadZone { y = 0 }
        onMove?(Int16(0x7FFE * x), Int16(0x7FFE * -y))
    }

    override func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
        if let touch, ended.contains(touch) {
            letGo()
        }
    }

    override func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(cancelled, with: event)
    }
}

private final class DuoDPad: DuoControl {
    var onChange: ((Int32) -> Void)?
    private var touch: UITouch?
    private var flags: Int32 = 0
    private let shape = CAShapeLayer()

    init() {
        super.init(frame: .zero)
        accessibilityLabel = "Directional pad"
        accessibilityTraits = .allowsDirectInteraction
        // Draw a cross instead of the square background
        backgroundColor = .clear
        layer.borderWidth = 0
        shape.fillColor = DuoStyle.control.cgColor
        shape.strokeColor = DuoStyle.border.cgColor
        layer.addSublayer(shape)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        let a = w / 3, b = w * 2 / 3, c = h / 3, d = h * 2 / 3
        let path = UIBezierPath()
        path.move(to: CGPoint(x: a, y: 0))
        let corners: [(CGFloat, CGFloat)] = [(b, 0), (b, c), (w, c), (w, d), (b, d), (b, h),
                                             (a, h), (a, d), (0, d), (0, c), (a, c)]
        for point in corners {
            path.addLine(to: CGPoint(x: point.0, y: point.1))
        }
        path.close()
        shape.path = path.cgPath
    }

    private func update(_ newFlags: Int32) {
        guard newFlags != flags else { return }
        flags = newFlags
        shape.fillColor = (flags == 0 ? DuoStyle.control : DuoStyle.border).cgColor
        onChange?(flags)
    }

    private func direction(of point: CGPoint) -> Int32 {
        let x = point.x - bounds.midX
        let y = point.y - bounds.midY
        guard hypot(x, y) > bounds.width * 0.12 else { return 0 }

        // Each direction covers its own side plus the diagonals next to it
        var result: Int32 = 0
        if y < -abs(x) * 0.4 { result |= UP_FLAG }
        if y > abs(x) * 0.4 { result |= DOWN_FLAG }
        if x < -abs(y) * 0.4 { result |= LEFT_FLAG }
        if x > abs(y) * 0.4 { result |= RIGHT_FLAG }
        return result
    }

    override func letGo() {
        touch = nil
        update(0)
    }

    override func touchesBegan(_ began: Set<UITouch>, with event: UIEvent?) {
        guard touch == nil, let first = began.first else { return }
        touch = first
        update(direction(of: first.location(in: self)))
    }

    override func touchesMoved(_ moved: Set<UITouch>, with event: UIEvent?) {
        guard let touch, moved.contains(touch) else { return }
        update(direction(of: touch.location(in: self)))
    }

    override func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
        if let touch, ended.contains(touch) {
            letGo()
        }
    }

    override func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
        touchesEnded(cancelled, with: event)
    }
}

/// The Xbox-style pad, laid out after board A of the mockups
private final class DuoGamepadView: UIView {
    var output: DuoGamepadOutput?
    var swapABXY = false {
        didSet { setNeedsLayout() }
    }

    private let lt = DuoButton("LT", name: "Left trigger")
    private let lb = DuoButton("LB", name: "Left bumper")
    private let rb = DuoButton("RB", name: "Right bumper")
    private let rt = DuoButton("RT", name: "Right trigger")
    private let view = DuoButton("⧉", name: "View")
    private let menu = DuoButton("≡", name: "Menu")
    private let guide = DuoButton("◎", name: "Guide", color: DuoStyle.accent)
    private let a = DuoButton("A", name: "A", color: UIColor(red: 0.49, green: 0.84, blue: 0.62, alpha: 1))
    private let b = DuoButton("B", name: "B", color: DuoStyle.danger)
    private let x = DuoButton("X", name: "X", color: UIColor(red: 0.47, green: 0.66, blue: 1, alpha: 1))
    private let y = DuoButton("Y", name: "Y", color: DuoStyle.amber)
    private let leftStick = DuoStick(name: "Left stick")
    private let rightStick = DuoStick(name: "Right stick")
    private let dpad = DuoDPad()

    private var controls: [DuoControl] {
        [lt, lb, rb, rt, view, menu, guide, a, b, x, y, leftStick, rightStick, dpad]
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        controls.forEach(addSubview)

        let buttonFlags: [(DuoButton, Int32)] = [(lb, LB_FLAG), (rb, RB_FLAG), (view, BACK_FLAG),
                                                 (menu, PLAY_FLAG), (guide, SPECIAL_FLAG), (a, A_FLAG),
                                                 (b, B_FLAG), (x, X_FLAG), (y, Y_FLAG)]
        for (button, flag) in buttonFlags {
            button.onChange = { [weak self] pressed in self?.output?.set(flag, pressed: pressed) }
        }
        lt.onChange = { [weak self] pressed in self?.output?.leftTrigger(pressed ? 0xFF : 0) }
        rt.onChange = { [weak self] pressed in self?.output?.rightTrigger(pressed ? 0xFF : 0) }
        leftStick.onMove = { [weak self] x, y in self?.output?.stick(left: true, x: x, y: y) }
        rightStick.onMove = { [weak self] x, y in self?.output?.stick(left: false, x: x, y: y) }
        leftStick.onClick = { [weak self] pressed in self?.output?.set(LS_CLK_FLAG, pressed: pressed) }
        rightStick.onClick = { [weak self] pressed in self?.output?.set(RS_CLK_FLAG, pressed: pressed) }
        dpad.onChange = { [weak self] flags in self?.output?.dpad(flags) }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func releaseAll() {
        controls.forEach { $0.letGo() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // Positions are fractions of the mockup's 578 x 357 controller area
        let designWidth: CGFloat = 578
        let designHeight: CGFloat = 357
        let scale = min(bounds.width / designWidth, bounds.height / designHeight)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x / designWidth * bounds.width, y: y / designHeight * bounds.height)
        }
        // Nothing is ever smaller than a 44 pt touch target
        func size(_ value: CGFloat) -> CGFloat {
            max(44, value * scale)
        }
        func place(_ control: UIView, _ center: CGPoint, _ width: CGFloat, _ height: CGFloat, radius: CGFloat) {
            control.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            control.center = center
            control.layer.cornerRadius = radius
        }

        let shoulderWidth = size(76)
        for (button, centerX) in [(lt, 54.0), (lb, 138.0), (rb, 440.0), (rt, 524.0)] {
            place(button, at(centerX, 32), shoulderWidth, size(40), radius: 10)
        }

        place(view, at(261, 103), size(44), size(30), radius: size(30) / 2)
        place(menu, at(319, 103), size(44), size(30), radius: size(30) / 2)
        place(guide, at(290, 154), size(48), size(48), radius: size(48) / 2)

        // A diamond that keeps its shape, so the four never overlap
        let face = size(44)
        let spread = face * 1.09
        let middle = at(478, 134)
        let top = CGPoint(x: middle.x, y: middle.y - spread)
        let bottom = CGPoint(x: middle.x, y: middle.y + spread)
        let left = CGPoint(x: middle.x - spread, y: middle.y)
        let right = CGPoint(x: middle.x + spread, y: middle.y)
        // Same swap as the stock on-screen controls: A with B, X with Y
        place(swapABXY ? b : a, bottom, face, face, radius: face / 2)
        place(swapABXY ? a : b, right, face, face, radius: face / 2)
        place(swapABXY ? y : x, left, face, face, radius: face / 2)
        place(swapABXY ? x : y, top, face, face, radius: face / 2)

        place(leftStick, at(99, 135), size(130), size(130), radius: size(130) / 2)
        place(dpad, at(217, 277), size(134), size(134), radius: 0)
        place(rightStick, at(367, 279), size(122), size(122), radius: size(122) / 2)
    }
}

// MARK: - Keyboard

private final class DuoKey: UIButton {
    enum Action {
        /// Typed, the way the system keyboard's characters are
        case character(unichar)
        /// A Windows key code, down for as long as it is touched
        case hold(Int16)
        /// A modifier: tap to hold it, tap again to let go
        case latch(Int16)
        case shift
        case page
    }

    let action: Action
    /// Width relative to a letter key
    let weight: CGFloat

    init(_ title: String, _ action: Action, name: String? = nil, weight: CGFloat = 1) {
        self.action = action
        self.weight = weight
        super.init(frame: .zero)
        setTitle(title, for: .normal)
        setTitleColor(DuoStyle.text, for: .normal)
        titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel?.adjustsFontSizeToFitWidth = true
        layer.cornerRadius = 8
        layer.borderWidth = 1
        accessibilityLabel = name
        accessibilityTraits = .keyboardKey
        updateColors()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var isHighlighted: Bool {
        didSet { updateColors() }
    }

    override var isSelected: Bool {
        didSet { updateColors() }
    }

    private func updateColors() {
        backgroundColor = isHighlighted ? DuoStyle.border : DuoStyle.control
        layer.borderColor = (isSelected ? DuoStyle.accent : DuoStyle.border).cgColor
    }
}

/// A compact keyboard that stays inside the controller half, so it turns with the layout.
/// US layout, like the system keyboard path it shares. Nothing typed is stored.
private final class DuoKeyboardView: UIView {
    var onCharacter: ((unichar, Bool) -> Void)?
    var onKey: ((Int16, Bool) -> Void)?

    private static let shiftCode: Int16 = 0xA0

    /// Applies to the next key only
    private let shiftKey = DuoKey("⇧", .shift, name: "Shift", weight: 1.5)
    private let shiftOnSymbols = DuoKey("⇧", .shift, name: "Shift")
    private let pageKey = DuoKey("?123", .page, name: "Symbols", weight: 2)
    private var symbols = false
    private var shifted = false

    private var topRows: [[DuoKey]] = []
    private var letterRows: [[DuoKey]] = []
    private var symbolRows: [[DuoKey]] = []
    private var bottomRow: [DuoKey] = []
    /// Keys being held, and whether Shift went down with each
    private var held: [DuoKey: Bool] = [:]

    private var allKeys: [DuoKey] {
        (topRows + letterRows + symbolRows + [bottomRow]).flatMap { $0 }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        func characters(_ string: String) -> [DuoKey] {
            string.utf16.map { DuoKey(String(utf16CodeUnits: [$0], count: 1), .character($0)) }
        }
        func backspace(weight: CGFloat = 1) -> DuoKey {
            DuoKey("⌫", .hold(0x08), name: "Backspace", weight: weight)
        }

        topRows = [
            [DuoKey("Esc", .hold(0x1B), name: "Escape"), DuoKey("Tab", .hold(0x09)),
             DuoKey("Win", .latch(0x5B), name: "Windows"), DuoKey("Ctrl", .latch(0xA2), name: "Control"),
             DuoKey("Alt", .latch(0xA4)), DuoKey("Del", .hold(0x2E), name: "Forward delete"),
             DuoKey("←", .hold(0x25), name: "Left arrow"), DuoKey("↑", .hold(0x26), name: "Up arrow"),
             DuoKey("↓", .hold(0x28), name: "Down arrow"), DuoKey("→", .hold(0x27), name: "Right arrow")],
            characters("1234567890"),
        ]
        letterRows = [
            characters("qwertyuiop"),
            characters("asdfghjkl"),
            [shiftKey] + characters("zxcvbnm") + [backspace(weight: 1.5)],
        ]
        symbolRows = [
            characters("-/:;()$&@\""),
            characters("[]{}#%^*+="),
            [shiftOnSymbols] + characters("_\\|~<>`?!'") + [backspace()],
        ]
        bottomRow = [pageKey]
        bottomRow += characters(",")
        bottomRow.append(DuoKey("space", .hold(0x20), name: "Space", weight: 4))
        bottomRow += characters(".")
        bottomRow.append(DuoKey("⏎", .hold(0x0D), name: "Return", weight: 2))

        for key in allKeys {
            key.addTarget(self, action: #selector(keyDown), for: .touchDown)
            key.addTarget(self, action: #selector(keyUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
            addSubview(key)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Lets go of every held and latched key, and goes back to plain letters
    func releaseAll() {
        Array(held.keys).forEach(keyUp)
        for key in allKeys where key.isSelected {
            if case .latch(let code) = key.action {
                key.isSelected = false
                onKey?(code, false)
            }
        }
        setShift(false)
        setSymbols(false)
    }

    private func setShift(_ on: Bool) {
        guard on != shifted else { return }
        shifted = on
        shiftKey.isSelected = on
        shiftOnSymbols.isSelected = on
        for key in letterRows.flatMap({ $0 }) {
            if case .character = key.action, let title = key.title(for: .normal) {
                key.setTitle(on ? title.uppercased() : title.lowercased(), for: .normal)
            }
        }
    }

    private func setSymbols(_ on: Bool) {
        guard on != symbols else { return }
        symbols = on
        pageKey.setTitle(on ? "ABC" : "?123", for: .normal)
        pageKey.accessibilityLabel = on ? "Letters" : "Symbols"
        setNeedsLayout()
    }

    @objc private func keyDown(_ key: DuoKey) {
        switch key.action {
        case .character(let character):
            onCharacter?(character, shifted)
            setShift(false)
        case .hold(let code):
            guard held[key] == nil else { return }
            held[key] = shifted
            if shifted {
                onKey?(Self.shiftCode, true)
                setShift(false)
            }
            onKey?(code, true)
        case .latch(let code):
            key.isSelected.toggle()
            onKey?(code, key.isSelected)
        case .shift:
            setShift(!shifted)
        case .page:
            setSymbols(!symbols)
        }
    }

    @objc private func keyUp(_ key: DuoKey) {
        guard let withShift = held.removeValue(forKey: key) else { return }
        if case .hold(let code) = key.action {
            onKey?(code, false)
        }
        if withShift {
            onKey?(Self.shiftCode, false)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        (symbols ? letterRows : symbolRows).joined().forEach { $0.isHidden = true }
        let rows = topRows + (symbols ? symbolRows : letterRows) + [bottomRow]
        let height = min(bounds.height / CGFloat(rows.count), 64)
        var y = (bounds.height - height * CGFloat(rows.count)) / 2

        for row in rows {
            // Ten letter widths across; shorter rows are centred
            let total = row.reduce(0) { $0 + $1.weight }
            let unit = bounds.width / max(10, total)
            var x = (bounds.width - unit * total) / 2
            for key in row {
                key.isHidden = false
                key.frame = CGRect(x: x, y: y, width: unit * key.weight, height: height).insetBy(dx: 2, dy: 3)
                x += unit * key.weight
            }
            y += height
        }
    }
}
