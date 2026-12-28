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

/// Something that takes its colours again when the theme changes
private protocol DuoThemed: UIView {
    func applyTheme()
}

/// The lower half's background, as the theme wants it. All drawn here but a theme's picture.
private final class DuoShellView: UIView, DuoThemed {
    /// The round controls, which the garden's lines flow around
    var stones: [CGRect] = [] {
        didSet {
            if stones != oldValue && DuoStyle.theme.art == .garden {
                setNeedsDisplay()
            }
        }
    }

    func applyTheme() {
        setNeedsDisplay()
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), bounds.width > 0, bounds.height > 0 else { return }
        switch DuoStyle.theme.art {
        case .shell:
            drawShell(context)
        case .garden:
            drawGarden()
        case .plain:
            drawPlain()
        }
    }

    /// A colour, and the theme's picture filling the half without being stretched
    private func drawPlain() {
        DuoStyle.theme.background.setFill()
        UIRectFill(bounds)
        guard let image = DuoStyle.theme.image, image.size.width > 0, image.size.height > 0 else { return }
        let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        image.draw(in: CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                              width: size.width, height: size.height))
    }

    /// Moss with raked sand flowing across it and around the controls, and a few petals
    private func drawGarden() {
        let w = bounds.width, h = bounds.height
        let sand = DuoTheme.color(0xE3D3AE)
        let pink = DuoTheme.color(0xF4B9C7)
        DuoStyle.theme.background.setFill()
        UIRectFill(bounds)

        /// A slow wave from one side to the other
        func wave(_ y: CGFloat, _ swell: CGFloat) -> UIBezierPath {
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 0, y: y))
            path.addCurve(to: CGPoint(x: w, y: y - swell / 2),
                          controlPoint1: CGPoint(x: w * 0.3, y: y - swell),
                          controlPoint2: CGPoint(x: w * 0.65, y: y + swell))
            return path
        }

        // A broad bank of sand along the bottom
        let bank = wave(h * 0.86, h * 0.22)
        bank.addLine(to: CGPoint(x: w, y: h))
        bank.addLine(to: CGPoint(x: 0, y: h))
        bank.close()
        sand.withAlphaComponent(0.2).setFill()
        bank.fill()

        sand.withAlphaComponent(0.2).setStroke()
        for index in 0..<9 {
            let line = wave(h * (0.1 + 0.09 * CGFloat(index)), h * 0.18)
            line.lineWidth = 1.5
            line.stroke()
        }

        // Each control sits like a stone, in clear moss ringed by the rake
        for stone in stones {
            let center = CGPoint(x: stone.midX, y: stone.midY)
            let radius = max(stone.width, stone.height) / 2
            func circle(_ radius: CGFloat) -> UIBezierPath {
                UIBezierPath(ovalIn: CGRect(x: center.x - radius, y: center.y - radius,
                                            width: radius * 2, height: radius * 2))
            }
            DuoStyle.theme.background.setFill()
            circle(radius + 24).fill()
            for ring in 0..<3 {
                sand.withAlphaComponent(0.34 - 0.09 * CGFloat(ring)).setStroke()
                let path = circle(radius + 8 + 8 * CGFloat(ring))
                path.lineWidth = 1.5
                path.stroke()
            }
        }

        for (x, y, size) in [(0.05, 0.9, 16.0), (0.09, 0.82, 9.0), (0.46, 0.93, 11.0),
                             (0.93, 0.86, 14.0), (0.89, 0.94, 8.0), (0.96, 0.08, 10.0)] as [(CGFloat, CGFloat, CGFloat)] {
            pink.withAlphaComponent(0.75).setFill()
            UIBezierPath(ovalIn: CGRect(x: w * x, y: h * y, width: size, height: size * 0.72)).fill()
        }
    }

    /// Made-up hardware seen through tinted plastic
    private func drawShell(_ context: CGContext) {
        let w = bounds.width, h = bounds.height

        func fill(_ path: UIBezierPath, _ color: UIColor) {
            color.setFill()
            path.fill()
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> UIBezierPath {
            UIBezierPath(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius)
        }

        // Inside of the case, and its circuit board
        fill(UIBezierPath(rect: bounds), DuoTheme.color(0x160A2B))
        fill(box(16, 12, w - 32, h - 24, 26), DuoTheme.color(0x281552))

        // Traces that run across the board and step down on the way
        DuoTheme.color(0x9A7BE0, 0.45).setStroke()
        for index in 0..<7 {
            let y = h * (0.12 + 0.12 * CGFloat(index))
            let bend = w * (0.22 + 0.09 * CGFloat(index % 4))
            let trace = UIBezierPath()
            trace.lineWidth = 2
            trace.move(to: CGPoint(x: 24, y: y))
            trace.addLine(to: CGPoint(x: bend, y: y))
            trace.addLine(to: CGPoint(x: bend + 18, y: y + 18))
            trace.addLine(to: CGPoint(x: w - 24, y: y + 18))
            trace.stroke()
        }

        // Chips with their pins
        for chip in [CGRect(x: w * 0.41, y: h * 0.38, width: w * 0.18, height: h * 0.24),
                     CGRect(x: w * 0.08, y: h * 0.62, width: w * 0.11, height: h * 0.14),
                     CGRect(x: w * 0.76, y: h * 0.12, width: w * 0.10, height: h * 0.12)] {
            for pin in stride(from: chip.minX + 5, to: chip.maxX - 5, by: 9) {
                fill(box(pin, chip.minY - 5, 4, chip.height + 10, 1), DuoTheme.color(0xB9A6E6, 0.6))
            }
            fill(UIBezierPath(roundedRect: chip, cornerRadius: 4), DuoTheme.color(0x0C0618))
        }

        // Screw posts in the corners
        for x in [30, w - 30] {
            for y in [28, h - 28] {
                fill(UIBezierPath(ovalIn: CGRect(x: x - 11, y: y - 11, width: 22, height: 22)), DuoTheme.color(0xBFB2DF, 0.55))
                fill(box(x - 6, y - 1.5, 12, 3, 1), DuoTheme.color(0x160A2B))
                fill(box(x - 1.5, y - 6, 3, 12, 1), DuoTheme.color(0x160A2B))
            }
        }

        // The tinted plastic over all of it
        let tint = [DuoTheme.color(0x9A62F0, 0.66).cgColor, DuoTheme.color(0x4B22A0, 0.74).cgColor] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: tint, locations: nil) {
            context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: w * 0.3, y: h), options: [])
        }

        // Speaker slots moulded into the shell, a glint across it, and the lit top edge
        for index in 0..<4 {
            fill(box(w - 92 + CGFloat(index) * 14, h - 24, 7, 14, 3.5), DuoTheme.color(0x160A2B, 0.6))
        }
        let glint = UIBezierPath()
        glint.move(to: CGPoint(x: w * 0.08, y: 0))
        glint.addLine(to: CGPoint(x: w * 0.26, y: 0))
        glint.addLine(to: CGPoint(x: w * 0.04, y: h))
        glint.addLine(to: CGPoint(x: 0, y: h))
        glint.addLine(to: CGPoint(x: 0, y: h * 0.4))
        glint.close()
        fill(glint, UIColor(white: 1, alpha: 0.05))
        fill(UIBezierPath(rect: CGRect(x: 0, y: 0, width: w, height: 2)), UIColor(white: 1, alpha: 0.35))
    }
}

private final class DuoDimView: UIView {
    var onEscape: (() -> Void)?

    override func accessibilityPerformEscape() -> Bool {
        onEscape?()
        return true
    }
}

private final class DuoChip: UILabel, DuoThemed {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textAlignment = .center
        adjustsFontSizeToFitWidth = true
        minimumScaleFactor = 0.6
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

    private var warning = false
    private var accented = false

    func show(_ value: String, warning: Bool = false, accented: Bool = false) {
        text = value
        self.warning = warning
        self.accented = accented
        accessibilityLabel = name
        accessibilityValue = warning ? value + ", warning" : value
        applyTheme()
    }

    func applyTheme() {
        // A warning sits on black, so it keeps the light amber
        textColor = warning ? DuoTheme.color(0xFFD36E) : accented ? DuoStyle.accent : DuoStyle.text
        backgroundColor = warning ? UIColor.black.withAlphaComponent(0.7) : DuoStyle.control
        layer.cornerRadius = DuoStyle.radius(CGSize(width: 24, height: 24), 6)
    }
}

/// Which build this is, as the IPA workflow stamped it, so a screenshot identifies it
enum DuoBuild {
    static let label: String = {
        let info = Bundle.main.infoDictionary
        guard let commit = info?["DuoBuildCommit"] as? String, !commit.isEmpty,
              let number = info?["CFBundleVersion"] as? String else { return "local build" }
        return "b\(number) · \(commit)"
    }()
}

/// Covers the whole stream screen, but only its own controls take touches, so the
/// video above the fold keeps receiving them.
@objc final class DuoControlPanel: UIView {
    /// Extra space kept free on each side of the fold, on top of the system's margins
    private static let foldMargin: CGFloat = 8
    private static let stripHeight: CGFloat = 52
    /// Room for the stats chips, under the strip while they are shown
    private static let chipRowHeight: CGFloat = 28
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
    @objc var onToggleLock: (() -> Void)?
    /// Asks the owner to call `showStats`, about once a second
    @objc var onStatsNeeded: (() -> Void)?

    private let videoAspectRatio: CGSize
    private let lowerBackground = DuoShellView()

    private let strip = UIView()
    private var stripTop: NSLayoutConstraint!
    private var stripLeading: NSLayoutConstraint!
    private var stripTrailing: NSLayoutConstraint!
    private var stripAboveKeyboard: NSLayoutConstraint!
    private let disconnectButton = DuoStyle.button(symbol: "power", title: "Disconnect")
    private let keyboardButton = DuoStyle.button(symbol: "keyboard", title: nil)
    /// Shows or hides the mouse pad
    private let mouseButton = DuoStyle.button(symbol: "computermouse", title: nil)
    /// Opens the settings. While the controls are being moved it ends that instead.
    private let settingsButton = DuoStyle.button(symbol: "gearshape", title: nil)
    private var settingsView: DuoSettingsView?
    private var previewBar: DuoPreviewBar?
    /// The theme being tried, and its file if it was just imported
    private var previewed: (theme: DuoTheme, file: Data?)?
    private let importer = DuoThemeImporter()
    private let fpsChip = DuoChip()
    private let latencyChip = DuoChip()
    private let dropChip = DuoChip()
    private let videoChip = DuoChip()
    private let chips = UIStackView()
    /// Sits beside Disconnect
    private let buildChip = DuoChip()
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
            if !inputEnabled {
                setEditing(false)
            }
            refreshSettings()
        }
    }

    @objc init(videoWidth: Int, videoHeight: Int) {
        videoAspectRatio = videoWidth > 0 && videoHeight > 0
            ? CGSize(width: videoWidth, height: videoHeight)
            : CGSize(width: 16, height: 9)
        super.init(frame: .zero)

        addSubview(lowerBackground)
        gamepad.isUserInteractionEnabled = false
        addSubview(gamepad)
        keys.isHidden = true
        keys.isUserInteractionEnabled = false
        keys.onCharacter = { [weak self] character, shift in self?.onCharacter?(character, shift) }
        keys.onKey = { [weak self] code, down in self?.onKey?(code, down) }
        addSubview(keys)
        setUpStrip()
        setUpImporter()
        gamepad.onArranged = { [weak self] frames in
            guard let self else { return }
            let dx = self.gamepad.frame.minX - self.lowerBackground.frame.minX
            let dy = self.gamepad.frame.minY - self.lowerBackground.frame.minY
            self.lowerBackground.stones = frames.map { $0.offsetBy(dx: dx, dy: dy) }
        }
        show(DuoThemeStore.current())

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

    /// Swapping only makes sense while the owner has turned the panel
    @objc var showsSwap = false {
        didSet {
            if showsSwap != oldValue { refreshSettings() }
        }
    }

    /// Off while the phone is flat or the rotation is locked
    @objc var canSwap = false {
        didSet {
            if canSwap != oldValue { refreshSettings() }
        }
    }

    @objc var rotationLocked = false {
        didSet {
            if rotationLocked != oldValue { refreshSettings() }
        }
    }

    /// A picker or alert has closed
    @objc var onDialogClosed: (() -> Void)?

    /// Turns the mouse pad's touches into mouse input. The owner supplies upstream's handler.
    @objc var mouseHandler: UIResponder? {
        get { gamepad.mousePad.handler }
        set { gamepad.mousePad.handler = newValue }
    }

    /// Lets go of every held control, for when the controls are about to move
    @objc func releaseControls() {
        gamepad.releaseAll()
        keys.releaseAll()
    }

    /// Swaps the controller for our keyboard, or back. Either way nothing stays held.
    private func showKeys(_ shown: Bool) {
        setEditing(false)
        releaseControls()
        keys.isHidden = !shown
        gamepad.isHidden = shown
        // Only one of the keyboard and the mouse pad is open at a time
        if shown {
            showMousePad(false)
        }
        updateKeyboardButton()
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// Opens or closes the mouse pad. Closing it lets go of a held mouse button.
    private func showMousePad(_ shown: Bool) {
        guard shown != gamepad.showsMousePad else { return }
        gamepad.showsMousePad = shown
        highlight(mouseButton, shown)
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
        fpsChip.show(String(format: "%.0f fps", fps), accented: true)
        latencyChip.show(latencyMs < 0 ? "– ms" : "\(latencyMs) ms",
                         warning: latencyMs > Self.latencyWarningMs)
        dropChip.show(String(format: "%.1f%% drop", droppedPercent),
                      warning: droppedPercent > Self.dropWarningPercent)
        videoChip.show("\(height)p \(codec)")
    }

    // MARK: - Strip

    private func setUpStrip() {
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
        chips.isHidden = true

        disconnectButton.accessibilityLabel = "Disconnect"
        keyboardButton.accessibilityLabel = "Keyboard"
        mouseButton.accessibilityLabel = "Mouse pad"
        settingsButton.accessibilityLabel = "Settings"
        disconnectButton.addTarget(self, action: #selector(disconnectTapped), for: .touchUpInside)
        keyboardButton.addTarget(self, action: #selector(keyboardTapped), for: .touchUpInside)
        mouseButton.addTarget(self, action: #selector(mouseTapped), for: .touchUpInside)
        settingsButton.addTarget(self, action: #selector(settingsTapped), for: .touchUpInside)

        // Spread across the whole strip
        let buttons = UIStackView(arrangedSubviews: [disconnectButton, keyboardButton,
                                                     mouseButton, settingsButton])
        buttons.distribution = .equalSpacing
        buttons.alignment = .center
        buttons.translatesAutoresizingMaskIntoConstraints = false
        strip.addSubview(buttons)
        addSubview(chips)

        buildChip.name = "Build"
        buildChip.show(DuoBuild.label)
        buildChip.translatesAutoresizingMaskIntoConstraints = false
        strip.addSubview(buildChip)

        // The strip sits just under the fold, and moves up if the keyboard needs the room
        stripTop = strip.topAnchor.constraint(equalTo: topAnchor)
        stripTop.priority = .defaultHigh
        stripLeading = strip.leadingAnchor.constraint(equalTo: leadingAnchor)
        stripTrailing = strip.trailingAnchor.constraint(equalTo: trailingAnchor)
        stripAboveKeyboard = strip.bottomAnchor.constraint(lessThanOrEqualTo: keyboardLayoutGuide.topAnchor)

        NSLayoutConstraint.activate([
            stripTop,
            stripAboveKeyboard,
            stripLeading,
            stripTrailing,
            strip.heightAnchor.constraint(equalToConstant: Self.stripHeight),

            buttons.leadingAnchor.constraint(equalTo: strip.leadingAnchor, constant: 16),
            buttons.trailingAnchor.constraint(equalTo: strip.trailingAnchor, constant: -16),
            buttons.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            disconnectButton.widthAnchor.constraint(equalToConstant: 128),
            disconnectButton.heightAnchor.constraint(equalToConstant: 44),

            buildChip.leadingAnchor.constraint(equalTo: disconnectButton.trailingAnchor, constant: 6),
            buildChip.trailingAnchor.constraint(lessThanOrEqualTo: keyboardButton.leadingAnchor, constant: -4),
            buildChip.centerYAnchor.constraint(equalTo: disconnectButton.centerYAnchor),

            chips.topAnchor.constraint(equalTo: strip.bottomAnchor),
            chips.centerXAnchor.constraint(equalTo: strip.centerXAnchor),
            chips.widthAnchor.constraint(lessThanOrEqualTo: strip.widthAnchor, constant: -24),
        ])

        for button in [keyboardButton, mouseButton, settingsButton] {
            button.widthAnchor.constraint(equalToConstant: 52).isActive = true
            button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
    }

    private func startMoving() {
        if systemKeyboardVisible {
            onToggleKeyboard?()
        }
        showKeys(false)
        setEditing(true)
    }

    private func setEditing(_ editing: Bool) {
        guard editing != gamepad.isEditing else { return }
        gamepad.isEditing = editing
        settingsButton.setImage(UIImage(systemName: editing ? "checkmark" : "gearshape"), for: .normal)
        settingsButton.accessibilityLabel = editing ? "Done moving controls" : "Settings"
        highlight(settingsButton, editing)
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    private func highlight(_ button: UIButton, _ on: Bool) {
        DuoStyle.paint(button, tint: on ? DuoStyle.accent : nil, border: on ? DuoStyle.accent : nil)
    }

    // MARK: - Settings and themes

    @objc private func settingsTapped() {
        if gamepad.isEditing {
            setEditing(false)
        } else if settingsView != nil {
            closeSettings()
        } else {
            openSettings()
        }
    }

    private func openSettings() {
        if systemKeyboardVisible {
            onToggleKeyboard?()
        }
        releaseControls()
        let view = DuoSettingsView()
        view.onAction = { [weak self] action in self?.handle(action) }
        addSubview(view)
        settingsView = view
        refreshSettings()
        highlight(settingsButton, true)
        setNeedsLayout()
        UIAccessibility.post(notification: .layoutChanged, argument: view)
    }

    private func closeSettings() {
        guard let view = settingsView else { return }
        importer.cancel()
        view.removeFromSuperview()
        settingsView = nil
        highlight(settingsButton, false)
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    private func refreshSettings() {
        guard let settingsView else { return }
        var themes = DuoTheme.builtIn.map { (id: $0.id, name: $0.name) }
        if let imported = DuoThemeStore.imported() {
            themes.append((id: imported.id, name: imported.name))
        }
        settingsView.state = DuoSettingsView.State(statsShown: !chips.isHidden, rotationLocked: rotationLocked,
                                                   showsSwap: showsSwap, canSwap: canSwap,
                                                   canMove: inputEnabled, themes: themes,
                                                   themeID: DuoStyle.theme.id)
    }

    private func handle(_ action: DuoSettingsView.Action) {
        switch action {
        case .close:
            closeSettings()
        case .stats:
            toggleStats()
        case .lock:
            onToggleLock?()
        case .swap:
            onSwapHalves?()
        case .move:
            closeSettings()
            startMoving()
        case .reset:
            gamepad.resetLayout()
        case .theme(let id):
            let theme = id == DuoTheme.importedID
                ? DuoThemeStore.imported() : DuoTheme.builtIn.first { $0.id == id }
            if let theme {
                preview(theme, file: nil)
            }
        case .files:
            if let owner = owningController {
                importer.pickFile(from: owner)
            }
        case .link:
            if let owner = owningController {
                importer.askForLink(from: owner)
            }
        case .cancelLoading:
            importer.cancel()
        }
    }

    private func setUpImporter() {
        importer.onLoading = { [weak self] in self?.settingsView?.showLoading() }
        importer.onError = { [weak self] message in self?.settingsView?.showError(message) }
        importer.onDismiss = { [weak self] in self?.onDialogClosed?() }
        importer.onTheme = { [weak self] theme, file in
            guard self?.settingsView != nil else { return }
            self?.preview(theme, file: file)
        }
    }

    private var owningController: UIViewController? {
        var responder: UIResponder? = self
        while let next = responder?.next {
            if let controller = next as? UIViewController {
                return controller
            }
            responder = next
        }
        return nil
    }

    /// Shows a theme on the controller, where it can be pressed without reaching the PC,
    /// until Apply or Cancel
    private func preview(_ theme: DuoTheme, file: Data?) {
        closeSettings()
        showKeys(false)
        previewed = (theme, file)
        gamepad.isMuted = true
        show(theme)

        let bar = DuoPreviewBar(name: theme.name)
        bar.onApply = { [weak self] in self?.endPreview(apply: true) }
        bar.onCancel = { [weak self] in self?.endPreview(apply: false) }
        addSubview(bar)
        previewBar = bar
        strip.isHidden = true
        setNeedsLayout()
        UIAccessibility.post(notification: .screenChanged, argument: bar)
    }

    private func endPreview(apply: Bool) {
        guard let previewed else { return }
        self.previewed = nil
        // Let go while still muted
        releaseControls()
        gamepad.isMuted = false
        previewBar?.removeFromSuperview()
        previewBar = nil
        strip.isHidden = false
        let saved = apply && DuoThemeStore.apply(previewed.theme, file: previewed.file)
        show(saved ? previewed.theme : DuoThemeStore.current())
        if apply && !saved {
            openSettings()
            settingsView?.showError("The theme couldn't be saved.")
        }
        UIAccessibility.post(notification: .screenChanged, argument: nil)
    }

    private func show(_ theme: DuoTheme) {
        releaseControls()
        DuoStyle.theme = theme

        func retheme(_ view: UIView) {
            (view as? DuoThemed)?.applyTheme()
            view.subviews.forEach(retheme)
        }
        retheme(self)
        DuoStyle.paint(disconnectButton, tint: DuoStyle.danger,
                       border: DuoStyle.danger.withAlphaComponent(0.6))
        highlight(settingsButton, false)
        highlight(mouseButton, gamepad.showsMousePad)
        updateKeyboardButton()
        gamepad.setNeedsLayout()
        keys.setNeedsLayout()
    }

    @objc private func keyboardTapped() {
        closeSettings()
        // A system keyboard can still be up, from the three-finger tap or from before folding
        if systemKeyboardVisible {
            onToggleKeyboard?()
        } else {
            showKeys(keys.isHidden)
        }
    }

    @objc private func mouseTapped() {
        closeSettings()
        let open = !gamepad.showsMousePad
        setEditing(false)
        if open {
            // The pad is part of the controller, so either keyboard has to make way
            if systemKeyboardVisible {
                onToggleKeyboard?()
            }
            if !keys.isHidden {
                showKeys(false)
            }
        }
        showMousePad(open)
    }

    private func toggleStats() {
        chips.isHidden.toggle()
        refreshSettings()
        // The controller gives up or takes back the chips' row
        releaseControls()
        setNeedsLayout()
    }

    @objc private func keyboardWillShow() {
        // The keyboard covers the controller, so nothing may stay held. Never show two.
        systemKeyboardVisible = true
        showKeys(false)
        showMousePad(false)
    }

    @objc private func keyboardWillHide() {
        systemKeyboardVisible = false
        updateKeyboardButton()
    }

    private func updateKeyboardButton() {
        let visible = systemKeyboardVisible || !keys.isHidden
        highlight(keyboardButton, visible)
    }

    // MARK: - Disconnect confirmation

    // A card on the lower half, rather than a system alert, so it stays under the thumbs
    @objc private func disconnectTapped() {
        guard confirmView == nil else { return }
        if systemKeyboardVisible {
            onToggleKeyboard?()
        }
        closeSettings()
        showKeys(false)
        showMousePad(false)

        let dim = DuoDimView()
        dim.onEscape = { [weak self] in self?.dismissConfirm() }
        dim.backgroundColor = UIColor.black.withAlphaComponent(0.7)
        dim.accessibilityViewIsModal = true

        let title = UILabel()
        title.text = "End stream?"
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        title.textColor = DuoStyle.text
        let message = UILabel()
        message.text = "Your game keeps running on the PC."
        message.font = .systemFont(ofSize: 14)
        message.textColor = DuoStyle.text
        message.numberOfLines = 0

        let keep = DuoStyle.button(symbol: nil, title: "Keep playing")
        let end = DuoStyle.button(symbol: nil, title: "Disconnect")
        DuoStyle.paint(end, tint: DuoStyle.danger, border: DuoStyle.danger.withAlphaComponent(0.6))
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
        card.backgroundColor = DuoStyle.card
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
            endPreview(apply: false)
            closeSettings()
            showKeys(false)
            showMousePad(false)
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

        let padTop = top + Self.stripHeight + (chips.isHidden ? 0 : Self.chipRowHeight)
        gamepad.frame = CGRect(x: contentInsets.left,
                               y: padTop,
                               width: max(0, bounds.width - contentInsets.left - contentInsets.right),
                               height: max(0, bounds.height - contentInsets.bottom - padTop))
        keys.frame = gamepad.frame
        settingsView?.frame = gamepad.frame
        previewBar?.frame = CGRect(x: contentInsets.left, y: top,
                                   width: gamepad.frame.width, height: Self.stripHeight)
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
private class DuoControl: UIView, DuoThemed {
    func letGo() {}

    func applyTheme() {
        backgroundColor = DuoStyle.control
        showEditing(false)
    }

    /// Marks the control as one that can be dragged
    func showEditing(_ editing: Bool) {
        layer.borderColor = (editing ? DuoStyle.accent : DuoStyle.border).cgColor
        layer.borderWidth = editing ? 2 : 1
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = DuoStyle.control
        layer.borderWidth = 1
        layer.borderColor = DuoStyle.border.cgColor
        DuoStyle.addDepth(to: layer)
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
    private let color: () -> UIColor

    init(_ title: String, name: String, color: @escaping () -> UIColor = { DuoStyle.text }) {
        self.color = color
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        accessibilityLabel = name
        label.text = title
        label.textColor = color()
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

    override func applyTheme() {
        super.applyTheme()
        label.textColor = color()
    }

    private func setPressed(_ pressed: Bool) {
        backgroundColor = pressed ? DuoStyle.pressed : DuoStyle.control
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

    override func applyTheme() {
        super.applyTheme()
        knob.backgroundColor = DuoStyle.border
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

    // Stays clear: only the cross is filled
    override func applyTheme() {
        shape.fillColor = DuoStyle.control.cgColor
        showEditing(false)
        setNeedsLayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        let a = w / 3, b = w * 2 / 3, c = h / 3, d = h * 2 / 3
        let corners: [(CGFloat, CGFloat)] = [(b, 0), (b, c), (w, c), (w, d), (b, d), (b, h),
                                             (a, h), (a, d), (0, d), (0, c), (a, c), (a, 0)]
        // Square corners unless the theme rounds them
        let radius = (DuoStyle.theme.roundness ?? 0) * min(w, h) / 9
        let path = CGMutablePath()
        path.move(to: CGPoint(x: w / 2, y: 0))
        for (index, corner) in corners.enumerated() {
            let next = corners[(index + 1) % corners.count]
            path.addArc(tangent1End: CGPoint(x: corner.0, y: corner.1),
                        tangent2End: CGPoint(x: next.0, y: next.1), radius: radius)
        }
        path.closeSubpath()
        shape.path = path
    }

    private func update(_ newFlags: Int32) {
        guard newFlags != flags else { return }
        flags = newFlags
        shape.fillColor = (flags == 0 ? DuoStyle.control : DuoStyle.pressed).cgColor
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

    // The cross is a shape, not the layer's border
    override func showEditing(_ editing: Bool) {
        shape.strokeColor = (editing ? DuoStyle.accent : DuoStyle.border).cgColor
        shape.lineWidth = editing ? 2 : 1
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

/// An event that holds only the mouse pad's touches. RelativeTouchHandler counts every
/// touch on the screen, so a thumb on a stick would otherwise turn a move into a scroll.
private final class DuoPadEvent: UIEvent {
    var touches = Set<UITouch>()
    override var allTouches: Set<UITouch>? { touches }
}

/// A laptop-style touchpad. The handler does what it does for touches on the video: drag
/// to move, tap to click, two-finger tap and scroll, long press to drag.
private final class DuoMousePad: DuoControl {
    var handler: UIResponder?
    /// While on, touches only show the pressed colour
    var isMuted = false
    private var live: UIResponder? { isMuted ? nil : handler }
    private let event = DuoPadEvent()
    private let label = UILabel()

    init() {
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        accessibilityLabel = "Mouse pad"
        accessibilityTraits = .allowsDirectInteraction
        label.text = "MOUSE"
        label.textColor = DuoStyle.border
        label.font = .systemFont(ofSize: 12, weight: .semibold)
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

    override func applyTheme() {
        super.applyTheme()
        label.textColor = DuoStyle.border
    }

    /// Releases a held mouse button and forgets the fingers, without clicking
    override func letGo() {
        guard !event.touches.isEmpty else { return }
        event.touches.removeAll()
        backgroundColor = DuoStyle.control
        live?.touchesCancelled([], with: nil)
    }

    override func touchesBegan(_ began: Set<UITouch>, with _: UIEvent?) {
        event.touches.formUnion(began)
        backgroundColor = DuoStyle.pressed.withAlphaComponent(DuoStyle.pressed.cgColor.alpha * 0.36)
        live?.touchesBegan(began, with: event)
    }

    override func touchesMoved(_ moved: Set<UITouch>, with _: UIEvent?) {
        let ours = moved.intersection(event.touches)
        if !ours.isEmpty {
            live?.touchesMoved(ours, with: event)
        }
    }

    override func touchesEnded(_ ended: Set<UITouch>, with _: UIEvent?) {
        let ours = ended.intersection(event.touches)
        guard !ours.isEmpty else { return }
        // The handler compares the ended touches with all of them, so remove them after
        live?.touchesEnded(ours, with: event)
        event.touches.subtract(ours)
        if event.touches.isEmpty {
            backgroundColor = DuoStyle.control
        }
    }

    override func touchesCancelled(_ cancelled: Set<UITouch>, with _: UIEvent?) {
        if !cancelled.isDisjoint(with: event.touches) {
            letGo()
        }
    }
}

/// The Xbox-style pad: the arrangement of board A of the mockups, spread out to the edges.
/// Controls can be dragged elsewhere; those keep their place across launches.
private final class DuoGamepadView: UIView {
    var output: DuoGamepadOutput?
    /// Nothing reaches the host while muted, as when previewing a theme
    var isMuted = false {
        didSet { mousePad.isMuted = isMuted }
    }
    private var live: DuoGamepadOutput? { isMuted ? nil : output }
    /// Told where the sticks, d-pad and face buttons ended up
    var onArranged: (([CGRect]) -> Void)?
    var swapABXY = false {
        didSet { setNeedsLayout() }
    }

    private let lt = DuoButton("LT", name: "Left trigger")
    private let lb = DuoButton("LB", name: "Left bumper")
    private let rb = DuoButton("RB", name: "Right bumper")
    private let rt = DuoButton("RT", name: "Right trigger")
    private let view = DuoButton("⧉", name: "View")
    private let menu = DuoButton("≡", name: "Menu")
    private let guide = DuoButton("◎", name: "Guide", color: { DuoStyle.accent })
    private let a = DuoButton("A", name: "A", color: { DuoStyle.green })
    private let b = DuoButton("B", name: "B", color: { DuoStyle.danger })
    private let x = DuoButton("X", name: "X", color: { DuoStyle.blue })
    private let y = DuoButton("Y", name: "Y", color: { DuoStyle.amber })
    private let leftStick = DuoStick(name: "Left stick")
    private let rightStick = DuoStick(name: "Right stick")
    private let dpad = DuoDPad()
    let mousePad = DuoMousePad()

    /// The mouse pad stays out of the way until asked for
    var showsMousePad = false {
        didSet {
            guard showsMousePad != oldValue else { return }
            if !showsMousePad {
                mousePad.letGo()
            }
            updateMousePad()
        }
    }

    /// Also shown while controls are being moved, so that it can be placed
    private func updateMousePad() {
        mousePad.isHidden = !(showsMousePad || isEditing)
    }

    // The mouse pad goes first, so the buttons stay above it
    private var controls: [DuoControl] {
        [mousePad, lt, lb, rb, rt, view, menu, guide, a, b, x, y, leftStick, rightStick, dpad]
    }

    private static let layoutKey = "DuoControlLayout"

    /// Where moved controls go: centres as fractions of the pad, so they fit any pad size
    private var moved = DuoGamepadView.savedLayout()
    /// The touch dragging a control, and how far from its centre it grabbed
    private var drag: (touch: UITouch, control: DuoControl, grab: CGSize)?

    /// While on, touches move the controls instead of pressing them
    var isEditing = false {
        didSet {
            guard isEditing != oldValue else { return }
            releaseAll()
            for control in controls {
                // Touches then land on the pad itself, and nothing reaches the host
                control.isUserInteractionEnabled = !isEditing
                control.showEditing(isEditing)
            }
            updateMousePad()
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        controls.forEach(addSubview)
        updateMousePad()

        let buttonFlags: [(DuoButton, Int32)] = [(lb, LB_FLAG), (rb, RB_FLAG), (view, BACK_FLAG),
                                                 (menu, PLAY_FLAG), (guide, SPECIAL_FLAG), (a, A_FLAG),
                                                 (b, B_FLAG), (x, X_FLAG), (y, Y_FLAG)]
        for (button, flag) in buttonFlags {
            button.onChange = { [weak self] pressed in self?.live?.set(flag, pressed: pressed) }
        }
        lt.onChange = { [weak self] pressed in self?.live?.leftTrigger(pressed ? 0xFF : 0) }
        rt.onChange = { [weak self] pressed in self?.live?.rightTrigger(pressed ? 0xFF : 0) }
        leftStick.onMove = { [weak self] x, y in self?.live?.stick(left: true, x: x, y: y) }
        rightStick.onMove = { [weak self] x, y in self?.live?.stick(left: false, x: x, y: y) }
        leftStick.onClick = { [weak self] pressed in self?.live?.set(LS_CLK_FLAG, pressed: pressed) }
        rightStick.onClick = { [weak self] pressed in self?.live?.set(RS_CLK_FLAG, pressed: pressed) }
        dpad.onChange = { [weak self] flags in self?.live?.dpad(flags) }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func releaseAll() {
        endDrag()
        controls.forEach { $0.letGo() }
    }

    func resetLayout() {
        drag = nil
        moved = [:]
        UserDefaults.standard.removeObject(forKey: Self.layoutKey)
        setNeedsLayout()
    }

    private static func savedLayout() -> [String: CGPoint] {
        let saved = UserDefaults.standard.dictionary(forKey: layoutKey) ?? [:]
        return saved.compactMapValues { value in
            guard let pair = value as? [Double], pair.count == 2,
                  pair.allSatisfy({ $0.isFinite }) else { return nil }
            return CGPoint(x: pair[0], y: pair[1])
        }
    }

    private func endDrag() {
        guard drag != nil else { return }
        drag = nil
        UserDefaults.standard.set(moved.mapValues { [Double($0.x), Double($0.y)] }, forKey: Self.layoutKey)
    }

    /// The name a control's position is saved under. The face buttons go by their place in
    /// the diamond, so the A/B, X/Y swap still works after they have been moved.
    private func slot(of control: DuoControl) -> String {
        let names: [(DuoControl, String)] = [
            (lt, "lt"), (lb, "lb"), (rb, "rb"), (rt, "rt"), (view, "view"), (menu, "menu"),
            (guide, "guide"), (leftStick, "leftStick"), (rightStick, "rightStick"), (dpad, "dpad"),
            (mousePad, "mousePad"),
            (swapABXY ? b : a, "faceBottom"), (swapABXY ? a : b, "faceRight"),
            (swapABXY ? y : x, "faceLeft"), (swapABXY ? x : y, "faceTop"),
        ]
        return names.first { $0.0 === control }?.1 ?? ""
    }

    /// Keeps the whole of a control of this size on the pad
    private func clamped(_ center: CGPoint, _ size: CGSize) -> CGPoint {
        CGPoint(x: max(size.width / 2, min(center.x, bounds.width - size.width / 2)),
                y: max(size.height / 2, min(center.y, bounds.height - size.height / 2)))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEditing else { return super.touchesBegan(touches, with: event) }
        guard drag == nil, let touch = touches.first else { return }
        let point = touch.location(in: self)
        func distance(_ control: UIView) -> CGFloat {
            hypot(control.center.x - point.x, control.center.y - point.y)
        }
        // Where controls overlap, the one whose centre is nearest
        guard let control = controls.filter({ $0.frame.contains(point) })
            .min(by: { distance($0) < distance($1) }) else { return }
        drag = (touch, control, CGSize(width: point.x - control.center.x, height: point.y - control.center.y))
        // The mouse pad is big, so it stays behind, where it can't bury the buttons
        if control !== mousePad {
            bringSubviewToFront(control)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEditing else { return super.touchesMoved(touches, with: event) }
        guard let drag, touches.contains(drag.touch), bounds.width > 0, bounds.height > 0 else { return }
        let point = drag.touch.location(in: self)
        let center = clamped(CGPoint(x: point.x - drag.grab.width, y: point.y - drag.grab.height),
                             drag.control.bounds.size)
        moved[slot(of: drag.control)] = CGPoint(x: center.x / bounds.width, y: center.y / bounds.height)
        setNeedsLayout()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEditing else { return super.touchesEnded(touches, with: event) }
        if let drag, touches.contains(drag.touch) {
            endDrag()
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isEditing else { return super.touchesCancelled(touches, with: event) }
        touchesEnded(touches, with: event)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // Sizes are for a 660 x 390 area, and never below a 44 pt touch target
        let scale = min(bounds.width / 660, bounds.height / 390, 1.2)
        func size(_ value: CGFloat) -> CGFloat {
            max(44, value * scale)
        }
        func place(_ control: UIView, _ center: CGPoint, _ width: CGFloat, _ height: CGFloat, radius: CGFloat) {
            control.bounds = CGRect(x: 0, y: 0, width: width, height: height)
            control.center = center
            // Sticks stay round, and the d-pad draws its own shape
            let fixed = control === leftStick || control === rightStick || control === dpad
            control.layer.cornerRadius = fixed ? radius : DuoStyle.radius(control.bounds.size, radius,
                                                                          most: control === mousePad ? 32 : .greatestFiniteMagnitude)
        }

        // Shoulders in the top corners
        let edge: CGFloat = 12
        let shoulderWidth = size(96)
        let shoulderHeight = size(48)
        let shoulderY = 4 + shoulderHeight / 2
        let outer = edge + shoulderWidth / 2
        let inner = outer + shoulderWidth + 10
        for (button, centerX) in [(lt, outer), (lb, inner), (rb, bounds.width - inner), (rt, bounds.width - outer)] {
            place(button, CGPoint(x: centerX, y: shoulderY), shoulderWidth, shoulderHeight, radius: 12)
        }

        // Everything else in fractions of the area under them, kept inside it
        let top = shoulderY + shoulderHeight / 2 + 8
        func at(_ x: CGFloat, _ y: CGFloat, _ side: CGFloat) -> CGPoint {
            let half = side / 2
            return CGPoint(x: min(max(x * bounds.width, edge + half), bounds.width - edge - half),
                           y: max(min(top + y * (bounds.height - top), bounds.height - half - 4), top + half))
        }

        let stick = size(140)
        place(leftStick, at(0.14, 0.30, stick), stick, stick, radius: stick / 2)
        let cross = size(134)
        place(dpad, at(0.26, 0.76, cross), cross, cross, radius: 0)
        let smallStick = size(130)
        place(rightStick, at(0.69, 0.76, smallStick), smallStick, smallStick, radius: smallStick / 2)

        // A diamond that keeps its shape, so the four never overlap
        let face = size(60)
        let spread = face * 1.09
        let middle = at(0.84, 0.34, spread * 2 + face)
        // Same swap as the stock on-screen controls: A with B, X with Y
        place(swapABXY ? b : a, CGPoint(x: middle.x, y: middle.y + spread), face, face, radius: face / 2)
        place(swapABXY ? a : b, CGPoint(x: middle.x + spread, y: middle.y), face, face, radius: face / 2)
        place(swapABXY ? y : x, CGPoint(x: middle.x - spread, y: middle.y), face, face, radius: face / 2)
        place(swapABXY ? x : y, CGPoint(x: middle.x, y: middle.y - spread), face, face, radius: face / 2)

        // View, Guide and Menu between the bumpers, which leaves the middle to the mouse pad
        let small = size(56)
        let pill = size(44)
        let apart = small + 6
        place(view, CGPoint(x: bounds.width / 2 - apart, y: shoulderY), small, pill, radius: pill / 2)
        place(guide, CGPoint(x: bounds.width / 2, y: max(shoulderY, small / 2)), small, small, radius: small / 2)
        place(menu, CGPoint(x: bounds.width / 2 + apart, y: shoulderY), small, pill, radius: pill / 2)

        // The mouse pad fills what is left in the middle: right of the left stick, left of
        // the face buttons, above the d-pad and the right stick
        let left = leftStick.frame.maxX + 8
        let right = middle.x - spread - face / 2 - 8
        let bottom = min(dpad.frame.minY, rightStick.frame.minY) - 8
        let width = max(44, right - left)
        let height = max(44, bottom - top)
        place(mousePad, CGPoint(x: left + width / 2, y: top + height / 2), width, height, radius: 14)

        // Moved controls, over the default arrangement
        for control in controls {
            guard let fraction = moved[slot(of: control)] else { continue }
            control.center = clamped(CGPoint(x: fraction.x * bounds.width, y: fraction.y * bounds.height),
                                     control.bounds.size)
        }

        // The face buttons are one stone while they are together
        let faces = [b, x, y].reduce(a.frame) { $0.union($1.frame) }
        let together = max(faces.width, faces.height) <= face * 4
        onArranged?([leftStick.frame, rightStick.frame, dpad.frame]
            + (together ? [faces] : [a.frame, b.frame, x.frame, y.frame]))
    }
}

// MARK: - Keyboard

private final class DuoKey: UIButton, DuoThemed {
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
        titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLabel?.adjustsFontSizeToFitWidth = true
        layer.borderWidth = 1
        accessibilityLabel = name
        accessibilityTraits = .keyboardKey
        applyTheme()
    }

    func applyTheme() {
        setTitleColor(DuoStyle.text, for: .normal)
        updateColors()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = DuoStyle.radius(bounds.size, 8)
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
        backgroundColor = isHighlighted ? DuoStyle.pressed : DuoStyle.control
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
