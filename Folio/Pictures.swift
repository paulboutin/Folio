import SwiftUI
import ImageIO
#if os(macOS)
typealias NativeImage = NSImage
#else
typealias NativeImage = UIImage
#endif

extension NSAttributedString.Key {
    static let picture = Self("Folio.Picture")
    static let tags = Self("Folio.Tags")
    static let lineBreak = Self("Folio.LineBreak")
}

enum AlignmentChoice: String, CaseIterable, Codable {
    case left = "Left", center = "Center", right = "Right"
    var text: NSTextAlignment {
        switch self { case .left: .left; case .center: .center; case .right: .right }
    }
}

struct Picture: Codable, Identifiable {
    var src: String
    var alt: String
    var title: String?
    var html: String?
    var width = 100
    var alignment = AlignmentChoice.center
    var inline = false
    var id: String { src }
    var encoded: String { String(decoding: try! JSONEncoder().encode(self), as: UTF8.self) }
    static func read(_ value: Any?) -> Picture? {
        guard let json = value as? String else { return nil }
        return try? JSONDecoder().decode(Self.self, from: Data(json.utf8))
    }

    static func fromHTML(_ tag: String, inline: Bool) -> Picture {
        var p = Picture(src: HTML.attribute("src", tag) ?? "", alt: HTML.attribute("alt", tag) ?? "", html: tag)
        let width = HTML.attribute("width", tag) ?? ""
        if width.hasSuffix("%"), let n = Int(width.dropLast()) { p.width = min(100, max(1, n)) }
        let style = HTML.attribute("style", tag)?.lowercased().replacingOccurrences(of: " ", with: "") ?? ""
        if style.contains("margin-right:auto") && !style.contains("margin-left:auto") { p.alignment = .left }
        if style.contains("margin-left:auto") && !style.contains("margin-right:auto") { p.alignment = .right }
        p.inline = inline && !style.contains("display:block")
        return p
    }

    var markup: String {
        if let html { return html }
        let label = alt.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "]", with: "\\]")
            .replacingOccurrences(of: "[", with: "\\[")
        let path = src.replacingOccurrences(of: " ", with: "%20")
            .replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
        let hint = title.map { " \"" + $0.replacingOccurrences(of: "\"", with: "\\\"") + "\"" } ?? ""
        return "![\(label)](\(path)\(hint))"
    }

    mutating func format() {
        if html == nil && width == 100 && alignment == .center { return }
        var tag = html ?? "<img>"
        tag = HTML.setting("src", src, in: tag)
        tag = HTML.setting("alt", alt, in: tag)
        if !inline {
            tag = HTML.setting("width", "\(width)%", in: tag)
            let margins = ["margin-right:auto", "margin-left:auto"].enumerated().compactMap { i, margin in
                (i == 0 ? alignment != .right : alignment != .left) ? margin : nil
            }
            let other = (HTML.attribute("style", tag) ?? "").split(separator: ";").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.hasPrefix("display:") && !$0.hasPrefix("margin-left:") && !$0.hasPrefix("margin-right:") }
            tag = HTML.setting("style", (other + ["display:block"] + margins).joined(separator: ";"), in: tag)
        }
        html = tag
    }

    func attributed(_ attrs: Attributes) -> NSAttributedString {
        var a = attrs
        a[.picture] = encoded
        return NSAttributedString(string: "\u{fffc}", attributes: a)
    }

    func resolve(near file: URL?) -> URL? {
        guard let file, file.isFileURL, !src.isEmpty, !src.hasPrefix("//"),
              let parts = URLComponents(string: src), parts.scheme == nil, parts.host == nil else { return nil }
        let path = parts.path
        var folder = file.deletingLastPathComponent().resolvingSymlinksInPath()
        var bases = [URL]()
        if path.hasPrefix("/") {
            for _ in 0..<6 where folder.path != "/" {
                bases += ["public", "static"].map { folder.appendingPathComponent($0) }
                folder.deleteLastPathComponent()
            }
        } else { bases.append(folder) }
        for base in bases {
            let resolved = base.appendingPathComponent(path).standardizedFileURL.resolvingSymlinksInPath()
            guard resolved.path.hasPrefix(base.path + "/"), FileManager.default.fileExists(atPath: resolved.path) else { continue }
            return resolved
        }
        return nil
    }

    static func decode(_ data: Data, ext: String) -> NativeImage? {
        if ext.lowercased() == "svg" {
            guard data.count < 2_000_000, let xml = String(data: data, encoding: .utf8)?.lowercased(),
                  xml.contains("<svg"), !["<script", "<!entity", "<!doctype", "href", "url(", "<foreignobject", "@import"].contains(where: xml.contains)
            else { return nil }
            return NativeImage(data: data)
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?, !type.contains("svg"),
              let bitmap = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2400,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { return nil }
        #if os(macOS)
        return NSImage(cgImage: bitmap, size: NSSize(width: bitmap.width, height: bitmap.height))
        #else
        return UIImage(cgImage: bitmap)
        #endif
    }

    static func load(_ url: URL) -> NativeImage? {
        guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              info.isRegularFile == true, let size = info.fileSize, size <= 64_000_000,
              let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return decode(data, ext: url.pathExtension)
    }

    static func attach(in text: NSMutableAttributedString, file: URL?) {
        text.enumerateAttribute(.picture, in: text.full, options: .reverse) { value, range, _ in
            guard let picture = read(value) else { return }
            let image = picture.resolve(near: file).flatMap(load)
            let attachment = PictureAttachment(data: nil, ofType: nil)
            attachment.picture = picture
            #if os(macOS)
            attachment.image = image ?? NSImage(systemSymbolName: "photo", accessibilityDescription: picture.alt)
            attachment.image?.accessibilityDescription = picture.alt
            #else
            attachment.image = image ?? UIImage(systemName: "photo")
            #endif
            attachment.missing = image == nil
            text.addAttribute(.attachment, value: attachment, range: range)
        }
    }
}

/// Size against the active TextKit container, including print previews and split views.
final class PictureAttachment: NSTextAttachment {
    var picture = Picture(src: "", alt: "")
    var missing = false
    override func attachmentBounds(for textContainer: NSTextContainer?, proposedLineFragment lineFrag: CGRect,
                                   glyphPosition position: CGPoint, characterIndex charIndex: Int) -> CGRect {
        let size = image?.size ?? CGSize(width: 1, height: 1)
        let manager = textContainer?.layoutManager as? PageLayout
        let font = manager?.textStorage?.attrs(charIndex)[.font] as? Typeface
        let em = font?.pointSize ?? 18
        let ratio = size.width / max(1, size.height)
        let available = max(1, min(lineFrag.width, textContainer?.size.width ?? lineFrag.width))
        let height = picture.inline || missing ? em : min(manager?.pictureLimit ?? 1200,
            available * CGFloat(picture.width) / 100 / max(0.01, ratio))
        return CGRect(x: 0, y: picture.inline ? -em * 0.12 : 0,
                      width: min(available, max(1, height * ratio)), height: height)
    }
}
