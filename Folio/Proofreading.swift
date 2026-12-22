import SwiftUI
import FolioProof

struct Finding: Equatable, Sendable {
    var range: NSRange
    let original: String
    let spelling: Bool
    let message: String
    let suggestions: [String]
    var category: String { spelling ? "Spelling" : "Grammar" }
    var ignoreTitle: String { spelling ? "Ignore Word in Document" : "Ignore Suggestion" }
    var key: String { spelling ? original.lowercased() : message + "\n" + original }
}

struct ProofInput: Sendable {
    let text: String
    let skipped: [NSRange]

    init(_ content: NSAttributedString) {
        text = content.string
        var skip = [NSRange]()
        content.enumerateAttributes(in: content.full) { a, range, _ in
            let caption = (a[.tags] as? [String])?.contains { HTML.name($0) == "figcaption" } ?? false
            if caption || a[.picture] != nil || a.block == .code || a.block == .html || a.block == .divider ||
                !a.traits.isDisjoint(with: [.code, .html, .image]) {
                skip.append(range)
            }
        }
        // Also exclude tags typed or pasted as plain text before the next parse.
        if text.contains("<") { skip += HTML.tags.matches(in: text, range: content.full).map(\.range) }
        skipped = skip.sorted { $0.location < $1.location }
    }
}

/// Cache only the open document's unchanged paragraphs. No files or network calls.
actor Proofreader {
    private struct Report: Decodable {
        let start: Int
        let length: Int
        let spelling: Bool
        let message: String
        let suggestions: [String]
    }
    private static let addresses = try! NSRegularExpression(
        pattern: #"(?i)(?:(?:[a-z]+://|www\.)\S+|[\w.+-]+@[\w.-]+\.\w+)"#)
    private var cache: [Data: [Finding]] = [:]

    private static func check(_ string: String) -> [Finding] {
        let bytes = Array(string.utf8)
        guard let ptr = bytes.withUnsafeBufferPointer({ folio_check($0.baseAddress, $0.count) }) else { return [] }
        defer { folio_free(ptr) }
        let data = Data(bytes: ptr, count: strlen(ptr))
        guard let reports = try? JSONDecoder().decode([Report].self, from: data), !reports.isEmpty else { return [] }
        let s = string as NSString
        let addresses = addresses.matches(in: string, range: NSRange(location: 0, length: s.length))
        return reports.compactMap { report in
            let range = NSRange(location: report.start, length: report.length)
            guard NSMaxRange(range) <= s.length, s.rangeOfComposedCharacterSequences(for: range) == range,
                  !addresses.contains(where: { NSIntersectionRange($0.range, range).length > 0 }) else { return nil }
            let original = s.substring(with: range)
            return Finding(range: range, original: original, spelling: report.spelling,
                           message: report.message.replacingOccurrences(of: "`", with: ""),
                           suggestions: report.suggestions.filter { $0 != original })
        }
    }

    func findings(_ input: ProofInput) -> [Finding] {
        var next = [Data: [Finding]]()
        var result = [Finding]()
        let s = input.text as NSString
        var skipped = input.skipped[...]
        var cursor = 0
        while cursor < s.length {
            if Task.isCancelled { return [] }
            var end = 0, contents = 0
            s.getParagraphStart(nil, end: &end, contentsEnd: &contents, for: NSRange(location: cursor, length: 0))
            let range = NSRange(location: cursor, length: contents - cursor)
            cursor = end
            while let first = skipped.first, NSMaxRange(first) <= range.location { skipped.removeFirst() }
            guard range.length > 0, skipped.first.map({ NSIntersectionRange(range, $0) != range }) ?? true else { continue }
            let paragraph = s.substring(with: range)
            // Canonically equivalent strings can have different UTF-16 offsets.
            let key = Data(paragraph.utf8)
            let findings = cache[key] ?? next[key] ?? Self.check(paragraph)
            next[key] = findings
            for var finding in findings {
                finding.range.location += range.location
                guard !skipped.prefix(while: { $0.location < NSMaxRange(finding.range) })
                    .contains(where: { NSIntersectionRange(finding.range, $0).length > 0 }) else { continue }
                result.append(finding)
            }
        }
        cache = next
        return result
    }
}

extension Editor {
    func updateProofreading() {
        proofTask?.cancel()
        guard let view, let layout = view.store.layoutManagers.first as? PageLayout else { return }
        if !checkSpelling && !checkGrammar {
            layout.findings = []
            view.refresh()
            return
        }
        proofTask = Task { [weak self, weak view, weak layout, proofreader] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled, let input = view.map({ ProofInput($0.store) }) else { return }
            let results = await proofreader.findings(input)
            guard !Task.isCancelled, let self, let view, let layout else { return }
            layout.findings = results.filter {
                ($0.spelling ? self.checkSpelling : self.checkGrammar) && !self.ignored.contains($0.key)
            }
            view.refresh()
        }
    }

    func ignore(_ finding: Finding) {
        ignored.insert(finding.key)
        (view?.store.layoutManagers.first as? PageLayout)?.findings.removeAll { $0.key == finding.key }
        view?.refresh()
    }
}

extension PageLayout {
    func drawFindings(in glyphs: NSRange, at origin: CGPoint) {
        guard !findings.isEmpty, glyphs.length > 0, let container = textContainers.first else { return }
        let chars = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let diameter = max(1.6, 2.1 * zoom)
        for finding in findings {
            if finding.range.location >= NSMaxRange(chars) { break }
            let part = NSIntersectionRange(chars, finding.range)
            guard part.length > 0 else { continue }
            let marked = glyphRange(forCharacterRange: part, actualCharacterRange: nil)
            (finding.spelling ? Ink.systemRed : Ink.systemBlue).setFill()
            enumerateLineFragments(forGlyphRange: marked) { [self] line, _, _, lineGlyphs, _ in
                let run = NSIntersectionRange(lineGlyphs, marked)
                guard run.length > 0 else { return }
                let baseline = origin.y + line.minY + location(forGlyphAt: run.location).y
                let y = baseline + max(2, 3 * zoom)
                enumerateEnclosingRects(forGlyphRange: run, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                        in: container) { rect, _ in
                    let dots = PathShape()
                    var x = origin.x + rect.minX
                    while x < origin.x + rect.maxX - diameter / 2 {
                        dots.append(PathShape(ovalIn: CGRect(x: x, y: y, width: diameter, height: diameter)))
                        x += diameter * 1.85
                    }
                    dots.fill()
                }
            }
        }
    }
}
