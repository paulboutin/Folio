#if os(macOS)
import AppKit
import PDFKit
import Testing
@testable import FolioCore

@MainActor
private func savePDF(_ layout: PrintLayout, name: String, landscape: Bool = false) throws -> PDFDocument {
    let base = ProcessInfo.processInfo.environment["FOLIO_PRINT_TEST_OUTPUT"]
        .map { URL(fileURLWithPath: $0, isDirectory: true) }
    let dir = base ?? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { if base == nil { try? FileManager.default.removeItem(at: dir) } }
    let url = dir.appendingPathComponent(name).appendingPathExtension("pdf")
    let info = NSPrintInfo(dictionary: [:])
    info.paperSize = CGSize(width: 612, height: 792)
    info.orientation = landscape ? .landscape : .portrait
    info.jobDisposition = .save
    info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
    let operation = PrintView(layout: layout).operation(title: name, info: info)
    operation.showsPrintPanel = false
    operation.showsProgressPanel = false
    try #require(operation.printInfo.jobDisposition == .save)
    try #require(operation.run())
    return try #require(PDFDocument(data: Data(contentsOf: url)))
}

@MainActor @Test func styledPrintAndPDF() throws {
    _ = NSApplication.shared
    let sample = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("First Light.md")
    let source = try String(contentsOf: sample, encoding: .utf8)
    let file = FolioDocument(source)
    let editor = Editor(document: file)
    let view = WritingView(pageFrame: CGRect(x: 0, y: 0, width: 650, height: 400))
    var prefs = Preferences()
    prefs.theme = .night
    editor.connect(view, style: Typography(prefs: prefs, dark: true, zoom: .triple))
    view.selection = NSRange(location: 6, length: 4)
    let old = NSAttributedString(attributedString: view.store)
    let layout = PrintLayout(content: view.store, preferences: prefs)
    let pdf = try savePDF(layout, name: "First Light")
    #expect(pdf.pageCount == 1)
    let content = try #require(pdf.string)
    #expect(content.contains("First light"))
    #expect(content.contains("quiet knock"))
    #expect(content.contains("field notebook"))
    #expect(content.contains("Follow the trail"))
    #expect(!content.contains("**"))
    #expect(!content.contains("[x]"))
    #expect(!content.contains("# "))
    #expect(file.text == source)
    #expect(view.selection == NSRange(location: 6, length: 4))
    #expect(view.store.isEqual(to: old))

    let body = (1...80).map { n in
        let heading = n.isMultiple(of: 5) ? "## Section \(n)\n\n" : ""
        return heading + "Entry-\(1000+n) was recorded in the **field notebook** beside the old harbor. The boat went past the red buoy just before dawn."
    }.joined(separator: "\n\n")
    let long = "# Notes\n\n> A field guide\n\n```swift\nlet tide = 12\n```\n\n" + body
    let pages = PrintLayout(content: Manuscript(long).content, preferences: Preferences())
    for landscape in [false, true] {
        let multi = try savePDF(pages, name: landscape ? "Landscape" : "Portrait", landscape: landscape)
        #expect(multi.pageCount > 2)
        let output = try #require(multi.string)
        #expect(output.contains("let tide = 12"))
        for n in 1...80 { #expect(output.components(separatedBy: "Entry-\(1000+n)").count == 2) }
        for index in 0..<multi.pageCount {
            let page = try #require(multi.page(at: index))
            let text = try #require(page.string)
            let size = page.bounds(for: .mediaBox).size
            #expect((size.width > size.height) == landscape)
            #expect(text.contains("\(index + 1) / \(multi.pageCount)"))
            for n in stride(from: 5, through: 80, by: 5) {
                if text.components(separatedBy: .newlines).contains("Section \(n)") {
                    #expect(text.contains("Entry-\(1000+n)"))
                }
            }
        }
    }
}

@MainActor @Test func paginationCoversEveryGlyph() {
    _ = NSApplication.shared
    let input = (1...200).map { "Row \($0) with one very long wrapped sentence." }.joined(separator: " ")
    let text = Manuscript(input).content
    let layout = PrintLayout(content: text, preferences: Preferences())
    let sheet = CGRect(x: 0, y: 0, width: 400, height: 480)
    layout.paginate(paper: sheet, printable: sheet)
    #expect(layout.pages.count > 1)
    var next = 0
    for page in layout.pages {
        #expect(page.glyphs.location == next)
        #expect(page.glyphs.length > 0)
        next = NSMaxRange(page.glyphs)
    }
    #expect(next == text.length)
    let count = layout.pages.count
    layout.paginate(paper: sheet, printable: sheet.insetBy(dx: 70, dy: 80))
    #expect(layout.pages.count > count)
    #expect(layout.area == CGRect(x: 70, y: 80, width: 260, height: 292))
    let empty = PrintLayout(content: NSAttributedString(), preferences: Preferences())
    empty.paginate(paper: sheet, printable: sheet)
    #expect(empty.pages.count == 1)
}
#endif
