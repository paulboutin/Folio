import Foundation
import Testing
@testable import FolioCore

@Test func roundTrip() {
    let input = "# Coast\r\n\r\n**Sand** and *sky*.\r\n\r\n- [ ] Read\r\n- [x] Rest\r\n\r\n> Hello\r\n\r\n```swift\r\nprint(2)\r\n```\r\n"
    let m = Manuscript(input)
    #expect(m.content.string == "Coast\nSand and sky.\nRead\nRest\nHello\nprint(2)")
    #expect(m.markdown(m.content) == input)
}

@Test func editOneSection() {
    let md = "---\ntitle: draft\n---\n# Café ☕\n\nAn _old_ **book**.\n\n+ Goals\n  + Research\n\n[ref]: https://example.org\n"
    let book = Manuscript(md)
    let range = (book.content.string as NSString).range(of: "old")
    #expect(range.location != NSNotFound)
    book.content.replaceCharacters(in: range, with: "interesting")
    #expect(book.markdown(book.content) == md.replacingOccurrences(of: "_old_", with: "*interesting*"))
}

@Test func formatting() {
    let m = Manuscript("First\n\nSecond\n\nThird")
    m.content.addAttribute(.block, value: Block.h2.rawValue, range: NSRange(location: 0, length: 5))
    m.content.addAttribute(.traits, value: Traits.bold.rawValue, range: NSRange(location: 6, length: 6))
    m.content.addAttribute(.target, value: "https://example.com", range: NSRange(location: 13, length: 5))
    #expect(m.markdown(m.content) == "## First\n\n**Second**\n\n[Third](https://example.com)")
}

@Test func tasksAndTables() {
    let source = "- [ ] Buy bread\n- [x] Bake\n\n|Food|Cost|\n|---|---:|\n|Eggs|3|\n"
    let m = Manuscript(source)
    #expect(m.content.string == "Buy bread\nBake\nFood\tCost\nEggs\t3")
    m.content.addAttribute(.block, value: Block.done.rawValue, range: NSRange(location: 0, length: 9))
    #expect(m.markdown(m.content) == source.replacingOccurrences(of: "[ ]", with: "[x]"))
}

@Test func literalMarkup() {
    let m = Manuscript("")
    let plain = NSAttributedString(string: "# Title\nTwo *stars* and [brackets] 🏝")
    #expect(Manuscript(m.markdown(plain)).content.string == plain.string)
}

@Test func preserve() {
    for md in ["", "  ", "\n\n", "a  \nb\n", "# 🖊\n\n\n## abc", "a\n===\n\n> **bold**",
               "1. apple\n2. juice\n", "![lake](photo.jpg)\n\n---\n", "<!-- comment -->\n\n[link][ref]\n\n[ref]: https://example.org\n",
               "A\n\n\nB\n\nC\n", "α\n\n\n\n"] {
        let m = Manuscript(md)
        #expect(m.markdown(m.content) == md)
    }
}

@Test func formattedBoundary() {
    let m = Manuscript("Some words here.")
    m.content.addAttribute(.traits, value: Traits.bold.rawValue, range: NSRange(location: 4, length: 7))
    #expect(m.markdown(m.content) == "Some **words** here.")
}

@Test func codeFenceAndQuote() {
    let m = Manuscript("> A small thought\n\n```swift\nlet a = 1\nlet b = 2\n```\n")
    let r = (m.content.string as NSString).range(of: "let b = 2")
    #expect(r.location != NSNotFound)
    m.content.replaceCharacters(in: r, with: "let b = 9")
    #expect(m.markdown(m.content) == "> A small thought\n\n```swift\nlet a = 1\nlet b = 9\n```\n")
}
