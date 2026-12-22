import SwiftUI

/// A separate TextKit stack keeps printing independent of the editor's size,
/// zoom, selection and undo history. It draws the same markers and backgrounds.
final class PrintLayout {
    struct Page {
        let glyphs: NSRange
        let top: CGFloat
    }

    private struct Line {
        let glyphs: NSRange
        let rect: CGRect
        let block: Block
        let startsParagraph: Bool
    }

    private let text: NSTextStorage
    private let layout = PageLayout()
    private let container = NSTextContainer(size: .zero)
    private(set) var pages: [Page] = []
    private(set) var area = CGRect.zero

    init(content: NSAttributedString, preferences: Preferences) {
        var prefs = preferences
        if prefs.theme == .night { prefs.theme = .paper }
        // The default 18-point screen body becomes roughly 12 points on paper.
        let style = Typography(prefs: prefs, dark: false, zoom: .twoThirds)
        text = NSTextStorage(attributedString: content)
        style.apply(text)
        layout.accent = style.accent
        layout.zoom = style.zoom.factor
        text.addLayoutManager(layout)
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
    }

    func paginate(paper: CGRect, printable: CGRect) {
        let margin = min(54, floor(min(paper.width, paper.height) * 0.09))
        let inset = paper.insetBy(dx: margin, dy: margin)
        // Keep the footer inside the printer's imageable area, including
        // devices with an unusually large unprintable trailing edge.
        let imageable = printable.isEmpty ? paper : printable.intersection(paper)
        let safe = inset.intersection(imageable)
        var bounds = safe.isEmpty ? inset : safe
        bounds.size.height -= min(bounds.height / 4, max(0, 28 - (imageable.maxY - bounds.maxY)))
        guard bounds != area, bounds.width > 0, bounds.height > 0 else { return }
        area = bounds
        layout.pictureLimit = bounds.height * 0.72
        container.size = CGSize(width: area.width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)

        var lines = [Line]()
        let string = text.string as NSString
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { [self] rect, _, _, glyphs, _ in
            guard glyphs.length > 0 else { return }
            let index = layout.characterIndexForGlyph(at: glyphs.location)
            lines.append(Line(glyphs: glyphs, rect: rect, block: text.attrs(index).block,
                              startsParagraph: index == 0 || string.character(at: index - 1) == 10))
        }
        pages.removeAll(keepingCapacity: true)
        var start = 0
        // Leave space for the vertical padding on code blocks.
        let available = max(1, area.height - 8)
        while start < lines.count {
            let top = lines[start].rect.minY
            var end = start + 1
            while end < lines.count && lines[end].rect.maxY - top <= available { end += 1 }
            if end < lines.count {
                let limit = end
                // Keep a single opening or closing line with its paragraph.
                if !lines[end].startsParagraph, end > start + 1 {
                    if lines[end-1].startsParagraph || end + 1 == lines.count || lines[end+1].startsParagraph {
                        end -= 1
                    }
                }
                // Carry a stranded heading or table header onto the next sheet.
                while end > start && (lines[end-1].block.level > 0 || lines[end-1].block == .header) {
                    end -= 1
                }
                if end == start { end = limit }
            }
            let range = NSUnionRange(lines[start].glyphs, lines[end-1].glyphs)
            pages.append(Page(glyphs: range, top: top))
            start = end
        }
        if pages.isEmpty { pages.append(Page(glyphs: NSRange(), top: 0)) }
    }

    func draw(page index: Int, at origin: CGPoint = .zero) {
        guard pages.indices.contains(index) else { return }
        let page = pages[index]
        let point = CGPoint(x: origin.x + area.minX, y: origin.y + area.minY + 5 - page.top)
        if page.glyphs.length > 0 {
            layout.drawBackground(forGlyphRange: page.glyphs, at: point)
            layout.drawGlyphs(forGlyphRange: page.glyphs, at: point)
        }
        if pages.count > 1 {
            let label = "\(index + 1) / \(pages.count)" as NSString
            let attrs: Attributes = [.font: Typeface.monospacedDigitSystemFont(ofSize: 9, weight: .regular),
                                     .foregroundColor: Ink(hex: 0x62696b)]
            label.draw(at: CGPoint(x: origin.x + area.maxX - label.size(withAttributes: attrs).width,
                                   y: origin.y + area.maxY + 15), withAttributes: attrs)
        }
    }
}

#if os(macOS)
/// AppKit calls knowsPageRange again after paper, orientation or scale changes.
final class PrintView: NSView {
    private let layoutForPrint: PrintLayout
    private var sheetSize = CGSize.zero

    init(layout: PrintLayout) {
        layoutForPrint = layout
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { return nil }
    override var isFlipped: Bool { true }

    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        let info = NSPrintOperation.current?.printInfo ?? .shared
        let factor = info.scalingFactor > 0 ? info.scalingFactor : 1
        sheetSize = CGSize(width: info.paperSize.width / factor, height: info.paperSize.height / factor)
        let imageable = info.imageablePageBounds
        let printable = CGRect(x: imageable.minX / factor, y: sheetSize.height - imageable.maxY / factor,
                               width: imageable.width / factor, height: imageable.height / factor)
        layoutForPrint.paginate(paper: CGRect(origin: .zero, size: sheetSize), printable: printable)
        let count = layoutForPrint.pages.count
        setFrameSize(CGSize(width: sheetSize.width, height: sheetSize.height * CGFloat(count)))
        range.pointee = NSRange(location: 1, length: count)
        return true
    }

    override func rectForPage(_ page: Int) -> NSRect {
        CGRect(origin: CGPoint(x: 0, y: CGFloat(page - 1) * sheetSize.height), size: sheetSize)
    }

    override func locationOfPrintRect(_ rect: NSRect) -> NSPoint { .zero }

    override func draw(_ dirtyRect: NSRect) {
        guard sheetSize.height > 0 else { return }
        let page = NSPrintOperation.current?.currentPage ?? Int(dirtyRect.minY / sheetSize.height) + 1
        layoutForPrint.draw(page: page - 1, at: rectForPage(page).origin)
    }

    func operation(title: String, info: NSPrintInfo = .shared) -> NSPrintOperation {
        let operation = NSPrintOperation(view: self, printInfo: info)
        operation.jobTitle = title
        operation.canSpawnSeparateThread = false
        return operation
    }
}
#else
final class PrintRenderer: UIPrintPageRenderer {
    private let layout: PrintLayout

    init(layout: PrintLayout) {
        self.layout = layout
        super.init()
    }

    override var numberOfPages: Int {
        layout.paginate(paper: paperRect, printable: printableRect)
        return layout.pages.count
    }

    override func drawPage(at pageIndex: Int, in printableRect: CGRect) {
        layout.paginate(paper: paperRect, printable: printableRect)
        layout.draw(page: pageIndex)
    }
}
#endif

extension Editor {
    func printDocument() {
        guard let view, let window = view.window else { return }
        let layout = PrintLayout(content: view.store, preferences: typography.prefs)
        let title = fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled"
        #if os(macOS)
        guard NSPrintOperation.current == nil, window.attachedSheet == nil else { return }
        let operation = PrintView(layout: layout).operation(title: title)
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        #else
        view.resignFirstResponder()
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = title
        info.outputType = .general
        controller.printInfo = info
        controller.printPageRenderer = PrintRenderer(layout: layout)
        let completion: UIPrintInteractionController.CompletionHandler = { [weak self] controller, _, error in
            controller.printPageRenderer = nil
            self?.printError = error?.localizedDescription
        }
        let presented: Bool
        if window.traitCollection.userInterfaceIdiom == .pad {
            let anchor = CGRect(x: view.bounds.maxX - 24, y: view.bounds.minY, width: 1, height: 1)
            presented = controller.present(from: anchor, in: view, animated: true, completionHandler: completion)
        } else {
            presented = controller.present(animated: true, completionHandler: completion)
        }
        if !presented {
            controller.printPageRenderer = nil
            printError = "Printing is unavailable on this device."
        }
        #endif
    }
}
