import SwiftUI
#if os(macOS)
typealias Ink = NSColor
typealias Typeface = NSFont
typealias PathShape = NSBezierPath
#else
typealias Ink = UIColor
typealias Typeface = UIFont
typealias PathShape = UIBezierPath
#endif

enum Face: String, CaseIterable, Codable {
    case sans = "San Francisco", serif = "New York", rounded = "SF Rounded"
    case georgia = "Georgia", baskerville = "Baskerville", mono = "SF Mono"

    func font(size: CGFloat, bold: Bool = false, italic: Bool = false) -> Typeface {
        let base = Typeface.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        let design: TypefaceDescriptor.SystemDesign
        switch self {
        case .sans: design = .default
        case .serif: design = .serif
        case .rounded: design = .rounded
        case .mono: design = .monospaced
        case .georgia, .baskerville:
            let suffix = (bold ? "Bold" : "") + (italic ? "Italic" : "")
            let name = rawValue + (suffix.isEmpty ? "" : "-" + suffix)
            return Typeface(name: name, size: size) ?? base
        }
        var desc = base.fontDescriptor.withDesign(design) ?? base.fontDescriptor
        #if os(macOS)
        if italic { desc = desc.withSymbolicTraits(desc.symbolicTraits.union(.italic)) }
        return Typeface(descriptor: desc, size: size) ?? base
        #else
        if italic { desc = desc.withSymbolicTraits(desc.symbolicTraits.union(.traitItalic)) ?? desc }
        return Typeface(descriptor: desc, size: size)
        #endif
    }
}
#if os(macOS)
typealias TypefaceDescriptor = NSFontDescriptor
#else
typealias TypefaceDescriptor = UIFontDescriptor
#endif

enum Theme: String, Codable, CaseIterable {
    case automatic = "Auto", paper = "Paper", linen = "Linen", mist = "Mist", night = "Night"
    var colors: (paper: Int, text: Int, accent: Int) {
        switch self {
        case .paper, .automatic: (0xffffff, 0x22292c, 0x007971)
        case .linen: (0xfaf3e5, 0x3e332a, 0x99552a)
        case .mist: (0xeef4f6, 0x233642, 0x20658b)
        case .night: (0x191d21, 0xe3e7eb, 0x6fdad0)
        }
    }
}

extension Ink {
    convenience init(hex: Int) {
        self.init(red: CGFloat(hex >> 16)/255, green: CGFloat((hex >> 8) & 255)/255,
                  blue: CGFloat(hex & 255)/255, alpha: 1)
    }
}

struct Preferences: Codable, Equatable {
    var theme = Theme.automatic
    var display = Face.serif
    var body = Face.sans
    var size: Double = 18
    var spacing: Double = 1.2
    var width: Double = 700
    var counts = true
    init() {}
    init?(rawValue: String) {
        guard let data = rawValue.data(using: .utf8),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = value
    }
    var rawValue: String {
        (try? String(decoding: JSONEncoder().encode(self), as: UTF8.self)) ?? ""
    }
}

struct Typography: Equatable {
    var prefs: Preferences
    var dark: Bool
    var scale: Double = 1
    var zoom: DocumentZoom = .actual
    var pageWidth: CGFloat { (prefs.width + 56) * zoom.factor }
    var palette: Theme { prefs.theme == .automatic ? (dark ? .night : .paper) : prefs.theme }
    var paper: Ink { Ink(hex: palette.colors.paper) }
    var ink: Ink { Ink(hex: palette.colors.text) }
    var accent: Ink { Ink(hex: palette.colors.accent) }
    var size: CGFloat { prefs.size * scale * zoom.factor }

    func styled(_ attrs: Attributes) -> Attributes {
        var a = attrs
        let kind = attrs.block, traits = attrs.traits
        let code = kind == .code || kind == .html || traits.contains(.code)
        let heading = kind.level > 0
        let face = code ? Face.mono : (heading ? prefs.display : prefs.body)
        let multiplier: CGFloat = [1, 2.12, 1.55, 1.26, 1.14, 1.05, 1][kind.level]
        let tags = (attrs[.tags] as? [String] ?? []).map(HTML.name)
        let caption = tags.contains("figcaption")
        let points = caption ? size * 0.76 : code ? size * 0.88 : (kind.table ? size * 0.92 : size * multiplier)
        a[.font] = face.font(size: points, bold: heading || traits.contains(.bold) || kind == .header,
                            italic: traits.contains(.italic))
        let muted = caption || kind == .quote || kind == .done
        a[.foregroundColor] = a.target != nil ? accent : ink.withAlphaComponent(muted ? 0.70 : 1)
        a[.strikethroughStyle] = traits.contains(.strike) || kind == .done ? NSUnderlineStyle.single.rawValue : nil
        a[.underlineStyle] = a.target == nil && !tags.contains("u") ? nil : NSUnderlineStyle.single.rawValue
        a[.backgroundColor] = traits.contains(.code) || traits.contains(.image) ? accent.withAlphaComponent(0.10) : nil
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = heading ? 1.06 : prefs.spacing
        p.paragraphSpacingBefore = heading && kind != .h1 ? size * 0.82 : (kind == .code ? 9 * zoom.factor : 0)
        p.paragraphSpacing = size * (kind.list || kind.table ? 0.36 : (kind == .code ? 1.15 : 0.74))
        if kind.list {
            p.headIndent = size * (CGFloat(min(a.depth, 8)) * 1.25 + (kind == .ordered ? 2.05 : 1.5))
        } else if kind == .quote || kind == .code {
            p.headIndent = size
            p.tailIndent = -size
        }
        p.firstLineHeadIndent = p.headIndent
        if kind.table { p.tabStops = []; p.defaultTabInterval = 130 * zoom.factor }
        if tags.contains("figure") || caption { p.alignment = .center; p.lineHeightMultiple = 1 }
        if let pic = Picture.read(attrs[.picture]), !pic.inline {
            p.alignment = pic.alignment.text
            p.lineHeightMultiple = 1
        }
        if tags.contains("mark") { a[.backgroundColor] = Ink.systemYellow.withAlphaComponent(0.35) }
        if tags.contains("sup") || tags.contains("sub") { a[.baselineOffset] = points * (tags.contains("sup") ? 0.3 : -0.2) }
        a[.paragraphStyle] = p
        return a
    }

    func apply(_ text: NSMutableAttributedString, range: NSRange? = nil) {
        text.beginEditing()
        text.enumerateAttributes(in: range ?? text.full, options: [.reverse]) { attrs, r, _ in
            text.setAttributes(styled(attrs), range: r)
        }
        text.endEditing()
    }
}
