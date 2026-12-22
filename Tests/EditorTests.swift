#if os(macOS)
import AppKit
import Testing
@testable import FolioCore

@MainActor @Test func openAndEdit() throws {
    _ = NSApplication.shared
    let file = FolioDocument("# Title\n\nRead me\n\n- [ ] Pack\n")
    let editor = Editor(document: file)
    let view = WritingView(pageFrame: NSRect(x: 0, y: 0, width: 650, height: 400))
    try #require(view.textStorage === view.store)
    try #require(view.layoutManager is PageLayout)
    editor.connect(view, style: Typography(prefs: Preferences(), dark: false))
    #expect(view.string == "Title\nRead me\nPack")
    view.selection = NSRange(location: 6, length: 4)
    editor.toggle(.bold)
    editor.check(14)
    var prefs = Preferences()
    prefs.display = .baskerville
    prefs.theme = .night
    #expect(Preferences(rawValue: prefs.rawValue) == prefs)
    editor.restyle(Typography(prefs: prefs, dark: true))
    #expect(file.text == "# Title\n\n**Read** me\n\n- [x] Pack\n")
    let reopened = Manuscript(file.text)
    #expect(reopened.content.string == view.string)
    #expect(reopened.content.attrs(6).traits.contains(.bold))
    #expect(reopened.content.attrs(14).block == .done)
}
#endif

#if os(macOS)
@Test func zoomLevels() {
    let levels = DocumentZoom.allCases
    #expect(levels.map(\.rawValue) == [50, 67, 75, 90, 100, 110, 125, 150, 175, 200, 250, 300])
    #expect(levels.first?.previous == nil)
    #expect(levels.last?.next == nil)
    #expect(DocumentZoom.actual.label == "100%")
    for (lower, upper) in zip(levels, levels.dropFirst()) {
        #expect(lower.next == upper)
        #expect(upper.previous == lower)
    }
}

@MainActor @Test func zoomDocument() throws {
    _ = NSApplication.shared
    let source = "# Title\n\nBody\n\n- [ ] Task\n\n> Quote\n\n```\ncode\n```"
    let file = FolioDocument(source)
    let editor = Editor(document: file)
    let view = WritingView(pageFrame: NSRect(x: 0, y: 0, width: 700, height: 500))
    let original = Typography(prefs: Preferences(), dark: false)
    editor.connect(view, style: original)
    let selection = NSRange(location: 6, length: 4)
    view.selection = selection
    let before = NSAttributedString(attributedString: view.store)
    var enlarged = original
    enlarged.zoom = .double
    editor.restyle(enlarged)
    #expect(enlarged.pageWidth == original.pageWidth * 2)
    #expect(view.textContainerInset == NSSize(width: 56, height: 68))
    #expect((view.layoutManager as? PageLayout)?.zoom == 2)
    for word in ["Title", "Body", "Task", "Quote", "code"] {
        let index = (view.string as NSString).range(of: word).location
        let a = before.attrs(index), b = view.store.attrs(index)
        let font = try #require(a[.font] as? NSFont)
        let largeFont = try #require(b[.font] as? NSFont)
        #expect(abs(largeFont.pointSize - font.pointSize * 2) < 0.01)
        let p = try #require(a[.paragraphStyle] as? NSParagraphStyle)
        let q = try #require(b[.paragraphStyle] as? NSParagraphStyle)
        #expect(q.headIndent == p.headIndent * 2)
        #expect(q.paragraphSpacing == p.paragraphSpacing * 2)
    }
    #expect(view.selection == selection)
    #expect(file.text == source)
    #expect(editor.typography.prefs == original.prefs)
    editor.restyle(original)
    #expect(view.store.isEqual(to: before))
}

@MainActor @Test func zoomShortcuts() throws {
    _ = NSApplication.shared
    let first = Editor(document: FolioDocument("First"))
    let other = Editor(document: FolioDocument("Other"))
    let view = WritingView(pageFrame: NSRect(x: 0, y: 0, width: 700, height: 500))
    first.connect(view, style: Typography(prefs: Preferences(), dark: false))
    func press(_ key: String, _ code: UInt16, shift: Bool = false) throws {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
            modifierFlags: shift ? [.control, .shift] : .control, timestamp: 0,
            windowNumber: 0, context: nil, characters: key, charactersIgnoringModifiers: key,
            isARepeat: false, keyCode: code))
        #expect(view.performKeyEquivalent(with: event))
    }
    try press("+", 24, shift: true)
    #expect(first.zoom.rawValue == 110)
    try press("=", 24)
    #expect(first.zoom.rawValue == 125)
    try press("-", 27)
    #expect(first.zoom.rawValue == 110)
    try press("0", 29)
    #expect(first.zoom == .actual)
    try press("-", 27)
    #expect(first.zoom.rawValue == 90)
    #expect(other.zoom == .actual)
    #expect(first.document.text == "First")
}
#endif
