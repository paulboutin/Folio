#if os(macOS)
import AppKit
import Testing
@testable import FolioCore

@Test func destinations() {
    let file = URL(fileURLWithPath: "/Library/Examples/Notes.md")
    let other = URL(fileURLWithPath: "/Library/First Light.md")
    #expect(LinkDestination("../First%20Light.md#field-notes", relativeTo: file) == .markdown(other, fragment: "field-notes"))
    #expect(LinkDestination(other.absoluteString, relativeTo: nil) == .markdown(other, fragment: nil))
    #expect(LinkDestination("#hello", relativeTo: file) == .markdown(file, fragment: "hello"))
    let site = URL(string: "https://example.com/notes?a=1#hello")!
    #expect(LinkDestination(site.absoluteString, relativeTo: file) == .web(site))
    #expect(LinkDestination("www.example.com", relativeTo: file) == .web(URL(string: "https://www.example.com")!))
    for unsafe in ["javascript:alert(1)", "data:text/html,hello", "//host/a.md", "helper.command",
                   "file://host/user/notes.md", "https://user:pass@example.com", "file:///Applications/Test.app"] {
        #expect(LinkDestination(unsafe, relativeTo: file) == .unsupported)
    }
}

@MainActor @Test func editHoveredLink() throws {
    _ = NSApplication.shared
    let original = "One [**bold** and plain](old.md). See [two](other.md)."
    let editor = Editor(document: FolioDocument(original))
    let view = WritingView(pageFrame: NSRect(x: 0, y: 0, width: 650, height: 240))
    editor.connect(view, style: Typography(prefs: Preferences(), dark: false))
    let range = (view.string as NSString).range(of: "bold and plain")
    let hit = try #require(view.store.link(at: range.location + 8))
    #expect(hit.range == range)
    let selection = NSRange(location: 1, length: 0)
    view.selection = selection
    editor.editLink(at: hit.range)
    #expect(editor.linkTitle == "bold and plain" && editor.url == "old.md")
    #expect(view.selection == selection)
    #expect(editor.editingLink)
    editor.url = "new.md"
    editor.saveLink()
    #expect(editor.document.text == original.replacingOccurrences(of: "old.md", with: "new.md"))
}

@MainActor @Test func hoverLineBounds() throws {
    _ = NSApplication.shared
    let editor = Editor(document: FolioDocument("Try [a long link with words wrapping over several lines](other.md)."))
    let view = WritingView(pageFrame: NSRect(x: 0, y: 0, width: 240, height: 450))
    editor.connect(view, style: Typography(prefs: Preferences(), dark: false))
    let layout = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    layout.ensureLayout(for: container)
    func hit(_ word: String) throws -> LinkHit {
        let range = (view.string as NSString).range(of: word)
        let glyph = layout.glyphIndexForCharacter(at: range.location)
        let rect = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        return try #require(view.linkHit(at: NSPoint(x: rect.midX + view.textContainerOrigin.x,
                                                     y: rect.minY + layout.location(forGlyphAt: glyph).y + view.textContainerOrigin.y - 3)))
    }
    let first = try hit("long")
    let last = try hit("lines")
    #expect(first.range == last.range)
    #expect(first.anchor.maxY < last.anchor.minY)
    #expect(view.linkHit(at: CGPoint(x: 220, y: last.anchor.midY)) == nil)
    #expect(view.linkHit(at: CGPoint(x: 0, y: first.anchor.midY)) == nil)
}

@MainActor @Test func markdownPreview() async throws {
    _ = NSApplication.shared
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".md")
    defer { try? FileManager.default.removeItem(at: file) }
    let source = "# Hello\n\nSome text.\n\n## Field notes\n\n- One\n- Two"
    try source.write(to: file, atomically: true, encoding: .utf8)
    let editor = Editor(document: FolioDocument("A separate file"))
    let content = Manuscript(source).content
    #expect(content.headingLocation("field-notes") == (content.string as NSString).range(of: "Field notes").location)
    let preview = LinkPreview()
    preview.load(.markdown(file, fragment: "field-notes"), from: editor)
    for _ in 0..<80 where preview.image == nil && preview.message == nil {
        try await Task.sleep(for: .milliseconds(25))
    }
    let image = try #require(preview.image)
    #expect(image.size == NSSize(width: 600, height: 338))
    #expect(editor.document.text == "A separate file")
}
/// Drive the editor with a test window's own coordinates without moving the
/// computer's cursor or activating the user's real document window.
@MainActor
private class LinkWindow: NSWindow {
    var pointer = NSPoint.zero
    override var isKeyWindow: Bool { true }
    override var mouseLocationOutsideOfEventStream: NSPoint { pointer }
}

@MainActor @Test func previewDwell() async throws {
    _ = NSApplication.shared
    let rect = NSRect(x: 0, y: 0, width: 650, height: 400)
    let window = LinkWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.alphaValue = 0
    window.orderBack(nil)
    let editor = Editor(document: FolioDocument("Open [field notes](Missing.md) here."))
    let view = WritingView(pageFrame: rect)
    window.contentView = view
    editor.connect(view, style: Typography(prefs: Preferences(), dark: false))
    let hover = view.linkHover
    defer { hover.dismiss(); window.close() }
    let layout = try #require(view.layoutManager)
    let container = try #require(view.textContainer)
    layout.ensureLayout(for: container)
    let index = (view.string as NSString).range(of: "field").location
    let glyph = layout.glyphIndexForCharacter(at: index)
    let box = layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
    let pt = NSPoint(x: box.midX + view.textContainerOrigin.x,
                     y: box.minY + layout.location(forGlyphAt: glyph).y + view.textContainerOrigin.y - 2)
    func move(to point: NSPoint) {
        window.pointer = view.convert(point, to: nil)
        hover.moved(to: point)
    }
    move(to: pt)
    #expect(!hover.visible)
    move(to: .zero)
    try await Task.sleep(for: .milliseconds(510))
    #expect(!hover.visible)
    move(to: pt)
    try await Task.sleep(for: .milliseconds(600))
    try #require(hover.visible)
    #expect(view.selection == NSRange())
    let card = try #require(window.childWindows?.first)
    window.pointer = window.convertPoint(fromScreen: NSPoint(x: card.frame.midX, y: card.frame.midY))
    try await Task.sleep(for: .milliseconds(380))
    #expect(hover.visible)
    move(to: NSPoint(x: -1000, y: -1000))
    try await Task.sleep(for: .milliseconds(380))
    #expect(!hover.visible)
}
#endif
