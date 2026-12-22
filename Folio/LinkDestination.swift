import SwiftUI

/// Only offer actions appropriate to the destination. In particular a file link
/// in an untrusted document must not be treated as an application to launch.
enum LinkDestination: Equatable {
    case web(URL)
    case markdown(URL, fragment: String?)
    case document(URL)
    case mail(URL)
    case unsupported

    init(_ text: String, relativeTo file: URL?) {
        self = .unsupported
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = trimmed.lowercased().hasPrefix("www.") ? "https://" + trimmed : trimmed
        guard !raw.isEmpty, !raw.hasPrefix("//"), !raw.contains("\\"),
              var parts = URLComponents(string: raw), parts.user == nil, parts.password == nil else { return }
        switch parts.scheme?.lowercased() {
        case "https", "http":
            guard let url = parts.url, url.host?.isEmpty == false else { return }
            self = .web(url)
        case "mailto":
            if let url = parts.url { self = .mail(url) }
        case nil, "file":
            guard parts.host?.isEmpty != false || parts.host == "localhost",
                  !parts.path.hasPrefix("//"), !parts.path.contains("\0") else { return }
            let fragment = parts.fragment
            parts.fragment = nil
            parts.query = nil
            let location: URL
            if parts.path.isEmpty, let file, raw.hasPrefix("#") {
                location = file
            } else if parts.path.hasPrefix("/") {
                location = URL(fileURLWithPath: parts.path)
            } else if let file, file.isFileURL, parts.scheme == nil, !parts.path.isEmpty {
                location = file.deletingLastPathComponent().appendingPathComponent(parts.path)
            } else { return }
            let url = location.standardizedFileURL
            switch url.pathExtension.lowercased() {
            case "md", "markdown": self = .markdown(url, fragment: fragment)
            case "pdf", "rtf", "txt", "docx", "pages", "jpg", "jpeg", "png", "webp", "heic", "gif":
                self = .document(url)
            default: return
            }
        default: return
        }
    }

    var openTitle: String {
        switch self {
        case .web: "Open in Browser"
        case .markdown: "Open in Folio"
        case .document: "Open Document"
        case .mail: "Compose Email"
        case .unsupported: "Cannot Open Link"
        }
    }
}

extension NSAttributedString {
    func link(at index: Int) -> (url: String, range: NSRange)? {
        guard index >= 0, index < length else { return nil }
        var range = NSRange()
        guard let target = attribute(.target, at: index, longestEffectiveRange: &range, in: full) as? String else { return nil }
        return (target, range)
    }

    func headingLocation(_ fragment: String?) -> Int? {
        guard let fragment, !fragment.isEmpty else { return nil }
        func slug(_ text: String) -> String {
            text.lowercased().filter { $0.isLetter || $0.isNumber || "-_ ".contains($0) }
                .split(separator: " ").joined(separator: "-")
        }
        let wanted = slug(fragment)
        var location: Int?
        paragraphs { range, a in
            if location == nil && a.block.level > 0 && slug((string as NSString).substring(with: range)) == wanted {
                location = range.location
            }
        }
        return location
    }
}

#if os(macOS)
import AppKit

extension WritingView {
    /// Anchor to just the hovered line of a wrapped link. Nearest insertion
    /// indices alone would also trigger in the margin beyond the link.
    func linkHit(at point: NSPoint) -> LinkHit? {
        guard let layout = layoutManager, let container = textContainer, visibleRect.contains(point),
              store.length > 0 else { return nil }
        let local = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layout.glyphIndex(for: local, in: container)
        guard glyph < layout.numberOfGlyphs,
              let link = store.link(at: layout.characterIndexForGlyph(at: glyph)) else { return nil }
        var line = NSRange()
        let fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &line)
        let span = NSIntersectionRange(line, layout.glyphRange(forCharacterRange: link.range, actualCharacterRange: nil))
        guard span.length > 0 else { return nil }
        let bounds = layout.boundingRect(forGlyphRange: span, in: container)
        let baseline = layout.location(forGlyphAt: glyph).y + fragment.minY
        let font = store.attrs(layout.characterIndexForGlyph(at: glyph))[.font] as? NSFont ?? .systemFont(ofSize: 18)
        let rect = CGRect(x: bounds.minX, y: baseline - font.ascender - 1, width: bounds.width,
                          height: font.ascender - font.descender + 3)
        guard rect.contains(local) else { return nil }
        return LinkHit(url: link.url, range: link.range,
                       anchor: rect.offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y).intersection(visibleRect))
    }

    func openDestination(_ destination: LinkDestination) {
        guard let origin = window else { return }
        switch destination {
        case .markdown(let url, let fragment):
            if owner?.fileURL?.standardizedFileURL == url {
                if let location = store.headingLocation(fragment) { owner?.jump(location) }
                else if fragment == nil { owner?.jump(0) }
                return
            }
            DocumentTabs.shared.open(url, in: origin, parent: owner?.tabID, fragment: fragment)
        case .web(let url), .mail(let url), .document(let url):
            if !NSWorkspace.shared.open(url) { NSApp.presentError(CocoaError(.fileReadUnknown)) }
        case .unsupported: return
        }
    }
}

struct LinkHit: Equatable {
    let url: String
    let range: NSRange
    let anchor: CGRect
}
#endif
