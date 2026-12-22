#if os(macOS)
import AppKit
import Testing
@testable import FolioCore

@MainActor @Test func switchTabPresentation() async throws {
    _ = NSApplication.shared
    let identifier = UUID().uuidString
    func makeWindow() -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 650, height: 450),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.tabbingIdentifier = identifier
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.orderBack(nil)
        return window
    }
    let first = makeWindow()
    let second = makeWindow()
    defer { first.close(); second.close() }
    let other = NSTitlebarAccessoryViewController()
    other.view = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 18))
    first.addTitlebarAccessoryViewController(other)
    let bar = WindowTabBar()
    bar.attach(to: first)
    first.addTabbedWindow(second, ordered: .above)
    let group = try #require(first.tabGroup)
    group.selectedWindow = first
    first.update()
    let strip = try #require(first.titlebarAccessoryViewControllers.first { $0 !== other })
    #expect(strip.isHidden)
    #expect(!other.isHidden)
    bar.panelVisible = false
    #expect(!strip.isHidden)
    bar.panelVisible = true
    #expect(strip.isHidden)
    #expect(group.windows.count == 2)
    #expect(group.selectedWindow === first)
    #expect(!other.isHidden)
}

private func tab(_ name: String, links: [String] = [], parent: UUID? = nil) -> DocumentTab {
    let base = URL(fileURLWithPath: "/tmp", isDirectory: true)
    return DocumentTab(id: UUID(), file: base.appendingPathComponent(name), title: name,
                       links: links.map { DocumentLink(file: base.appendingPathComponent($0)) },
                       openedFrom: parent)
}

@Test func groupedTabs() {
    let a = tab("A.md", links: ["B.md", "C.md"])
    let independent = tab("Notes.md")
    let b = tab("B.md", links: ["D.md", "A.md"], parent: a.id)
    let tree = TabTree([a, independent, b])
    let rows = tree.rows()
    #expect(rows.map(\.depth) == [0, 1, 2, 2, 1, 0])
    #expect(rows.compactMap { $0.link == nil ? $0.tab : nil } == [a.id, b.id, independent.id])
    #expect(rows[2].tab == nil)
    #expect(rows[3].isReference && rows[3].tab == a.id)
    #expect(tree.rows(collapsed: [a.id]).map(\.tab) == [a.id, independent.id])
    #expect(tree.ancestors(of: b.id) == [a.id])
    #expect(TabTree([a, independent]).rows()[1].tab == nil)
    #expect(TabTree([independent, b]).rows().filter { $0.depth == 0 }.map(\.tab) == [independent.id, b.id])
}

@Test func sharedAndCyclicLinks() {
    let a = tab("A.md", links: ["C.md"])
    let b = tab("B.md", links: ["C.md"])
    let c = tab("C.md", links: ["D.md"], parent: b.id)
    let d = tab("D.md", links: ["B.md"], parent: c.id)
    let tree = TabTree([a, b, c, d])
    let rows = tree.rows()
    #expect(rows.filter { !$0.isReference }.count == 4)
    #expect(rows[1].isReference && rows[1].tab == c.id)
    #expect(rows.map(\.depth) == [0, 1, 0, 1, 2, 3])
    #expect(tree.ancestors(of: d.id) == [b.id, c.id])
    #expect(rows.last?.tab == b.id)
    #expect(TabTree([a, c]).ancestors(of: c.id) == [a.id])
}

@Test func extractOnlyDocumentLinks() {
    let base = URL(fileURLWithPath: "/tmp/site/Notes.md")
    let text = Manuscript("""
    [Here](#title) [Self](./Notes.md) [Web](https://example.org/hello.md) [PDF](hello.pdf)
    [First](../First%20Light.md#first) [Again](../First%20Light.md#second)
    A <a href="plan.MARKDOWN">plan</a>. `[Ignored](code.md)`
    """).content
    let links = DocumentLink.collect(in: text, relativeTo: base)
    #expect(links.map { $0.file.path } == ["/tmp/First Light.md", "/tmp/site/plan.MARKDOWN"])
    #expect(links.first?.fragment == "first")
    text.removeAttribute(.target, range: text.full)
    #expect(DocumentLink.collect(in: text, relativeTo: base).isEmpty)
}
#endif
