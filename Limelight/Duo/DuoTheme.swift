//
//  DuoTheme.swift
//  Moonlight
//
//  Themes for the iPhone Duo controller: the built-in ones, the theme file (one JSON file,
//  any background picture inside it) and where the chosen one is kept. See docs/THEMES.md.
//

import ImageIO
import UIKit

/// The theme file as written. Codable both ways, so that a theme can later be written out too.
struct DuoThemeFile: Codable {
    struct Colors: Codable {
        var background: String?
        var button: String?
        var border: String?
        var accent: String?
        var text: String?
        var pressed: String?
    }

    var version: Int
    var name: String
    var colors: Colors?
    /// 0 is solid buttons, 1 is as see-through as they get
    var seeThrough: Double?
    /// 0 is square corners, 1 is fully round. Left out, the controls keep their own shapes.
    var cornerRoundness: Double?
    /// A PNG or JPEG in base64
    var backgroundImage: String?
}

struct DuoThemeError: Error {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}

struct DuoTheme {
    /// What is drawn behind the controls
    enum Art {
        case shell, garden, plain
    }

    static let maximumFileBytes = 4 * 1024 * 1024
    /// Largest picture accepted, in pixels. It is scaled down to `drawnImageSide` for use.
    private static let maximumImagePixels = 4096 * 4096
    private static let drawnImageSide = 2048
    static let importedID = "imported"

    var id: String
    var name: String
    var art = Art.plain
    var background: UIColor
    /// Already carries the see-through level
    var button: UIColor
    var border: UIColor
    var accent: UIColor
    var text: UIColor
    var pressed: UIColor
    /// Behind the cards and the preview bar. Always solid.
    var card: UIColor
    var roundness: CGFloat?
    var image: UIImage?

    static func color(_ rgb: Int, _ alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat((rgb >> 16) & 0xFF) / 255,
                green: CGFloat((rgb >> 8) & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255,
                alpha: alpha)
    }

    /// The see-through purple shell the app already had
    static let standard = DuoTheme(id: "default", name: "Default", art: .shell,
                                   background: color(0x160A2B),
                                   button: color(0x1E0B45, 0.66),
                                   border: color(0xD9C6FF, 0.45),
                                   accent: color(0x7CF5E4),
                                   text: color(0xF6F1FF),
                                   pressed: color(0xC9A8FF, 0.55),
                                   card: color(0x2E1766))

    /// Moss, sand and soft pink
    static let zenGarden = DuoTheme(id: "zen-garden", name: "Zen Garden", art: .garden,
                                    background: color(0x3F5B46),
                                    button: color(0x1F3428, 0.72),
                                    border: color(0xE3D3AE, 0.6),
                                    accent: color(0xF4B9C7),
                                    text: color(0xF6EEDC),
                                    pressed: color(0xF4B9C7, 0.6),
                                    card: color(0x2C4635),
                                    roundness: 1)

    static let graphite = DuoTheme(id: "graphite", name: "Graphite",
                                   background: color(0x121417),
                                   button: color(0x2A2F36, 0.9),
                                   border: color(0x8A94A3, 0.5),
                                   accent: color(0x4FD1FF),
                                   text: color(0xF2F4F7),
                                   pressed: color(0x4FD1FF, 0.45),
                                   card: color(0x1D2126),
                                   roundness: 0.3)

    static let builtIn = [standard, zenGarden, graphite]

    /// Reads and checks a theme file. Anything wrong with it is an error, never a crash.
    static func parse(_ data: Data) throws -> DuoTheme {
        guard data.count <= maximumFileBytes else { throw DuoThemeError("The file is larger than 4 MB.") }

        let file: DuoThemeFile
        do {
            file = try JSONDecoder().decode(DuoThemeFile.self, from: data)
        } catch {
            throw DuoThemeError("This isn't a theme file, or its JSON is broken.")
        }

        guard file.version == 1 else { throw DuoThemeError("The theme's version must be 1.") }
        let name = file.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 40 else {
            throw DuoThemeError("The theme needs a name of 1 to 40 characters.")
        }

        func level(_ value: Double?, _ key: String) throws -> CGFloat? {
            guard let value else { return nil }
            guard value >= 0, value <= 1 else { throw DuoThemeError("\(key) must be from 0 to 1.") }
            return CGFloat(value)
        }
        func colour(_ value: String?, _ key: String, _ fallback: UIColor) throws -> UIColor {
            guard let value else { return fallback }
            let digits = value.dropFirst()
            guard value.hasPrefix("#"), digits.count == 6 || digits.count == 8,
                  digits.allSatisfy({ $0.isHexDigit }), let number = UInt32(digits, radix: 16) else {
                throw DuoThemeError("The \(key) colour must look like #RRGGBB or #RRGGBBAA.")
            }
            if digits.count == 6 {
                return color(Int(number))
            }
            return color(Int(number >> 8), CGFloat(number & 0xFF) / 255)
        }

        let base = standard
        let background = try colour(file.colors?.background, "background", base.background)
        let solidButton = try colour(file.colors?.button, "button", color(0x1E0B45))
        let text = try colour(file.colors?.text, "text", base.text)
        // Capped, so the buttons never vanish altogether
        let seeThrough = min(try level(file.seeThrough, "seeThrough") ?? 0.34, 0.9)

        var theme = DuoTheme(id: importedID, name: name,
                             background: background,
                             button: solidButton.withAlphaComponent(solidButton.cgColor.alpha * (1 - seeThrough)),
                             border: try colour(file.colors?.border, "border", base.border),
                             accent: try colour(file.colors?.accent, "accent", base.accent),
                             text: text,
                             pressed: try colour(file.colors?.pressed, "pressed", base.pressed),
                             card: mix(background, solidButton, 0.5).withAlphaComponent(1),
                             roundness: try level(file.cornerRoundness, "cornerRoundness"))
        if let encoded = file.backgroundImage {
            theme.image = try picture(encoded)
        }
        return theme
    }

    /// Checks the picture's size before decoding it, as a small file can hold a huge picture
    private static func picture(_ base64: String) throws -> UIImage {
        let broken = DuoThemeError("The background image must be a PNG or JPEG in base64.")
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              type == "public.png" || type == "public.jpeg",
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { throw broken }
        guard width <= maximumImagePixels / height else {
            throw DuoThemeError("The background image has too many pixels (4096 x 4096 is the most).")
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: drawnImageSide,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw broken
        }
        return UIImage(cgImage: image)
    }

    static func mix(_ first: UIColor, _ second: UIColor, _ amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        first.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        second.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                       blue: b1 + (b2 - b1) * amount, alpha: a1 + (a2 - a1) * amount)
    }

    /// Whether buttons look light over the background, so coloured labels need darkening
    var hasLightButtons: Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        let shown = DuoTheme.mix(background, button.withAlphaComponent(1), button.cgColor.alpha)
        shown.getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b > 0.55
    }
}

/// Keeps the chosen theme. The one imported file is stored as it came.
enum DuoThemeStore {
    private static let key = "DuoTheme"

    private static var importedURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("duo-theme.json")
    }

    /// Read once: decoding a picture each time the settings are drawn would be slow
    private static var cached: DuoTheme?

    static func imported() -> DuoTheme? {
        if cached == nil, let url = importedURL, let data = try? Data(contentsOf: url) {
            cached = try? DuoTheme.parse(data)
        }
        return cached
    }

    /// The saved theme, or the default if there is none or it can no longer be read
    static func current() -> DuoTheme {
        let id = UserDefaults.standard.string(forKey: key)
        if id == DuoTheme.importedID {
            return imported() ?? .standard
        }
        return DuoTheme.builtIn.first { $0.id == id } ?? .standard
    }

    /// `file` is the theme file of a newly imported theme. False if it couldn't be written.
    static func apply(_ theme: DuoTheme, file: Data?) -> Bool {
        if let file {
            guard let url = importedURL else { return false }
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try file.write(to: url, options: .atomic)
                cached = theme
            } catch {
                return false
            }
        }
        UserDefaults.standard.set(theme.id, forKey: key)
        return true
    }
}

/// The look everything in the panel is drawn with
enum DuoStyle {
    static var theme = DuoTheme.standard

    static var control: UIColor { theme.button }
    static var pressed: UIColor { theme.pressed }
    static var border: UIColor { theme.border }
    static var card: UIColor { theme.card }
    static var accent: UIColor { theme.accent }
    static var text: UIColor { theme.text }
    static var amber: UIColor { legible(DuoTheme.color(0xFFD36E)) }
    static var danger: UIColor { legible(DuoTheme.color(0xFFA3AE)) }
    static var green: UIColor { legible(DuoTheme.color(0x8BE8AE)) }
    static var blue: UIColor { legible(DuoTheme.color(0xA9CBFF)) }

    /// The colours that mean something stay the same in every theme, darker on light buttons
    private static func legible(_ color: UIColor) -> UIColor {
        theme.hasLightButtons ? DuoTheme.mix(color, .black, 0.6) : color
    }

    /// The theme's corner radius for something of this size, or its own shape's
    static func radius(_ size: CGSize, _ own: CGFloat, most: CGFloat = .greatestFiniteMagnitude) -> CGFloat {
        guard let roundness = theme.roundness else { return own }
        return min(roundness * min(size.width, size.height) / 2, most)
    }

    static func addDepth(to layer: CALayer) {
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.45
        layer.shadowOffset = CGSize(width: 0, height: 3)
        layer.shadowRadius = 3
    }

    static func button(symbol: String?, title: String?) -> UIButton {
        let button = UIButton(type: .system)
        if let symbol {
            button.setImage(UIImage(systemName: symbol), for: .normal)
        }
        if let title {
            button.setTitle(symbol == nil ? title : "  " + title, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        }
        button.layer.borderWidth = 1
        button.translatesAutoresizingMaskIntoConstraints = false
        paint(button)
        return button
    }

    /// Colours a button for the current theme. `tint` is the text colour unless given.
    static func paint(_ button: UIButton, tint: UIColor? = nil, border: UIColor? = nil) {
        button.tintColor = tint ?? text
        button.backgroundColor = control
        button.layer.cornerRadius = radius(CGSize(width: 44, height: 44), 10)
        button.layer.borderColor = (border ?? self.border).cgColor
    }
}
