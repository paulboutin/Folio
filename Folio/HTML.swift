import Foundation

/// A limited, non-executing subset of HTML. Keep original opening tags to preserve
/// classes, accessibility attributes and link metadata when a paragraph changes.
enum HTML {
    static let tags = try! NSRegularExpression(pattern: #"<(/?)([A-Za-z][\w:-]*)\b(?:[^<>"']|"[^"]*"|'[^']*')*>"#)
    static let attributes = try! NSRegularExpression(pattern: #"\s+([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#)
    static func name(_ tag: String) -> String {
        tag.dropFirst().prefix { $0.isLetter || $0.isNumber || $0 == "-" }.lowercased()
    }
    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: "\u{a0}").replacingOccurrences(of: "&amp;", with: "&")
    }
    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    static func attributeMatch(_ name: String, _ tag: String) -> NSTextCheckingResult? {
        let s = tag as NSString
        return attributes.matches(in: tag, range: NSRange(location: 0, length: s.length))
            .first { s.substring(with: $0.range(at: 1)).lowercased() == name }
    }
    static func attribute(_ name: String, _ tag: String) -> String? {
        guard let match = attributeMatch(name, tag) else { return nil }
        for i in 2...4 where match.range(at: i).location != NSNotFound {
            return decode((tag as NSString).substring(with: match.range(at: i)))
        }
        return nil
    }
    static func setting(_ name: String, _ value: String, in tag: String) -> String {
        let pair = " \(name)=\"\(escape(value))\""
        let range = attributeMatch(name, tag)?.range ?? NSRange(location: (tag as NSString).length - (tag.hasSuffix("/>") ? 2 : 1), length: 0)
        return (tag as NSString).replacingCharacters(in: range, with: pair)
    }

    static func trait(_ name: String) -> Traits {
        switch name {
        case "strong", "b": .bold
        case "em", "i": .italic
        case "s", "del", "strike": .strike
        case "code", "kbd": .code
        default: []
        }
    }

    static func rendered(_ input: NSAttributedString) -> NSAttributedString {
        guard input.string.contains("<") else { return input }
        let output = NSMutableAttributedString(string: "")
        let source = input.string as NSString
        let block = input.attrs(0).block == .html
        var path = [String]()
        var valid = true
        func current(_ original: Attributes) -> Attributes {
            var a = original
            if block { a.block = .body }
            a.traits.remove(.html)
            if !path.isEmpty { a[.tags] = path }
            for open in path {
                let tag = name(open)
                a.traits.formUnion(trait(tag))
                if tag == "a" { a[.target] = attribute("href", open) }
            }
            return a
        }
        input.enumerateAttributes(in: input.full) { attrs, range, _ in
            guard attrs.traits.contains(.html) || block else {
                output.append(NSAttributedString(string: source.substring(with: range), attributes: current(attrs)))
                return
            }
            func appendText(_ start: Int, _ end: Int) {
                guard start < end else { return }
                let value = source.substring(with: NSRange(location: start, length: end-start))
                if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.contains("\u{2028}") { return }
                if value.contains("<") { valid = false; return }
                output.append(NSAttributedString(string: decode(value), attributes: current(attrs)))
            }
            var pos = range.location
            for match in tags.matches(in: input.string, range: range) {
                appendText(pos, match.range.location)
                let raw = source.substring(with: match.range)
                let tag = source.substring(with: match.range(at: 2)).lowercased()
                pos = NSMaxRange(match.range)
                if raw.hasPrefix("</") {
                    guard let last = path.popLast(), name(last) == tag else { valid = false; return }
                } else if tag == "img" {
                    let inline = !block && match.range.length != input.length
                    output.append(Picture.fromHTML(raw, inline: inline).attributed(current(attrs)))
                } else if tag == "br" {
                    var a = current(attrs)
                    a[.lineBreak] = raw
                    output.append(NSAttributedString(string: "\u{2028}", attributes: a))
                } else if ["figure","figcaption","p","div","span","a","u","small","mark","sub","sup"].contains(tag) || !trait(tag).isEmpty {
                    if ["figcaption", "p", "div"].contains(tag), output.length > 0 {
                        var a = current(attrs)
                        a[.lineBreak] = "\n"
                        output.append(NSAttributedString(string: "\u{2028}", attributes: a))
                    }
                    path.append(raw)
                } else { valid = false; return }
            }
            appendText(pos, NSMaxRange(range))
        }
        return valid && path.isEmpty && output.length > 0 ? output : input
    }
}
