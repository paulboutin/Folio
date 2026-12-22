#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

/// AppKit keeps the tab strip open for groups of two or more windows.
/// Collapse its titlebar accessory so the native group and shortcuts stay intact.
@MainActor
final class WindowTabBar: NSObject {
    private weak var hiddenStrip: NSTitlebarAccessoryViewController?
    private weak var window: NSWindow?
    var panelVisible = true {
        didSet { update() }
    }

    func attach(to window: NSWindow) {
        guard self.window !== window else { return }
        let center = NotificationCenter.default
        center.removeObserver(self)
        restore()
        self.window = window
        // AppKit can add or move the strip when tabs are created or selected.
        center.addObserver(self, selector: #selector(update), name: NSWindow.didUpdateNotification, object: window)
        update()
    }

    private func restore() {
        hiddenStrip?.isHidden = false
        hiddenStrip = nil
    }

    @objc private func update() {
        guard panelVisible else {
            if hiddenStrip != nil { restore() }
            return
        }
        guard let window, window.isVisible, window.tabGroup?.isTabBarVisible == true,
              hiddenStrip?.isHidden != true else { return }
        // Leave other titlebar accessories, including any custom controls, alone.
        guard let strip = window.titlebarAccessoryViewControllers.first(where: { accessory in
            accessory.layoutAttribute == .bottom && !accessory.isHidden &&
                accessory.view.subviews.contains { $0.accessibilityRole() == .tabGroup }
        }) else { return }
        hiddenStrip = strip
        strip.isHidden = true
    }
}

struct DocumentLink: Equatable, Hashable {
    let file: URL
    var fragment: String?

    /// Use the live attributed text, so unsaved edits and HTML anchors are included.
    /// Multiple links to sections of one document share a single row.
    static func collect(in text: NSAttributedString, relativeTo source: URL?) -> [Self] {
        var result = [Self]()
        var seen = Set<URL>()
        if let source { seen.insert(source.standardizedFileURL) }
        text.enumerateAttribute(.target, in: text.full) { value, _, _ in
            guard let raw = value as? String,
                  case let .markdown(file, fragment) = LinkDestination(raw, relativeTo: source),
                  seen.insert(file).inserted else { return }
            result.append(Self(file: file, fragment: fragment))
        }
        return result
    }
}

struct DocumentTab: Identifiable, Equatable {
    let id: UUID
    var file: URL?
    var title: String
    var links: [DocumentLink]
    var openedFrom: UUID?
}

struct TabTree {
    enum Key: Hashable {
        case tab(UUID)
        case link(UUID, URL)
    }
    struct Row: Identifiable, Equatable {
        let id: Key
        let depth: Int
        let title: String
        let file: URL?
        let tab: UUID?
        let link: DocumentLink?
        let linkCount: Int
        var isReference: Bool { link != nil && tab != nil }
    }

    private let tabs: [DocumentTab]
    private var open: [URL: UUID] = [:]
    private var parents: [UUID: UUID] = [:]
    private var byID: [UUID: DocumentTab] = [:]

    init(_ tabs: [DocumentTab]) {
        self.tabs = tabs
        for tab in tabs {
            byID[tab.id] = tab
            if let file = tab.file { open[file] = tab.id }
        }
        // Give a tab one permanent place in the tree while the relationship
        // exists. Other incoming links are shortcuts, never duplicate subtrees.
        for tab in tabs {
            if let source = tab.openedFrom, let file = tab.file,
               byID[source]?.links.contains(where: { $0.file == file }) == true {
                nest(tab.id, under: source)
            }
        }
        for tab in tabs {
            for link in tab.links {
                if let child = open[link.file] { nest(child, under: tab.id) }
            }
        }
    }

    private mutating func nest(_ child: UUID, under parent: UUID) {
        guard parents[child] == nil, !ancestors(of: parent).contains(child), parent != child else { return }
        parents[child] = parent
    }

    func ancestors(of id: UUID) -> Set<UUID> {
        var result = Set<UUID>()
        var current = id
        while let parent = parents[current] {
            result.insert(parent)
            current = parent
        }
        return result
    }

    func rows(collapsed: Set<UUID> = []) -> [Row] {
        var result: [Row] = []
        func append(_ tab: DocumentTab, depth: Int) {
            result.append(Row(id: .tab(tab.id), depth: depth, title: tab.title, file: tab.file,
                              tab: tab.id, link: nil, linkCount: tab.links.count))
            guard !collapsed.contains(tab.id) else { return }
            for link in tab.links {
                if let child = open[link.file], parents[child] == tab.id, let nested = byID[child] {
                    append(nested, depth: depth + 1)
                } else {
                    result.append(Row(id: .link(tab.id, link.file), depth: depth + 1,
                                      title: link.file.deletingPathExtension().lastPathComponent,
                                      file: link.file, tab: open[link.file], link: link, linkCount: 0))
                }
            }
        }
        for tab in tabs where parents[tab.id] == nil { append(tab, depth: 0) }
        return result
    }
}

/// Each SwiftUI document scene owns its editor. This index only holds weak
/// window references, leaving saves, dirty-state prompts and undo with AppKit.
@MainActor
final class DocumentTabs: NSObject, ObservableObject {
    static let shared = DocumentTabs()
    @Published private(set) var tabs: [DocumentTab] = []
    @Published private(set) var collapsed = Set<UUID>()
    @Published private(set) var focused: UUID?
    private let windows = NSMapTable<NSUUID, NSWindow>.strongToWeakObjects()
    private var openedFrom = [ObjectIdentifier: UUID]()

    private override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(closed),
            name: NSWindow.willCloseNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(activated),
            name: NSWindow.didBecomeKeyNotification, object: nil)
    }

    private func window(_ id: UUID) -> NSWindow? { windows.object(forKey: id as NSUUID) }
    private func id(of target: NSWindow) -> UUID? { tabs.first { window($0.id) === target }?.id }

    func refresh(_ editor: Editor) {
        guard let view = editor.view, let window = view.window else { return }
        editor.tabBar.attach(to: window)
        let file = editor.fileURL?.standardizedFileURL
        let id = editor.tabID
        let old = tabs.first { $0.id == id }
        let title = file?.deletingPathExtension().lastPathComponent ?? (window.title.isEmpty ? "Untitled" : window.title)
        let tab = DocumentTab(id: id, file: file, title: title,
                              links: DocumentLink.collect(in: view.store, relativeTo: file),
                              openedFrom: openedFrom.removeValue(forKey: ObjectIdentifier(window)) ?? old?.openedFrom)
        windows.setObject(window, forKey: id as NSUUID)
        guard old != tab else { return }
        if let index = tabs.firstIndex(where: { $0.id == id }) { tabs[index] = tab }
        else { tabs.append(tab) }
        if window.isKeyWindow { reveal(id) }
    }

    @objc private func closed(_ note: Notification) {
        guard let target = note.object as? NSWindow else { return }
        openedFrom[ObjectIdentifier(target)] = nil
        guard let id = id(of: target) else { return }
        windows.removeObject(forKey: id as NSUUID)
        tabs.removeAll { $0.id == id }
        collapsed.remove(id)
    }

    @objc private func activated(_ note: Notification) {
        guard let target = note.object as? NSWindow, let id = id(of: target) else { return }
        reveal(id)
    }

    private func reveal(_ id: UUID) {
        let ancestors = TabTree(tabs).ancestors(of: id)
        if !ancestors.isDisjoint(with: collapsed) { collapsed.subtract(ancestors) }
        if focused != id { focused = id }
    }

    func toggle(_ id: UUID) {
        if !collapsed.insert(id).inserted { collapsed.remove(id) }
    }

    func close(_ id: UUID) { window(id)?.performClose(nil) }

    func select(_ row: TabTree.Row, editor: Editor) {
        if let id = row.tab, let target = window(id) {
            reveal(id)
            target.makeKeyAndOrderFront(nil)
        } else if let link = row.link, case .link(let parent, _) = row.id,
                  let origin = editor.view?.window {
            open(link.file, in: origin, parent: parent, fragment: link.fragment)
        }
    }

    func newTab(in origin: NSWindow) {
        do {
            let doc = try NSDocumentController.shared.openUntitledDocumentAndDisplay(true)
            if let target = doc.windowControllers.first?.window { attach(target, to: origin) }
        } catch { NSApp.presentError(error) }
    }

    func choose(in origin: NSWindow) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = FolioDocument.readableContentTypes
        panel.beginSheetModal(for: origin) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.open(url, in: origin)
        }
    }

    private func attach(_ target: NSWindow, to origin: NSWindow) {
        if target !== origin && origin.isVisible && origin.tabbedWindows?.contains(target) != true {
            origin.addTabbedWindow(target, ordered: .above)
        }
        target.makeKeyAndOrderFront(nil)
    }

    func open(_ file: URL, in origin: NSWindow, parent: UUID? = nil, fragment: String? = nil) {
        NSDocumentController.shared.openDocument(withContentsOf: file, display: true) { [weak self] doc, existing, error in
            if let error { NSApp.presentError(error); return }
            guard let self, let target = doc?.windowControllers.first?.window else { return }
            if !existing {
                if let parent {
                    if let index = tabs.firstIndex(where: { self.window($0.id) === target }) {
                        tabs[index].openedFrom = parent
                    } else { openedFrom[ObjectIdentifier(target)] = parent }
                }
                attach(target, to: origin)
            } else { target.makeKeyAndOrderFront(nil) }
            if let id = id(of: target) { reveal(id) }
            guard let fragment else { return }
            DispatchQueue.main.async {
                func findPage(_ parent: NSView) -> WritingView? {
                    if let page = parent as? WritingView { return page }
                    return parent.subviews.lazy.compactMap(findPage).first
                }
                guard let page = target.contentView.flatMap(findPage),
                      let location = page.store.headingLocation(fragment) else { return }
                page.owner?.jump(location)
            }
        }
    }
}
#endif
