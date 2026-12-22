import SwiftUI
import Markdown

typealias Attributes = [NSAttributedString.Key: Any]

extension NSAttributedString.Key {
    static let block = Self("Folio.Block")
    static let traits = Self("Folio.Traits")
    static let target = Self("Folio.Target")
    static let hint = Self("Folio.Hint")
    static let origin = Self("Folio.Origin")
    static let depth = Self("Folio.Depth")
    static let ordinal = Self("Folio.Ordinal")
    static let language = Self("Folio.Language")
}

enum Block: String, CaseIterable {
    case body = "Body", h1 = "Title", h2 = "Heading", h3 = "Subheading"
    case h4 = "Heading 4", h5 = "Heading 5", h6 = "Heading 6"
    case bullet = "Bullet List", ordered = "Numbered List", task = "Checklist", done = "Completed"
    case quote = "Quote", code = "Code Block", divider = "Divider"
    case header = "Table Header", row = "Table Row", html = "HTML"
    static let headings: [Block] = [.h1, .h2, .h3, .h4, .h5, .h6]
    var level: Int { Self.headings.firstIndex(of: self).map { $0 + 1 } ?? 0 }
    var list: Bool { [.bullet, .ordered, .task, .done].contains(self) }
    var table: Bool { self == .header || self == .row }
}

struct Traits: OptionSet, Equatable {
    let rawValue: Int
    static let bold = Self(rawValue: 1)
    static let italic = Self(rawValue: 2)
    static let strike = Self(rawValue: 4)
    static let code = Self(rawValue: 8)
    static let image = Self(rawValue: 16)
    static let html = Self(rawValue: 32)
}

extension Dictionary where Key == NSAttributedString.Key, Value == Any {
    var block: Block {
        get { Block(rawValue: self[.block] as? String ?? "") ?? .body }
        set { self[.block] = newValue.rawValue }
    }
    var traits: Traits {
        get { Traits(rawValue: self[.traits] as? Int ?? 0) }
        set { self[.traits] = newValue.rawValue }
    }
    var depth: Int { self[.depth] as? Int ?? 0 }
    var ordinal: Int { self[.ordinal] as? Int ?? 1 }
    var target: String? { self[.target] as? String }
}

extension NSAttributedString {
    var full: NSRange { NSRange(location: 0, length: length) }
    func attrs(_ index: Int) -> Attributes {
        guard index >= 0, index < length else { return [:] }
        return attributes(at: index, effectiveRange: nil)
    }
    func paragraphs(in selection: NSRange? = nil, _ visit: (NSRange, Attributes) -> Void) {
        let s = string as NSString
        let area = selection.map { s.paragraphRange(for: $0) } ?? full
        var position = area.location
        while position < NSMaxRange(area) {
            let range = s.paragraphRange(for: NSRange(location: position, length: 0))
            visit(range, attrs(position))
            position = NSMaxRange(range)
        }
    }
}

/// Keep the source of each top-level element. A styling change never writes to
/// the document. Text edits re-encode only the elements whose semantics changed.
struct Manuscript {
    private struct Original {
        var leading: String
        var raw: String
        var canonical: String
    }
    private var originals: [Int: Original] = [:]
    private var prefix = ""
    private var suffix = ""
    private var newline = "\n"
    private(set) var content = NSMutableAttributedString(string: "")

    init(_ source: String) {
        if source.contains("\r\n") { newline = "\r\n" }
        var input = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if input.hasPrefix("\u{feff}") { prefix = "\u{feff}"; input.removeFirst() }
        if input.hasPrefix("---\n"), let end = input.dropFirst(3).range(of: "\n---\n") {
            prefix += input[..<end.upperBound]
            input = String(input[end.upperBound...])
        }
        let lines = input.components(separatedBy: "\n")
        var cursor = 0
        let doc = Document(parsing: input, options: [.disableSmartOpts])
        for (id, element) in doc.children.enumerated() {
            guard let span = element.range else { continue }
            let start = max(cursor, min(lines.count, span.lowerBound.line - 1))
            var end = min(lines.count, span.upperBound.line)
            while end > start && lines[end-1].isEmpty { end -= 1 }
            guard end > start else { continue }
            let gap = lines[cursor..<start].joined(separator: "\n") + (start > cursor ? "\n" : "")
            if cursor == 0 { prefix += gap }
            let raw = lines[start..<end].joined(separator: "\n")
            let part = NSMutableAttributedString(string: "")
            Self.append(element, into: part, attrs: [.origin: id])
            if part.length == 0 { continue }
            originals[id] = Original(leading: cursor == 0 ? "" : "\n" + gap,
                                     raw: raw, canonical: Self.join(Self.rows(part)))
            Self.addParagraph(part, to: content)
            cursor = end
        }
        if cursor < lines.count {
            suffix = (cursor > 0 ? "\n" : "") + lines[cursor...].joined(separator: "\n")
        }
    }

    private static func addParagraph(_ part: NSAttributedString, to text: NSMutableAttributedString) {
        if text.length > 0 {
            var a = text.attrs(text.length - 1)
            a.traits = []
            for key in [NSAttributedString.Key.target, .attachment, .picture, .tags, .lineBreak] { a[key] = nil }
            text.append(NSAttributedString(string: "\n", attributes: a))
        }
        text.append(part)
    }

    private static func append(_ element: Markup, into output: NSMutableAttributedString, attrs: Attributes) {
        var a = attrs
        if element is UnorderedList || element is OrderedList {
            let start = (element as? OrderedList).map { Int($0.startIndex) }
            for (n, item) in element.children.enumerated() {
                var child = a
                child[.depth] = a.block.list ? a.depth + 1 : a.depth
                child.block = start == nil ? .bullet : .ordered
                child[.ordinal] = (start ?? 1) + n
                if let box = (item as? ListItem)?.checkbox { child.block = box == .checked ? .done : .task }
                for block in item.children { append(block, into: output, attrs: child) }
            }
            return
        }
        if element is BlockQuote {
            a.block = .quote
            for block in element.children { append(block, into: output, attrs: a) }
            return
        }
        if let table = element as? Markdown.Table {
            for row in [table.head as Markup] + Array(table.body.children) {
                a.block = row is Markdown.Table.Head ? .header : .row
                let part = NSMutableAttributedString(string: "")
                for (i, cell) in row.children.enumerated() {
                    if i > 0 { part.append(NSAttributedString(string: "\t", attributes: a)) }
                    inline(cell, into: part, attrs: a)
                }
                addParagraph(part, to: output)
            }
            return
        }
        let part = NSMutableAttributedString(string: "")
        if let heading = element as? Heading { a.block = Block.headings[heading.level - 1] }
        if let code = element as? CodeBlock {
            a.block = .code
            a[.language] = code.language
            let value = code.code.hasSuffix("\n") ? String(code.code.dropLast()) : code.code
            part.append(NSAttributedString(string: value.replacingOccurrences(of: "\n", with: "\u{2028}"), attributes: a))
        } else if element is ThematicBreak {
            a.block = .divider
        } else if let html = element as? HTMLBlock {
            a.block = .html
            part.append(NSAttributedString(string: html.rawHTML.trimmingCharacters(in: .newlines)
                .replacingOccurrences(of: "\n", with: "\u{2028}"), attributes: a))
        } else {
            inline(element, into: part, attrs: a)
        }
        if part.length == 0 { part.append(NSAttributedString(string: "\u{200b}", attributes: a)) }
        addParagraph(HTML.rendered(part), to: output)
    }

    private static func inline(_ element: Markup, into output: NSMutableAttributedString, attrs: Attributes) {
        var a = attrs
        var value: String?
        switch element {
        case let text as Markdown.Text: value = text.string
        case is Strong: a.traits.insert(.bold)
        case is Emphasis: a.traits.insert(.italic)
        case is Strikethrough: a.traits.insert(.strike)
        case let code as InlineCode: a.traits.insert(.code); value = code.code
        case let html as InlineHTML: a.traits.insert(.html); value = html.rawHTML
        case is SoftBreak: value = " "
        case is LineBreak: value = "\u{2028}"
        case let link as Markdown.Link: a[.target] = link.destination; a[.hint] = link.title
        case let image as Markdown.Image:
            let standalone = image.parent?.childCount == 1
            let picture = Picture(src: image.source ?? "", alt: image.plainText, title: image.title, inline: !standalone)
            output.append(picture.attributed(a))
            return
        default: break
        }
        if let value {
            output.append(NSAttributedString(string: value, attributes: a))
        } else {
            for child in element.children { inline(child, into: output, attrs: a) }
        }
    }

    private struct Row {
        var id: Int?
        var block: Block
        var md: String
    }

    private static func rows(_ text: NSAttributedString) -> [Row] {
        var result: [Row] = []
        let s = text.string as NSString
        text.paragraphs { range, a in
            var r = range
            if s.character(at: NSMaxRange(r) - 1) == 10 { r.length -= 1 }
            let block = a.block
            var value: String
            if block == .code || block == .html {
                value = s.substring(with: r).replacingOccurrences(of: "\u{2028}", with: "\n")
                if value == "\u{200b}" { value = "" }
                if block == .code {
                    let fence = ticks(value, minCount: 3)
                    value = fence + (a[.language] as? String ?? "") + "\n" + value + "\n" + fence
                }
            } else {
                value = encodeInline(text, range: r, table: block.table)
                if block.level > 0 { value = String(repeating: "#", count: block.level) + " " + value }
                switch block {
                case .quote: value = "> " + value.replacingOccurrences(of: "\n", with: "\n> ")
                case .bullet: value = "- " + value
                case .ordered: value = "\(a.ordinal). " + value
                case .task: value = "- [ ] " + value
                case .done: value = "- [x] " + value
                case .divider: value = value == "\u{200b}" ? "---" : value.replacingOccurrences(of: "\u{200b}", with: "")
                case .header, .row:
                    let cells = value.components(separatedBy: "\t")
                    value = "| " + cells.joined(separator: " | ") + " |"
                    if block == .header { value += "\n|" + String(repeating: " --- |", count: cells.count) }
                default: break
                }
                if block.list { value = String(repeating: "    ", count: a.depth) + value }
            }
            result.append(Row(id: a[.origin] as? Int, block: block, md: value))
        }
        if text.string.hasSuffix("\n") { result.append(Row(id: nil, block: .body, md: "")) }
        return result
    }

    private static func ticks(_ string: String, minCount: Int) -> String {
        var count = 0, maxCount = minCount
        for char in string { count = char == "`" ? count + 1 : 0; maxCount = max(maxCount, count + 1) }
        return String(repeating: "`", count: maxCount)
    }

    private static func encodeInline(_ text: NSAttributedString, range: NSRange, table: Bool) -> String {
        struct Mark: Equatable { var open: String; var close: String }
        var stack = [Mark]()
        var output = ""
        func transition(to marks: [Mark]) {
            let common = zip(stack, marks).prefix { $0 == $1 }.count
            for mark in stack.dropFirst(common).reversed() { output += mark.close }
            for mark in marks.dropFirst(common) { output += mark.open }
            stack = marks
        }
        let s = text.string as NSString
        text.enumerateAttributes(in: range) { a, r, _ in
            var value = s.substring(with: r)
            var t = a.traits
            var marks = [Mark]()
            var wrappedLink = false
            for open in a[.tags] as? [String] ?? [] {
                let tag = HTML.name(open)
                let trait = HTML.trait(tag)
                if !trait.isEmpty && !a.traits.contains(trait) { continue }
                t.subtract(trait)
                var opening = open
                if tag == "a" {
                    guard let target = a.target else { continue }
                    wrappedLink = true
                    if HTML.attribute("href", open) != target { opening = HTML.setting("href", target, in: open) }
                }
                marks.append(Mark(open: opening, close: "</\(tag)>"))
            }
            if let picture = Picture.read(a[.picture]), value.contains("\u{fffc}") {
                transition(to: marks)
                output += value.replacingOccurrences(of: "\u{fffc}", with: picture.markup)
                return
            }
            if let br = a[.lineBreak] as? String, value == "\u{2028}" {
                transition(to: marks)
                output += br
                return
            }
            if let target = a.target, !wrappedLink {
                let url = target.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "(", with: "\\(").replacingOccurrences(of: ")", with: "\\)")
                    .replacingOccurrences(of: " ", with: "%20")
                let title = (a[.hint] as? String).map { " \"" + $0.replacingOccurrences(of: "\"", with: "\\\"") + "\"" } ?? ""
                marks.append(Mark(open: t.contains(.image) ? "![" : "[", close: "](\(url)\(title))"))
                if t.contains(.image) && value == "▧" { value = "" }
            }
            for (trait, token) in [(Traits.bold, "**"), (.italic, "*"), (.strike, "~~")] where t.contains(trait) {
                marks.append(Mark(open: token, close: token))
            }
            if a[.tags] != nil && !marks.isEmpty {
                transition(to: marks)
                output += HTML.escape(value)
                return
            }
            if t.contains(.code) {
                let fence = ticks(value, minCount: 1)
                let pad = value.hasPrefix("`") || value.hasSuffix("`") ? " " : ""
                value = fence + pad + value + pad + fence
            } else if !t.contains(.html) {
                value = value.replacingOccurrences(of: #"[\\`*_\[\]~<>]"#, with: #"\\$0"#, options: .regularExpression)
                    .replacingOccurrences(of: "\u{2028}", with: "  \n")
            }
            if table { value = value.replacingOccurrences(of: "|", with: "\\|") }
            // Spaces separate emphasis runs but still belong to the enclosing link.
            let outer = a.target == nil ? [] : Array(marks.prefix(1))
            let left = value.prefix { $0 == " " }
            if !left.isEmpty && stack != marks { transition(to: outer); output += left; value.removeFirst(left.count) }
            let right = value.reversed().prefix { $0 == " " }.count
            if right > 0 { value.removeLast(right) }
            if !value.isEmpty || t.contains(.image) { transition(to: marks); output += value }
            if right > 0 { transition(to: outer); output += String(repeating: " ", count: right) }
        }
        transition(to: [])
        return output.replacingOccurrences(of: #"^(?:#{1,6}|[-+]|=+)(?= |$)"#, with: #"\\$0"#, options: .regularExpression)
            .replacingOccurrences(of: #"^(\d+)([.)])(?= )"#, with: #"$1\\$2"#, options: .regularExpression)
    }

    private static func gap(_ before: Block, _ after: Block) -> String {
        if (before.list && after.list) || (before.table && after.table) { return "\n" }
        return "\n\n"
    }

    private static func join(_ rows: [Row]) -> String {
        var result = ""
        for (i, row) in rows.enumerated() {
            if i > 0 { result += gap(rows[i-1].block, row.block) }
            result += row.md
        }
        return result
    }

    func markdown(_ text: NSAttributedString) -> String {
        let lines = Self.rows(text)
        var result = prefix
        var i = 0
        var used = Set<Int>()
        while i < lines.count {
            let first = lines[i]
            var end = i + 1
            if first.id != nil {
                while end < lines.count && lines[end].id == first.id { end += 1 }
            }
            let canonical = Self.join(Array(lines[i..<end]))
            let original = first.id.flatMap { used.insert($0).inserted ? originals[$0] : nil }
            if i > 0 {
                let spacing = original?.leading ?? ""
                result += spacing.isEmpty ? Self.gap(lines[i-1].block, first.block) : spacing
            }
            result += original?.canonical == canonical ? (original?.raw ?? canonical) : canonical
            i = end
        }
        result += suffix
        return newline == "\n" ? result : result.replacingOccurrences(of: "\n", with: newline)
    }
}
