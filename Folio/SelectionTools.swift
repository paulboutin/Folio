#if os(macOS)
import AppKit

/// A child of the text view keeps the selection active while the tools are used.
final class SelectionTools: NSVisualEffectView {
    private weak var page: WritingView?
    private let link = Tool("Link", "link")
    private let bold = Tool("Bold", "bold")
    private let italic = Tool("Italic", "italic")
    private let style = Tool("Paragraph style", "chevron.down")
    private var pending: DispatchWorkItem?
    private var dismissed: NSRange?
    private var nearSelection = false

    init(page: WritingView) {
        self.page = page
        super.init(frame: NSRect(x: 0, y: 0, width: 158, height: 38))
        isHidden = true
        material = .popover
        blendingMode = .withinWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 0.7
        layer?.borderColor = NSColor.gray.withAlphaComponent(0.25).cgColor
        let shade = NSShadow()
        shade.shadowBlurRadius = 9
        shade.shadowOffset = NSSize(width: 0, height: -2)
        shade.shadowColor = NSColor.black.withAlphaComponent(0.19)
        shadow = shade
        for (i, button) in [link, bold, italic, style].enumerated() {
            button.frame = NSRect(x: 5 + 30 * i, y: 5, width: i == 3 ? 58 : 29, height: 28)
            button.target = self
            button.action = #selector(applyTool(_:))
            addSubview(button)
        }
        style.imagePosition = .imageRight
        style.symbolConfiguration = .init(pointSize: 9, weight: .semibold)
        style.font = .systemFont(ofSize: 13, weight: .medium)
        NotificationCenter.default.addObserver(self, selector: #selector(reposition),
            name: NSView.boundsDidChangeNotification, object: page.enclosingScrollView?.contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(reposition),
            name: NSView.frameDidChangeNotification, object: page)
        page.addSubview(self)
    }

    required init?(coder: NSCoder) { nil }

    func dismiss() {
        pending?.cancel()
        dismissed = page?.selection
        isHidden = true
    }

    func selectionChanged() {
        pending?.cancel()
        guard let page, page.selection.length > 0, page.selectedRanges.count == 1,
              page.selection != dismissed, !page.hasMarkedText() else {
            if page?.selection.length == 0 { dismissed = nil }
            isHidden = true
            return
        }
        dismissed = nil
        // Don't cover the drag target while extending a selection.
        if NSEvent.pressedMouseButtons & 1 != 0 { isHidden = true }
        let work = DispatchWorkItem { [weak self] in self?.present() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    func hover(_ point: NSPoint) {
        guard let page, page.selection.length > 0, isHidden,
              NSEvent.pressedMouseButtons == 0 else { return }
        let over = NSLocationInRange(page.characterIndexForInsertion(at: point), page.selection)
        defer { nearSelection = over }
        if over && !nearSelection {
            dismissed = nil
            present()
        }
    }

    @objc private func reposition() {
        guard !isHidden else { return }
        present()
    }

    private func present() {
        guard let page, let editor = page.owner, page.window?.firstResponder === page,
              page.selection.length > 0, page.selection != dismissed,
              !editor.showLink, NSEvent.pressedMouseButtons & 1 == 0,
              let layout = page.layoutManager, let container = page.textContainer,
              NSMaxRange(page.selection) <= page.store.length else { isHidden = true; return }
        let viewport = page.visibleRect.insetBy(dx: 6, dy: 4)
        let offset = page.textContainerOrigin
        let visible = layout.glyphRange(forBoundingRect: viewport.offsetBy(dx: -offset.x, dy: -offset.y), in: container)
        let selected = NSIntersectionRange(visible, layout.glyphRange(forCharacterRange: page.selection, actualCharacterRange: nil))
        guard selected.length > 0, viewport.width > frame.width else { isHidden = true; return }
        var line = NSRange()
        _ = layout.lineFragmentRect(forGlyphAt: selected.location, effectiveRange: &line)
        let rect = layout.boundingRect(forGlyphRange: NSIntersectionRange(line, selected), in: container)
            .offsetBy(dx: offset.x, dy: offset.y)
        let x = min(max(viewport.minX, rect.midX - frame.width / 2), viewport.maxX - frame.width)
        var y = rect.minY - frame.height - 5
        if y < viewport.minY {
            let end = layout.boundingRect(forGlyphRange: NSRange(location: NSMaxRange(selected)-1, length: 1), in: container)
            y = min(viewport.maxY - frame.height, end.maxY + offset.y + 4)
        }
        setFrameOrigin(NSPoint(x: x.rounded(), y: y.rounded()))
        for (tool, on) in [(link, editor.linked), (bold, editor.marks.contains(.bold)),
                           (italic, editor.marks.contains(.italic))] {
            tool.active = on
        }
        style.title = editor.kind.level > 0 ? "H\(editor.kind.level) " : "Text "
        isHidden = false
    }

    @objc private func applyTool(_ sender: NSButton) {
        guard let editor = page?.owner, page?.selection.length ?? 0 > 0 else { return }
        switch sender {
        case link: dismiss(); editor.editLink()
        case bold: editor.toggle(.bold)
        case italic: editor.toggle(.italic)
        default:
            let menu = NSMenu()
            for block in [Block.body] + Block.headings + [.bullet, .ordered, .task, .quote, .code] {
                if block == .bullet { menu.addItem(.separator()) }
                let item = menu.addItem(withTitle: block.rawValue, action: #selector(changeStyle(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = block
                item.state = editor.kind == block ? .on : .off
            }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -5), in: style)
        }
        if sender != link { selectionChanged() }
    }

    @objc private func changeStyle(_ item: NSMenuItem) {
        if let block = item.representedObject as? Block { page?.owner?.setBlock(block) }
    }

    private final class Tool: NSButton {
        var active = false { didSet { updateColor() } }
        private var hovered = false
        init(_ name: String, _ symbol: String) {
            super.init(frame: .zero)
            title = ""
            image = NSImage(systemSymbolName: symbol, accessibilityDescription: name)
            imagePosition = .imageOnly
            symbolConfiguration = .init(pointSize: 13, weight: .medium)
            isBordered = false
            refusesFirstResponder = true
            setAccessibilityLabel(name)
            toolTip = name
            wantsLayer = true
            layer?.cornerRadius = 7
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect],
                                           owner: self))
        }
        required init?(coder: NSCoder) { nil }
        override func mouseEntered(with event: NSEvent) { hovered = true; updateColor() }
        override func mouseExited(with event: NSEvent) { hovered = false; updateColor() }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .arrow) }
        private func updateColor() {
            contentTintColor = active ? .controlAccentColor : .labelColor
            layer?.backgroundColor = (active ? NSColor.controlAccentColor : .labelColor)
                .withAlphaComponent(hovered ? 0.16 : (active ? 0.12 : 0)).cgColor
        }
    }
}
#endif
