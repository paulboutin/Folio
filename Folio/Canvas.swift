import SwiftUI

#if os(iOS)
typealias NSTextStorageEditActions = NSTextStorage.EditActions
#endif

/// TextKit draws the list markers and quote rules outside the editable text.
final class PageLayout: NSLayoutManager {
    var accent = Ink(hex: 0x008477)
    var zoom: CGFloat = 1
    var tasks = [Int: CGRect]()
    var pictureLimit: CGFloat = 1200
    var findings = [Finding]()

    override func processEditing(for textStorage: NSTextStorage, edited editMask: NSTextStorageEditActions,
                                 range newCharRange: NSRange, changeInLength delta: Int, invalidatedRange: NSRange) {
        if editMask.contains(.editedCharacters) && !findings.isEmpty {
            let oldEnd = NSMaxRange(newCharRange) - delta
            findings = findings.compactMap { item in
                if NSMaxRange(item.range) < newCharRange.location { return item }
                guard item.range.location > oldEnd else { return nil }
                var shifted = item
                shifted.range.location += delta
                return shifted
            }
        }
        super.processEditing(for: textStorage, edited: editMask, range: newCharRange,
                             changeInLength: delta, invalidatedRange: invalidatedRange)
    }

    override func drawGlyphs(forGlyphRange range: NSRange, at origin: CGPoint) {
        super.drawGlyphs(forGlyphRange: range, at: origin)
        drawFindings(in: range, at: origin)
    }

    override func drawBackground(forGlyphRange range: NSRange, at origin: CGPoint) {
        super.drawBackground(forGlyphRange: range, at: origin)
        guard let text = textStorage, range.length > 0 else { return }
        let chars = characterRange(forGlyphRange: range, actualGlyphRange: nil)
        tasks = tasks.filter { !NSLocationInRange($0.key, chars) && $0.key < text.length }
        enumerateLineFragments(forGlyphRange: range) { [self] rect, used, container, glyphs, _ in
            guard glyphs.length > 0 else { return }
            let index = characterIndexForGlyph(at: glyphs.location)
            let a = text.attrs(index)
            let kind = a.block
            guard kind.list || kind.table || kind == .code || kind == .quote || kind == .divider else { return }
            let p = (text.string as NSString).paragraphRange(for: NSRange(location: index, length: 0))
            let first = index == p.location
            if kind.list && !first { return }
            let font = (a[.font] as? Typeface) ?? Typeface.systemFont(ofSize: 17)
            let size = font.pointSize
            let paragraph = a[.paragraphStyle] as? NSParagraphStyle
            let last = NSMaxRange(characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)) >= NSMaxRange(p)
            // A line fragment includes paragraph spacing. Leave that whitespace
            // outside the quote rule and code shading, including on paper.
            let before = first ? paragraph?.paragraphSpacingBefore ?? 0 : 0
            let after = last ? paragraph?.paragraphSpacing ?? 0 : 0
            let x = origin.x + container.lineFragmentPadding + CGFloat(min(a.depth, 8)) * size * 1.25
            let top = origin.y + rect.minY + before
            let height = max(1, rect.height - before - after)
            let baseline = origin.y + rect.minY + location(forGlyphAt: glyphs.location).y
            let center = baseline - font.capHeight * 0.5
            let width = max(1, container.size.width - container.lineFragmentPadding * 2)
            let tint = accent
            tint.setFill()
            if kind == .quote {
                PathShape(roundedRect: CGRect(x: x, y: top, width: 3.5 * zoom, height: height), cornerRadius: 1.75 * zoom).fill()
            } else if kind == .code || kind == .header || kind == .row {
                tint.withAlphaComponent(kind == .row ? 0.035 : 0.085).setFill()
                let pad: CGFloat = (kind == .code ? 7 : 2) * zoom
                PathShape(rect: CGRect(x: x, y: top - (first ? pad : 0), width: width,
                                       height: height + (first ? pad : 0) + (last ? pad : 0))).fill()
            } else if first && kind == .divider {
                tint.withAlphaComponent(0.35).setFill()
                PathShape(rect: CGRect(x: x, y: center, width: width, height: zoom)).fill()
            } else if first && kind == .bullet {
                PathShape(ovalIn: CGRect(x: x+size*0.43, y: center-size*0.17, width: size*0.34, height: size*0.34)).fill()
            } else if first && kind == .ordered {
                let number = "\(a.ordinal)." as NSString
                let numberFont = Typeface.systemFont(ofSize: size * 0.9, weight: .medium)
                let attrs: Attributes = [.font: numberFont, .foregroundColor: tint]
                let bounds = number.size(withAttributes: attrs)
                number.draw(at: CGPoint(x: x + size * 1.55 - bounds.width, y: baseline - numberFont.ascender), withAttributes: attrs)
            } else if first && (kind == .task || kind == .done) {
                let box = CGRect(x: x + size * 0.07, y: center-size*0.48, width: size*0.96, height: size*0.96)
                tasks[index] = box.insetBy(dx: -6, dy: -6)
                let circle = PathShape(ovalIn: box)
                circle.lineWidth = 1.6 * zoom
                if kind == .task {
                    tint.withAlphaComponent(0.82).setStroke()
                    circle.stroke()
                } else {
                    circle.fill()
                    let check = PathShape()
                    check.move(to: CGPoint(x: box.minX + size * 0.23, y: box.midY))
                    check.line(to: CGPoint(x: box.minX + size * 0.42, y: box.midY + size * 0.17))
                    check.line(to: CGPoint(x: box.minX + size * 0.74, y: box.midY - size * 0.19))
                    check.lineWidth = 2 * zoom
                    check.lineCapStyle = .round
                    check.lineJoinStyle = .round
                    Ink.white.setStroke()
                    check.stroke()
                }
            }
        }
    }
}

extension WritingView {
    func applyPageStyle(_ style: Typography) {
        let factor = style.zoom.factor
        if let layout = store.layoutManagers.first as? PageLayout {
            layout.accent = style.accent
            layout.zoom = factor
            layout.tasks.removeAll()
        }
        #if os(macOS)
        insertionPointColor = style.accent
        textContainerInset = NSSize(width: 28 * factor, height: 34 * factor)
        #else
        tintColor = style.accent
        textContainerInset = UIEdgeInsets(top: 22 * factor, left: 23 * factor,
                                         bottom: 68 * factor, right: 23 * factor)
        #endif
    }

    // Remember the line being read, even if the insertion point is offscreen.
    struct Anchor { let character: Int; let offset: CGFloat }
    private var pageOrigin: CGPoint {
        #if os(macOS)
        textContainerOrigin
        #else
        CGPoint(x: textContainerInset.left, y: textContainerInset.top)
        #endif
    }

    func pictureIndex(at point: CGPoint) -> Int? {
        guard let layout = store.layoutManagers.first, let container = layout.textContainers.first else { return nil }
        let pt = CGPoint(x: point.x - pageOrigin.x, y: point.y - pageOrigin.y)
        let glyph = layout.glyphIndex(for: pt, in: container)
        guard glyph < layout.numberOfGlyphs else { return nil }
        let index = layout.characterIndexForGlyph(at: glyph)
        guard store.attrs(index)[.picture] != nil, layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1),
                                                                       in: container).contains(pt) else { return nil }
        return index
    }

    func readingAnchor() -> Anchor? {
        #if os(macOS)
        let viewport = visibleRect
        #else
        let viewport = bounds
        #endif
        guard store.length > 0, !viewport.isEmpty, let layout = store.layoutManagers.first,
              let container = layout.textContainers.first else { return nil }
        let start = viewport.minY - pageOrigin.y
        let caret = min(selection.location, store.length - 1)
        let caretY = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: caret),
                                            effectiveRange: nil).minY
        if caretY >= start && caretY < start + viewport.height {
            return Anchor(character: caret, offset: caretY - start)
        }
        guard viewport.minY > 0 else { return nil }
        let index = layout.characterIndex(for: CGPoint(x: 0, y: start + 1), in: container,
                                          fractionOfDistanceBetweenInsertionPoints: nil)
        return Anchor(character: index, offset: 0)
    }

    func restoreAnchor(_ anchor: Anchor) {
        guard anchor.character < store.length, let layout = store.layoutManagers.first else { return }
        let glyph = layout.glyphIndexForCharacter(at: anchor.character)
        let line = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        #if os(macOS)
        let height = visibleRect.height
        #else
        let height = bounds.height
        #endif
        let offset = min(anchor.offset, max(0, height - line.height))
        let top = max(0, pageOrigin.y + line.minY - offset)
        #if os(macOS)
        scroll(NSPoint(x: 0, y: top))
        #else
        setContentOffset(CGPoint(x: 0, y: min(top, max(0, contentSize.height - height))), animated: false)
        #endif
    }
}

// NSTextContainer alone cannot keep the TextKit stack alive. The editor
// owns the storage for the full lifetime of the native view.
private func makeContainer(for store: NSTextStorage) -> NSTextContainer {
    let layout = PageLayout()
    store.addLayoutManager(layout)
    let container = NSTextContainer(size: CGSize(width: 300, height: CGFloat.greatestFiniteMagnitude))
    layout.addTextContainer(container)
    container.lineFragmentPadding = 0
    container.widthTracksTextView = true
    return container
}

#if os(macOS)
extension NSBezierPath {
    convenience init(roundedRect rect: CGRect, cornerRadius: CGFloat) {
        self.init(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
    }
}

final class WritingView: NSTextView {
    let store = NSTextStorage()
    init(pageFrame: CGRect) {
        super.init(frame: pageFrame, textContainer: makeContainer(for: store))
    }
    required init?(coder: NSCoder) { return nil }
    weak var owner: Editor?
    var selection: NSRange {
        get { selectedRange() }
        set { setSelectedRange(newValue) }
    }
    func focus() { window?.makeFirstResponder(self) }
    func refresh() { needsDisplay = true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { owner?.scheduleTabUpdate() }
    }
    lazy var selectionTools = SelectionTools(page: self)
    lazy var linkHover = LinkHover(self)
    override func keyDown(with event: NSEvent) {
        let escape = event.keyCode == 53 && linkHover.visible
        linkHover.dismiss()
        if !escape { super.keyDown(with: event) }
    }
    private var selectionTracking: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let selectionTracking { removeTrackingArea(selectionTracking) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeInKeyWindow, .mouseMoved], owner: self)
        addTrackingArea(area)
        selectionTracking = area
    }
    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let pt = convert(event.locationInWindow, from: nil)
        if selection.length > 0 { selectionTools.hover(pt) }
        else { linkHover.moved(to: pt) }
    }
    override func cancelOperation(_ sender: Any?) {
        if linkHover.visible { linkHover.dismiss() }
        else if selectionTools.isHidden { super.cancelOperation(sender) } else { selectionTools.dismiss() }
    }
    override func mouseDown(with event: NSEvent) {
        linkHover.dismiss()
        selectionTools.dismiss()
        let pt = convert(event.locationInWindow, from: nil)
        if let index = pictureIndex(at: pt) {
            owner?.editImage(at: index)
        } else if let task = (layoutManager as? PageLayout)?.tasks.first(where: { $0.value.contains(pt) }) {
            owner?.check(task.key)
        } else {
            super.mouseDown(with: event)
            if selection.length > 0 { selectionTools.selectionChanged() }
        }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        let point = convert(event.locationInWindow, from: nil)
        if let hit = linkHit(at: point) {
            menu.insertItem(.separator(), at: 0)
            for (title, action) in [("Edit Link…", #selector(editClickedLink(_:))), ("Preview Link", #selector(previewLink(_:)))] {
                let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
                item.target = self
                item.representedObject = hit
                menu.insertItem(item, at: 0)
            }
        }
        guard let layout = layoutManager as? PageLayout, let container = textContainer else { return menu }
        let local = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layout.glyphIndex(for: local, in: container)
        guard glyph < layout.numberOfGlyphs,
              layout.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
                .insetBy(dx: -2, dy: -2).contains(local),
              let finding = layout.findings.first(where: { NSLocationInRange(layout.characterIndexForGlyph(at: glyph), $0.range) })
        else { return menu }
        for item in menu.items where finding.suggestions.contains(item.title) && item.submenu == nil {
            menu.removeItem(item)
        }
        let header = NSMenuItem(title: finding.category + " · Folio", action: nil, keyEquivalent: "")
        let message = NSMenuItem(title: finding.message, action: nil, keyEquivalent: "")
        message.attributedTitle = NSAttributedString(string: finding.message, attributes: [.font: NSFont.systemFont(ofSize: 12)])
        var items = [header, message]
        for choice in finding.suggestions + [finding.ignoreTitle] {
            let item = NSMenuItem(title: choice.isEmpty ? "Delete" : choice, action: #selector(resolve(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = (finding, choice)
            items.append(item)
        }
        items.append(.separator())
        for item in items.reversed() { menu.insertItem(item, at: 0) }
        return menu
    }
    @objc private func previewLink(_ sender: NSMenuItem) {
        guard let link = sender.representedObject as? LinkHit, let owner else { return }
        selectionTools.dismiss()
        linkHover.dismiss()
        linkHover.show(link, in: self, editor: owner, pinned: true)
    }
    @objc private func editClickedLink(_ sender: NSMenuItem) {
        guard let link = sender.representedObject as? LinkHit else { return }
        owner?.editLink(at: link.range)
    }
    @objc private func resolve(_ sender: NSMenuItem) {
        guard let (finding, choice) = sender.representedObject as? (Finding, String) else { return }
        if choice == finding.ignoreTitle { owner?.ignore(finding) }
        else { owner?.correct(finding, to: choice) }
    }
    override func paste(_ sender: Any?) {
        if owner?.pasteImage(from: .general) != true { pasteAsPlainText(sender) }
    }
    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)), NSPasteboard.general.availableType(from: [.png, .tiff]) != nil {
            return isEditable
        }
        return super.validateUserInterfaceItem(item)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.control, .option, .command, .shift])
        if let owner, modifiers == .control || modifiers == [.control, .shift] {
            switch event.charactersIgnoringModifiers {
            case "+", "=": owner.zoom = owner.zoom.next ?? owner.zoom
            case "-" where modifiers == .control: owner.zoom = owner.zoom.previous ?? owner.zoom
            case "0" where modifiers == .control: owner.zoom = .actual
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "b": owner?.toggle(.bold)
            case "i": owner?.toggle(.italic)
            case "k": owner?.editLink()
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct Canvas: NSViewRepresentable {
    let editor: Editor
    let style: Typography

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        let view = WritingView(pageFrame: CGRect(x: 0, y: 0, width: 640, height: 400))
        view.drawsBackground = false
        view.isRichText = true
        view.importsGraphics = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.allowsUndo = true
        view.usesFindBar = true
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.autoresizingMask = [.width]
        view.setAccessibilityLabel("Document")
        scroll.documentView = view
        editor.connect(view, style: style)
        DispatchQueue.main.async { [weak view] in view?.focus() }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        editor.restyle(style)
    }
}
#else
extension UIBezierPath {
    func line(to p: CGPoint) { addLine(to: p) }
}

final class WritingView: UITextView, UIGestureRecognizerDelegate {
    let store = NSTextStorage()
    init(pageFrame: CGRect) {
        super.init(frame: pageFrame, textContainer: makeContainer(for: store))
    }
    required init?(coder: NSCoder) { return nil }
    weak var owner: Editor?
    var selection: NSRange {
        get { selectedRange }
        set { selectedRange = newValue }
    }
    func focus() { becomeFirstResponder() }
    func refresh() { setNeedsDisplay() }
    @objc func check(_ gesture: UITapGestureRecognizer) {
        let pt = gesture.location(in: self)
        if let index = pictureIndex(at: pt) {
            owner?.editImage(at: index)
        } else if let task = (layoutManager as? PageLayout)?.tasks.first(where: { $0.value.contains(pt) }) {
            owner?.check(task.key)
        }
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        pictureIndex(at: touch.location(in: self)) != nil || (layoutManager as? PageLayout)?.tasks.values.contains(where: { $0.contains(touch.location(in: self)) }) == true
    }
}
struct Canvas: UIViewRepresentable {
    let editor: Editor
    let style: Typography

    func makeUIView(context: Context) -> WritingView {
        let view = WritingView(pageFrame: .zero)
        view.backgroundColor = .clear
        view.keyboardDismissMode = .interactive
        view.alwaysBounceVertical = true
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.allowsEditingTextAttributes = false
        view.isFindInteractionEnabled = true
        view.accessibilityLabel = "Document"
        let tap = UITapGestureRecognizer(target: view, action: #selector(WritingView.check(_:)))
        tap.delegate = view
        view.addGestureRecognizer(tap)
        editor.connect(view, style: style)
        return view
    }

    func updateUIView(_ view: WritingView, context: Context) {
        editor.restyle(style)
    }
}
#endif
