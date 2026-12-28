//
//  DuoThemeUI.swift
//  Moonlight
//
//  The settings card on the lower half, the bar shown while a theme is previewed, and
//  loading a theme file from Files or an https link.
//

import UIKit
import UniformTypeIdentifiers

/// Everything that used to have its own button in the strip, and the themes
final class DuoSettingsView: UIView {
    struct State {
        var statsShown = false
        var rotationLocked = false
        var showsSwap = false
        var canSwap = false
        /// Only once the stream is connected
        var canMove = false
        var themes: [(id: String, name: String)] = []
        var themeID = ""
    }

    enum Action {
        case close, stats, lock, swap, move, reset
        case theme(String)
        case files, link, cancelLoading
    }

    private enum Page {
        case main, source, loading
    }

    var onAction: ((Action) -> Void)?
    var state = State() {
        didSet { rebuild() }
    }

    private var page = Page.main
    private var message: String?
    private var resetArmed = false
    private let card = UIView()
    private let scroll = UIScrollView()
    private let rows = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor.black.withAlphaComponent(0.5)
        card.backgroundColor = DuoStyle.card
        card.layer.cornerRadius = 16
        rows.axis = .vertical
        rows.spacing = 10

        for view in [card, scroll, rows] {
            view.translatesAutoresizingMaskIntoConstraints = false
        }
        addSubview(card)
        card.addSubview(scroll)
        scroll.addSubview(rows)

        let width = card.widthAnchor.constraint(equalToConstant: 600)
        width.priority = .defaultHigh
        NSLayoutConstraint.activate([
            width,
            card.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -24),
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            card.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
            scroll.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            scroll.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12),
            scroll.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            scroll.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            rows.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            rows.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            rows.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            rows.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            rows.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func showLoading() {
        page = .loading
        message = nil
        rebuild()
    }

    func showError(_ text: String) {
        page = .main
        message = text
        rebuild()
        scroll.setContentOffset(.zero, animated: false)
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    override func accessibilityPerformEscape() -> Bool {
        onAction?(.close)
        return true
    }

    private func rebuild() {
        rows.arrangedSubviews.forEach { $0.removeFromSuperview() }

        if let message {
            rows.addArrangedSubview(label(message, color: DuoStyle.amber))
        }

        switch page {
        case .main:
            var top = [
                item(state.statsShown ? "Stats: on" : "Stats: off", on: state.statsShown) { [weak self] in
                    self?.onAction?(.stats)
                },
                item(state.rotationLocked ? "Rotation: locked" : "Rotation: free",
                     on: state.rotationLocked) { [weak self] in self?.onAction?(.lock) },
            ]
            if state.showsSwap {
                let swap = item("Swap halves") { [weak self] in self?.onAction?(.swap) }
                swap.isEnabled = state.canSwap
                top.append(swap)
            }
            add(top)

            let move = item("Move controls") { [weak self] in self?.onAction?(.move) }
            move.isEnabled = state.canMove
            let reset = item(resetArmed ? "Tap again to reset" : "Reset positions") { [weak self] in
                self?.resetTapped()
            }
            add([move, reset])

            rows.addArrangedSubview(label("Theme", color: DuoStyle.text))
            add(state.themes.map { theme in
                item(theme.name, on: theme.id == state.themeID) { [weak self] in
                    self?.onAction?(.theme(theme.id))
                }
            })
            add([item("Import theme") { [weak self] in self?.show(.source) },
                 item("Close") { [weak self] in self?.onAction?(.close) }])
            rows.addArrangedSubview(label("Build \(DuoBuild.label)", color: DuoStyle.text))

        case .source:
            rows.addArrangedSubview(label("Load the theme from", color: DuoStyle.text))
            add([item("Files") { [weak self] in self?.onAction?(.files) },
                 item("Web link (https)") { [weak self] in self?.onAction?(.link) }])
            add([item("Back") { [weak self] in self?.show(.main) }])

        case .loading:
            rows.addArrangedSubview(label("Loading the theme…", color: DuoStyle.text))
            add([item("Cancel") { [weak self] in
                self?.onAction?(.cancelLoading)
                self?.show(.main)
            }])
        }
    }

    private func show(_ newPage: Page) {
        page = newPage
        message = nil
        resetArmed = false
        rebuild()
    }

    private func resetTapped() {
        if resetArmed {
            resetArmed = false
            onAction?(.reset)
        } else {
            resetArmed = true
        }
        rebuild()
    }

    private func label(_ text: String, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        label.numberOfLines = 0
        return label
    }

    private func item(_ title: String, on: Bool = false, action: @escaping () -> Void) -> UIButton {
        let button = DuoStyle.button(symbol: nil, title: title)
        if on {
            DuoStyle.paint(button, tint: DuoStyle.accent, border: DuoStyle.accent)
            button.accessibilityTraits.insert(.selected)
        }
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.6
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    private func add(_ buttons: [UIButton]) {
        let row = UIStackView(arrangedSubviews: buttons)
        row.spacing = 8
        row.distribution = .fillEqually
        rows.addArrangedSubview(row)
    }
}

/// Takes the strip's place while a theme is tried out on the controller
final class DuoPreviewBar: UIView {
    var onApply: (() -> Void)?
    var onCancel: (() -> Void)?

    init(name: String) {
        super.init(frame: .zero)
        backgroundColor = DuoStyle.card

        let title = UILabel()
        title.text = "Preview: " + name
        title.textColor = DuoStyle.text
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let cancel = DuoStyle.button(symbol: nil, title: "Cancel")
        let apply = DuoStyle.button(symbol: "checkmark", title: "Apply")
        DuoStyle.paint(apply, tint: DuoStyle.accent, border: DuoStyle.accent)
        cancel.addAction(UIAction { [weak self] _ in self?.onCancel?() }, for: .touchUpInside)
        apply.addAction(UIAction { [weak self] _ in self?.onApply?() }, for: .touchUpInside)

        let row = UIStackView(arrangedSubviews: [title, cancel, apply])
        row.spacing = 12
        row.alignment = .center
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            cancel.widthAnchor.constraint(equalToConstant: 96),
            cancel.heightAnchor.constraint(equalToConstant: 44),
            apply.widthAnchor.constraint(equalToConstant: 112),
            apply.heightAnchor.constraint(equalToConstant: 44),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

/// Gets a theme file from Files or an https link, never more of it than the size limit.
/// Its own URLSession: nothing of the app's networking is involved.
final class DuoThemeImporter: NSObject, UIDocumentPickerDelegate, URLSessionDataDelegate {
    var onLoading: (() -> Void)?
    var onTheme: ((DuoTheme, Data) -> Void)?
    var onError: ((String) -> Void)?
    /// A picker or alert of ours has gone, so the stream can take the keyboard back
    var onDismiss: (() -> Void)?

    private weak var presented: UIViewController?
    private var session: URLSession?
    private var received = Data()
    private var failure: String?
    /// Goes up on cancel, so a result that arrives late is dropped
    private var generation = 0

    private static let tooLarge = "The file is larger than 4 MB."

    func pickFile(from owner: UIViewController) {
        guard owner.presentedViewController == nil else { return }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json, .plainText], asCopy: true)
        picker.delegate = self
        // A sheet over the stream: full screen would take the panel out of the window
        picker.modalPresentationStyle = .formSheet
        presented = picker
        owner.present(picker, animated: true)
    }

    func askForLink(from owner: UIViewController) {
        guard owner.presentedViewController == nil else { return }
        let alert = UIAlertController(title: "Theme link", message: "An https address of a theme file.",
                                      preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "https://"
            field.keyboardType = .URL
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.presented = nil
            self?.onDismiss?()
        })
        alert.addAction(UIAlertAction(title: "Load", style: .default) { [weak self, weak alert] _ in
            self?.presented = nil
            self?.download(alert?.textFields?.first?.text ?? "")
            self?.onDismiss?()
        })
        presented = alert
        owner.present(alert, animated: true)
    }

    func cancel() {
        generation += 1
        session?.invalidateAndCancel()
        session = nil
        received = Data()
        if let presented {
            presented.dismiss(animated: false)
            self.presented = nil
            onDismiss?()
        }
    }

    // MARK: - Files

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        presented = nil
        onDismiss?()
        guard let url = urls.first else { return }
        onLoading?()
        let request = generation
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var data: Data?
            if let handle = try? FileHandle(forReadingFrom: url) {
                // One byte over the limit is enough to know it is too large
                data = try? handle.read(upToCount: DuoTheme.maximumFileBytes + 1)
                try? handle.close()
            }
            DispatchQueue.main.async {
                self?.check(data, request: request, unreadable: "The file couldn't be read.")
            }
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        presented = nil
        onDismiss?()
    }

    // MARK: - Web

    private func download(_ address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https", url.host != nil else {
            onError?("The link must start with https://")
            return
        }
        onLoading?()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 30
        received = Data()
        failure = nil
        session?.invalidateAndCancel()
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        session?.dataTask(with: url).resume()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        guard request.url?.scheme?.lowercased() == "https" else {
            failure = "The link leads to an address that isn't https."
            completionHandler(nil)
            task.cancel()
            return
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if (response as? HTTPURLResponse)?.statusCode != 200 {
            failure = "The link didn't give a file."
        } else if response.expectedContentLength > Int64(DuoTheme.maximumFileBytes) {
            failure = Self.tooLarge
        }
        completionHandler(failure == nil ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard session === self.session, failure == nil else { return }
        received.append(data)
        if received.count > DuoTheme.maximumFileBytes {
            failure = Self.tooLarge
            received = Data()
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        session.finishTasksAndInvalidate()
        // A cancelled or replaced download says nothing
        guard session === self.session else { return }
        self.session = nil
        let data = received
        received = Data()
        if let failure {
            onError?(failure)
        } else {
            check(error == nil ? data : nil, request: generation, unreadable: "The download failed.")
        }
    }

    // MARK: -

    /// Decodes off the main queue, as a picture can take a moment
    private func check(_ data: Data?, request: Int, unreadable: String) {
        guard request == generation else { return }
        guard let data else {
            onError?(unreadable)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try DuoTheme.parse(data) }
            DispatchQueue.main.async {
                guard let self, request == self.generation else { return }
                switch result {
                case .success(let theme):
                    self.onTheme?(theme, data)
                case .failure(let error):
                    self.onError?((error as? DuoThemeError)?.message ?? "The theme couldn't be read.")
                }
            }
        }
    }
}
