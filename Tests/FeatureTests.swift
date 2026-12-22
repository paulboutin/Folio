#if os(macOS)
import AppKit
import Testing
@testable import FolioCore

@Test func localProofreading() async throws {
    let source = """
    # Notes 📝
    She are checking **grammer** today. Visit https://example.org/grammer or send mail to speling@example.org.

    Use `speling` or <code>grammer</code> here.

    ```
    She are speling
    ```

    A [good link](https://speling.example).

    <figure><img src="/grammer" alt="grammer"><figcaption>grammer</figcaption></figure>
    """
    let m = Manuscript(source)
    let results = await Proofreader().findings(ProofInput(m.content))
    let grammar = try #require(results.first(where: { $0.original == "are" }))
    #expect(!grammar.spelling && grammar.suggestions.contains("is"))
    let word = try #require(results.first(where: { $0.original == "grammer" }))
    #expect(word.spelling && word.suggestions.contains("grammar"))
    #expect(results.filter { $0.original == "grammer" }.count == 1)
    #expect(!results.contains(where: { $0.original == "speling" }))
    for finding in results {
        #expect((m.content.string as NSString).substring(with: finding.range) == finding.original)
    }
    #expect(m.markdown(m.content) == source)
}

@Test func renderHTML() throws {
    let original = """
    A <strong>bold</strong> and <em>gentle</em> <a href="/page" target="_blank">link</a>.

    <figure class="wide">
      <img src="/photo.webp" alt="A lake">
      <figcaption>[ Lake / <a href="https://example.org">Credit ↗</a> ]</figcaption>
    </figure>

    End.<img class="sign" src="/brand/icon.svg" alt="">
    """
    let m = Manuscript(original)
    let s = m.content.string as NSString
    #expect(!m.content.string.contains("<"))
    #expect(m.content.attrs(s.range(of: "bold").location).traits.contains(.bold))
    #expect(m.content.attrs(s.range(of: "gentle").location).traits.contains(.italic))
    #expect(m.content.attrs(s.range(of: "Credit").location).target == "https://example.org")
    #expect(m.markdown(m.content) == original)
    m.content.replaceCharacters(in: s.range(of: "End"), with: "Done")
    #expect(m.markdown(m.content) == original.replacingOccurrences(of: "End.", with: "Done."))
    m.content.replaceCharacters(in: s.range(of: "Lake"), with: "River")
    let saved = m.markdown(m.content)
    #expect(saved.contains("<figure class=\"wide\">"))
    #expect(saved.contains("<figcaption>[ River / <a href=\"https://example.org\">Credit ↗</a> ]</figcaption>"))
    #expect(Manuscript(saved).content.string == m.content.string)
}

@MainActor @Test func fitPictureAndPreserveSource() throws {
    _ = NSApplication.shared
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("Test.md")
    let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 200, pixelsHigh: 100, bitsPerSample: 8,
        samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    let image = root.appendingPathComponent("Photo 1.png")
    try bitmap.representation(using: .png, properties: [:])?.write(to: image)
    let file = FolioDocument("Some words.")
    let editor = Editor(document: file, fileURL: url)
    let view = WritingView(pageFrame: CGRect(x: 0, y: 0, width: 640, height: 480))
    editor.connect(view, style: Typography(prefs: Preferences(), dark: false))
    view.selection = NSRange(location: view.store.length, length: 0)
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    pasteboard.setData(try Data(contentsOf: image), forType: .png)
    #expect(editor.pasteImage(from: pasteboard))
    #expect(editor.imageEdit?.preview != nil)
    #expect(file.text == "Some words.")
    editor.imageEdit = nil
    editor.pickImage()
    try editor.importImage(image)
    var edit = try #require(editor.imageEdit)
    edit.picture.alt = "A & B"
    edit.picture.width = 60
    edit.picture.alignment = .right
    try editor.saveImage(edit)
    let saved = file.text
    #expect(saved.contains("width=\"60%\""))
    #expect(saved.contains("src=\"images/Photo-1-"))
    let opened = Manuscript(saved)
    let location = (opened.content.string as NSString).range(of: "\u{fffc}").location
    let pic = try #require(Picture.read(opened.content.attrs(location)[.picture]))
    #expect(pic.resolve(near: url) != nil)
    #expect(pic.width == 60 && pic.alignment == .right && pic.alt == "A & B")
    #expect(opened.markdown(opened.content) == saved)
    let layout = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    layout.ensureLayout(for: container)
    let r = layout.boundingRect(forGlyphRange: layout.glyphRange(forCharacterRange:
        (view.string as NSString).range(of: "\u{fffc}"), actualCharacterRange: nil), in: container)
    #expect(abs(r.width - container.size.width * 0.6) < 3)
    #expect(abs(r.height - r.width / 2) < 12)
    #expect(Picture(src: "../outside.png", alt: "").resolve(near: url) == nil)
}

@MainActor @Test func liveProofreading() async throws {
    _ = NSApplication.shared
    let file = FolioDocument("📝 She are checking **grammer**.")
    let editor = Editor(document: file)
    let view = WritingView(pageFrame: CGRect(x: 0, y: 0, width: 640, height: 480))
    editor.connect(view, style: Typography(prefs: Preferences(), dark: false))
    await editor.proofTask?.value
    let layout = try #require(view.layoutManager as? PageLayout)
    let typo = try #require(layout.findings.first(where: { $0.original == "grammer" }))
    #expect((view.string as NSString).substring(with: typo.range) == "grammer")
    #expect(file.text == "📝 She are checking **grammer**.")
    editor.correct(typo, to: "grammar")
    #expect(file.text == "📝 She are checking **grammar**.")
    editor.checkGrammar = false
    editor.updateProofreading()
    await editor.proofTask?.value
    #expect(layout.findings.isEmpty)
}
#endif
