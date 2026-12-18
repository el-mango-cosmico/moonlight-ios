//
//  DuoControlPanel.swift
//  Moonlight
//
//  The tabletop layout of an iPhone Duo stream: video above the fold; below it a status
//  strip and controls.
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

    func show(_ value: String, warning: Bool = false, color: UIColor = DuoStyle.text) {
        text = value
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
            stripTop.constant = foldFrame.maxY + Self.foldMargin
            setNeedsLayout()
        }
    }

    @objc var onDisconnect: (() -> Void)?
    @objc var onToggleKeyboard: (() -> Void)?
    /// Asks the owner to call `showStats`, about once a second
    @objc var onStatsNeeded: (() -> Void)?

    private let videoAspectRatio: CGSize
    private let lowerBackground = UIView()

    private let strip = UIView()
    private var stripTop: NSLayoutConstraint!
    private let disconnectButton = DuoStyle.button(symbol: "power", title: "Disconnect",
                                                   tint: DuoStyle.danger,
                                                   border: DuoStyle.danger.withAlphaComponent(0.6))
    private let keyboardButton = DuoStyle.button(symbol: "keyboard", title: nil, tint: DuoStyle.text)
    private let statsButton = DuoStyle.button(symbol: "chart.bar", title: nil, tint: DuoStyle.text)
    private let fpsChip = DuoChip()
    private let latencyChip = DuoChip()
    private let dropChip = DuoChip()
    private let videoChip = DuoChip()
    private let chips = UIStackView()
    private var statsTimer: Timer?
    private var keyboardVisible = false
    private var confirmView: UIView?

    @objc init(videoWidth: Int, videoHeight: Int) {
        videoAspectRatio = videoWidth > 0 && videoHeight > 0
            ? CGSize(width: videoWidth, height: videoHeight)
            : CGSize(width: 16, height: 9)
        super.init(frame: .zero)

        lowerBackground.backgroundColor = DuoStyle.background
        addSubview(lowerBackground)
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

        for chip in [fpsChip, latencyChip, dropChip, videoChip] {
            chips.addArrangedSubview(chip)
        }
        chips.spacing = 6
        chips.alignment = .center
        chips.translatesAutoresizingMaskIntoConstraints = false

        disconnectButton.accessibilityLabel = "Disconnect"
        keyboardButton.accessibilityLabel = "Keyboard"
        statsButton.accessibilityLabel = "Hide stats"
        disconnectButton.addTarget(self, action: #selector(disconnectTapped), for: .touchUpInside)
        keyboardButton.addTarget(self, action: #selector(keyboardTapped), for: .touchUpInside)
        statsButton.addTarget(self, action: #selector(statsTapped), for: .touchUpInside)

        for view in [disconnectButton, chips, keyboardButton, statsButton] as [UIView] {
            strip.addSubview(view)
        }

        // The strip sits just under the fold, and moves up if the keyboard needs the room
        stripTop = strip.topAnchor.constraint(equalTo: topAnchor)
        stripTop.priority = .defaultHigh
        let chipsCentered = chips.centerXAnchor.constraint(equalTo: strip.centerXAnchor)
        chipsCentered.priority = .defaultHigh

        NSLayoutConstraint.activate([
            stripTop,
            strip.bottomAnchor.constraint(lessThanOrEqualTo: keyboardLayoutGuide.topAnchor),
            strip.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            strip.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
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

            chipsCentered,
            chips.centerYAnchor.constraint(equalTo: strip.centerYAnchor),
            chips.leadingAnchor.constraint(greaterThanOrEqualTo: disconnectButton.trailingAnchor, constant: 8),
            chips.trailingAnchor.constraint(lessThanOrEqualTo: keyboardButton.leadingAnchor, constant: -8),
        ])
    }

    @objc private func keyboardTapped() {
        onToggleKeyboard?()
    }

    @objc private func statsTapped() {
        chips.isHidden.toggle()
        statsButton.accessibilityLabel = chips.isHidden ? "Show stats" : "Hide stats"
    }

    @objc private func keyboardWillShow() {
        setKeyboardVisible(true)
    }

    @objc private func keyboardWillHide() {
        setKeyboardVisible(false)
    }

    private func setKeyboardVisible(_ visible: Bool) {
        keyboardVisible = visible
        keyboardButton.tintColor = visible ? DuoStyle.accent : DuoStyle.text
        keyboardButton.layer.borderColor = (visible ? DuoStyle.accent : DuoStyle.border).cgColor
    }

    // MARK: - Disconnect confirmation

    // A card on the lower half, rather than a system alert, so it stays under the thumbs
    @objc private func disconnectTapped() {
        guard confirmView == nil else { return }
        if keyboardVisible {
            onToggleKeyboard?()
        }

        let dim = UIView()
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
            card.bottomAnchor.constraint(equalTo: dim.safeAreaLayoutGuide.bottomAnchor, constant: -24),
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
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        subviews.contains { !$0.isHidden && $0.frame.contains(point) }
    }
}
