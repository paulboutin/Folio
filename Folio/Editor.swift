import Combine
import SwiftUI

/// Zoom belongs to the open document window, independent of the saved font preferences.
enum DocumentZoom: Int, CaseIterable {
    case half = 50, twoThirds = 67, threeQuarters = 75, smaller = 90
    case actual = 100, larger = 110, quarterMore = 125, halfMore = 150
    case threeQuartersMore = 175, double = 200, twoAndAHalf = 250, triple = 300

    var factor: CGFloat { CGFloat(rawValue) / 100 }
    var label: String { "\(rawValue)%" }
    var next: Self? { Self.allCases.first { $0.rawValue > rawValue } }
    var previous: Self? { Self.allCases.last { $0.rawValue < rawValue } }
}

struct OutlineItem: Identifiable, Equatable {
    var id: Int
    var level: Int
    var title: String
}

@MainActor
final class Editor: NSObject, ObservableObject {
    weak var view: WritingView?
    let document: FolioDocument
    #if os(macOS)
    let tabID = UUID()
    let tabBar = WindowTabBar()
    var fileURL: URL? {
        didSet { if oldValue != fileURL { scheduleTabUpdate() } }
    }
    private var tabUpdate: Task<Void, Never>?
    func scheduleTabUpdate() {
        guard tabUpdate == nil else { return }
        tabUpdate = Task { [weak self] in
            guard let self else { return }
            self.tabUpdate = nil
            DocumentTabs.shared.refresh(self)
        }
    }
    #else
    var fileURL: URL?
    #endif
    #if os(iOS)
    @Published var printError: String?
    #endif
    let proofreader = Proofreader()
    var proofTask: Task<Void, Never>?
    var checkSpelling = true
    var checkGrammar = true
    var ignored = Set<String>()
    deinit { proofTask?.cancel() }
    private let manuscript: Manuscript
    private var busy = false
    var typography = Typography(prefs: Preferences(), dark: false)
    @Published var zoom = DocumentZoom.actual
    @Published var kind = Block.body
    @Published var marks = Traits()
    @Published var linked = false
    @Published var outline = [OutlineItem]()
    @Published var words = 0
    @Published var importingImage = false
    @Published var imageEdit: ImageEdit?
    @Published var imageError: String?
    private var insertion = NSRange()
    @Published var showLink = false
    @Published var linkTitle = ""
    @Published var url = ""
    private var linkRange = NSRange()
    private(set) var editingLink = false
    private var storage: NSTextStorage { view!.store }
    private var selection: NSRange { view?.selection ?? NSRange() }

    init(document: FolioDocument, fileURL: URL? = nil) {
        self.fileURL = fileURL
        self.document = document
        manuscript = Manuscript(document.text)
        super.init()
        statistics(manuscript.content)
    }

    func connect(_ view: WritingView, style: Typography) {
        self.view = view
        view.owner = self
        typography = style
        view.applyPageStyle(style)
        let text = NSMutableAttributedString(attributedString: manuscript.content)
        Picture.attach(in: text, file: fileURL)
        style.apply(text)
        storage.setAttributedString(text)
        view.selection = NSRange()
        view.typingAttributes = style.styled(text.attrs(0))
        view.delegate = self
        #if os(macOS)
        scheduleTabUpdate()
        #endif
        updateProofreading()
        DispatchQueue.main.async { [weak self] in self?.sync() }
    }

    func restyle(_ style: Typography) {
        guard let view, typography != style else { return }
        busy = true
        let zooming = style.zoom != typography.zoom
        let anchor = zooming ? view.readingAnchor() : nil
        typography = style
        let typing = view.typingAttributes
        view.applyPageStyle(style)
        style.apply(storage)
        view.typingAttributes = style.styled(typing)
        view.refresh()
        busy = false
        if let anchor {
            DispatchQueue.main.async { [weak view, weak self] in
                guard self?.typography.zoom == style.zoom else { return }
                view?.restoreAnchor(anchor)
            }
        }
    }

    func sync() {
        guard let view, !busy else { return }
        let r = selection
        guard r.location <= storage.length else { return }
        let a = r.length > 0 ? storage.attrs(r.location) : view.typingAttributes
        if kind != a.block { kind = a.block }
        if marks != a.traits { marks = a.traits }
        if linked != (a.target != nil) { linked = a.target != nil }
        #if os(macOS)
        if view.window != nil { view.selectionTools.selectionChanged() }
        #endif
    }

    private func statistics(_ text: NSAttributedString) {
        var headings = [OutlineItem]()
        let s = text.string as NSString
        text.paragraphs { range, a in
            if a.block.level > 0 {
                let title = s.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty { headings.append(OutlineItem(id: range.location, level: a.block.level, title: title)) }
            }
        }
        if outline != headings { outline = headings }
        let count = text.string.split(whereSeparator: \.isWhitespace).count
        if count != words { words = count }
    }

    func jump(_ index: Int) {
        guard let view, index <= storage.length else { return }
        view.focus()
        view.selection = NSRange(location: index, length: 0)
        view.scrollRangeToVisible(view.selection)
    }

    func changed() {
        guard let view, !busy else { return }
        document.edit(manuscript.markdown(storage))
        statistics(storage)
        #if os(macOS)
        scheduleTabUpdate()
        #endif
        updateProofreading()
        view.refresh()
        sync()
    }

    /// Register replacements on the same undo stack that handles keyboard edits.
    private func replace(_ r: NSRange, with content: NSAttributedString, select: NSRange,
                         typing: Attributes? = nil, action: String = "Format") {
        guard let view, NSMaxRange(r) <= storage.length else { return }
        let old = storage.attributedSubstring(from: r)
        let prior = selection, previous = view.typingAttributes
        let inserted = NSRange(location: r.location, length: content.length)
        #if os(macOS)
        view.breakUndoCoalescing()
        #endif
        view.undoManager?.registerUndo(withTarget: self) { editor in
            editor.replace(inserted, with: old, select: prior, typing: previous, action: action)
        }
        view.undoManager?.setActionName(action)
        busy = true
        let styled = NSMutableAttributedString(attributedString: content)
        typography.apply(styled)
        storage.replaceCharacters(in: r, with: styled)
        view.selection = select
        if let typing { view.typingAttributes = typography.styled(typing) }
        busy = false
        changed()
    }

    private func format(_ range: NSRange, adjust: (inout Attributes) -> Void) {
        guard let view else { return }
        view.focus()
        var typing = view.typingAttributes
        adjust(&typing)
        if range.length == 0 {
            view.typingAttributes = typography.styled(typing)
            sync()
            return
        }
        let copy = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        copy.enumerateAttributes(in: copy.full, options: .reverse) { attributes, r, _ in
            var a = attributes
            adjust(&a)
            copy.setAttributes(a, range: r)
        }
        replace(range, with: copy, select: selection, typing: selection.length == 0 ? typing : nil)
    }

    func toggle(_ trait: Traits) {
        let remove = marks.contains(trait)
        format(selection) { a in
            if remove { a.traits.remove(trait) } else { a.traits.insert(trait) }
        }
    }

    func setBlock(_ block: Block, at index: Int? = nil) {
        guard view != nil else { return }
        let s = storage.string as NSString
        let range = s.paragraphRange(for: index.map { NSRange(location: $0, length: 0) } ?? selection)
        var number = 1
        if block == .ordered, range.location > 0 {
            let prev = storage.attrs(range.location-1)
            if prev.block == .ordered { number = prev.ordinal + 1 }
        }
        if block == .ordered && range.length > 0 {
            let copy = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
            copy.paragraphs { r, _ in
                copy.addAttributes([.block: block.rawValue, .ordinal: number], range: r)
                number += 1
            }
            replace(range, with: copy, select: selection, typing: copy.attrs(0))
        } else {
            format(range) { a in
                a.block = block
                if !block.list { a[.depth] = nil }
                if block != .code { a[.language] = nil }
            }
        }
    }

    func correct(_ issue: Finding, to replacement: String) {
        guard let view, NSMaxRange(issue.range) <= storage.length,
              (storage.string as NSString).substring(with: issue.range) == issue.original,
              issue.suggestions.contains(replacement) else { return }
        // Preserve formatting on unchanged parts of a phrase.
        var old = issue.original[...], new = replacement[...]
        var start = issue.range.location
        while let first = old.first, first == new.first {
            start += String(first).utf16.count
            old.removeFirst()
            new.removeFirst()
        }
        while let last = old.last, last == new.last {
            old.removeLast()
            new.removeLast()
        }
        let range = NSRange(location: start, length: old.utf16.count)
        let attrs = storage.attrs(min(start, NSMaxRange(issue.range) - 1))
        let content = NSAttributedString(string: String(new), attributes: attrs)
        view.focus()
        replace(range, with: content, select: NSRange(location: issue.range.location + replacement.utf16.count,
                                                     length: 0), action: "Correction")
    }

    func check(_ index: Int) {
        guard view != nil else { return }
        let current = storage.attrs(index).block
        guard current == .task || current == .done else { return }
        let previous = view?.typingAttributes
        setBlock(current == .task ? .done : .task, at: index)
        if let previous, (storage.string as NSString).paragraphRange(for: selection).location != index {
            view?.typingAttributes = previous
            sync()
        }
    }

    func pickImage() {
        if selection.length == 1, let _ = storage.attrs(selection.location)[.picture] {
            editImage(at: selection.location)
            return
        }
        guard fileURL != nil else {
            imageError = "Save this document first so Folio can keep images beside it."
            return
        }
        insertion = selection
        importingImage = true
    }

    #if os(macOS)
    func pasteImage(from board: NSPasteboard) -> Bool {
        // Prefer text for mixed clipboard items (web selections and copied text).
        guard board.availableType(from: [.string]) == nil,
              board.availableType(from: [.png, .tiff]) != nil else { return false }
        guard fileURL != nil else {
            imageError = "Save this document first so Folio can keep images beside it."
            return true
        }
        let png = board.data(forType: .png) ?? board.data(forType: .tiff).flatMap {
            NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:])
        }
        guard let png, png.count <= 64_000_000, let preview = Picture.decode(png, ext: "png") else {
            imageError = "Folio couldn’t read this image. Try inserting a smaller PNG or JPEG."
            return true
        }
        imageEdit = ImageEdit(picture: Picture(src: "Image.png", alt: ""), preview: preview,
                              data: png, range: selection, editing: false)
        return true
    }
    #endif

    func importImage(_ url: URL) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let preview = Picture.load(url) else { throw CocoaError(.fileReadCorruptFile) }
        let data = try Data(contentsOf: url)
        let picture = Picture(src: url.lastPathComponent, alt: url.deletingPathExtension().lastPathComponent)
        imageEdit = ImageEdit(picture: picture, preview: preview, data: data, range: insertion, editing: false)
    }

    func editImage(at index: Int) {
        let a = storage.attrs(index)
        guard let picture = Picture.read(a[.picture]) else { return }
        let attachment = a[.attachment] as? PictureAttachment
        imageEdit = ImageEdit(picture: picture, preview: attachment?.missing == true ? nil : attachment?.image,
                              range: NSRange(location: index, length: 1), editing: true)
    }

    func removeImage(_ edit: ImageEdit) {
        guard edit.editing, storage.attrs(edit.range.location)[.picture] != nil else { return }
        replace(edit.range, with: NSAttributedString(string: ""), select: NSRange(location: edit.range.location, length: 0),
                typing: [:], action: "Remove Image")
    }

    func saveImage(_ edit: ImageEdit) throws {
        guard let fileURL, let view, NSMaxRange(edit.range) <= storage.length else { throw CocoaError(.fileNoSuchFile) }
        var pic = edit.picture
        if let data = edit.data {
            let folder = fileURL.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent("images")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard folder.resolvingSymlinksInPath().path == folder.path else { throw CocoaError(.fileWriteNoPermission) }
            let name = (pic.src as NSString).deletingPathExtension.replacingOccurrences(of: "[^a-zA-Z0-9_-]+", with: "-", options: .regularExpression)
            let ext = (pic.src as NSString).pathExtension.lowercased().filter { $0.isLetter || $0.isNumber }
            let dest = folder.appendingPathComponent("\(name.prefix(72))-\(UUID().uuidString.prefix(8))").appendingPathExtension(ext)
            try data.write(to: dest, options: .withoutOverwriting)
            pic.src = "images/" + dest.lastPathComponent
        }
        pic.format()
        let string = storage.string as NSString
        let output = NSMutableAttributedString(string: "")
        var a = edit.editing ? storage.attrs(edit.range.location) : [:]
        a[.attachment] = nil
        if !edit.editing, edit.range.location > 0, string.character(at: edit.range.location - 1) != 10 {
            var previous = storage.attrs(edit.range.location - 1)
            for key in [NSAttributedString.Key.attachment, .picture, .tags, .lineBreak, .target, .traits] { previous[key] = nil }
            output.append(NSAttributedString(string: "\n", attributes: previous))
        }
        output.append(pic.attributed(a))
        let after = NSMaxRange(edit.range)
        if !edit.editing, after == storage.length || string.character(at: after) != 10 {
            output.append(NSAttributedString(string: "\n"))
        }
        Picture.attach(in: output, file: fileURL)
        view.focus()
        replace(edit.range, with: output, select: NSRange(location: edit.range.location + output.length, length: 0),
                typing: [:], action: edit.editing ? "Format Image" : "Insert Image")
    }

    func editLink(at highlighted: NSRange? = nil) {
        guard view != nil else { return }
        #if os(macOS)
        view?.linkHover.dismiss()
        #endif
        linkRange = highlighted ?? selection
        var position = linkRange.location
        if position == storage.length || storage.attrs(position).target == nil, linkRange.length == 0, position > 0 {
            position -= 1
        }
        url = ""
        editingLink = false
        if let link = storage.link(at: position) {
            linkRange = link.range
            url = link.url
            editingLink = true
        } else if highlighted != nil { return }
        linkTitle = (storage.string as NSString).substring(with: linkRange)
        showLink = true
    }

    func saveLink(remove: Bool = false) {
        guard let view else { return }
        showLink = false
        var a = linkRange.location < storage.length ? storage.attrs(linkRange.location) : view.typingAttributes
        let destination = url.trimmingCharacters(in: .whitespacesAndNewlines)
        a[.target] = remove ? nil : destination
        if remove { a[.hint] = nil; a.traits.remove(.image) }
        let title = linkTitle.isEmpty ? destination : linkTitle
        let content: NSAttributedString
        if title == (storage.string as NSString).substring(with: linkRange) {
            let copy = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: linkRange))
            if remove {
                copy.removeAttribute(.target, range: copy.full)
                copy.removeAttribute(.hint, range: copy.full)
            } else { copy.addAttribute(.target, value: destination, range: copy.full) }
            content = copy
        } else {
            content = NSAttributedString(string: title, attributes: a)
        }
        a[.target] = nil
        a[.hint] = nil
        a.traits.remove(.image)
        view.focus()
        replace(linkRange, with: content, select: NSRange(location: linkRange.location + content.length, length: 0),
                typing: a, action: "Link")
    }

    func shouldChange(_ r: NSRange, _ input: String?) -> Bool {
        guard let view, !busy, let input else { return true }
        let s = storage.string as NSString
        let p = s.paragraphRange(for: NSRange(location: r.location, length: 0))
        let current = p.length > 0 ? storage.attrs(p.location) : view.typingAttributes
        let block = current.block
        if input.isEmpty && block.list && r.length == 1 && NSMaxRange(r) == p.location && p.location > 0 {
            setBlock(.body)
            return false
        }
        guard input == "\n" else { return true }
        if block.list && s.substring(with: p).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            setBlock(.body)
            return false
        }
        var next = current
        next[.target] = nil
        next[.hint] = nil
        next.traits = []
        var string = "\n"
        if block == .code {
            string = "\u{2028}"
        } else if block.list {
            if block == .done { next.block = .task }
            next[.ordinal] = current.ordinal + 1
        } else {
            next.block = .body
            next[.origin] = nil
        }
        var content = NSAttributedString(string: string, attributes: current)
        var replaceRange = r
        if block != .code && NSMaxRange(r) < NSMaxRange(p) {
            let tail = NSRange(location: NSMaxRange(r), length: NSMaxRange(p) - NSMaxRange(r))
            let copy = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: tail))
            copy.addAttributes([.block: next.block.rawValue, .ordinal: next.ordinal], range: copy.full)
            if !next.block.list { copy.removeAttribute(.origin, range: copy.full) }
            copy.insert(content, at: 0)
            content = copy
            replaceRange.length += tail.length
        }
        replace(replaceRange, with: content, select: NSRange(location: r.location + 1, length: 0),
                typing: next, action: "New Paragraph")
        view.scrollRangeToVisible(view.selection)
        return false
    }
}

#if os(macOS)
extension Editor: NSTextViewDelegate {
    func textDidChange(_ notification: Notification) { changed() }
    func textViewDidChangeSelection(_ notification: Notification) { sync() }
    func textViewDidChangeTypingAttributes(_ notification: Notification) { sync() }
    func textView(_ textView: NSTextView, shouldChangeTextIn range: NSRange, replacementString string: String?) -> Bool {
        shouldChange(range, string)
    }
}
#else
extension Editor: UITextViewDelegate {
    func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                  suggestedActions: [UIMenuElement]) -> UIMenu? {
        var actions = [UIMenuElement]()
        if let layout = textView.layoutManager as? PageLayout, let finding = layout.findings.first(where: {
            NSIntersectionRange(range, $0.range).length > 0 || NSLocationInRange(range.location, $0.range)
        }) {
            var fixes = finding.suggestions.map { choice in
                UIAction(title: choice.isEmpty ? "Delete" : choice) { [weak self] _ in self?.correct(finding, to: choice) }
            }
            fixes.append(UIAction(title: finding.ignoreTitle) { [weak self] _ in self?.ignore(finding) })
            actions.append(UIMenu(title: finding.category, children: [UIMenu(title: finding.message, options: .displayInline, children: fixes)]))
        }
        if range.length > 0 {
            var tools = [UIAction(title: "Link", image: UIImage(systemName: "link")) { [weak self] _ in self?.editLink() },
                         UIAction(title: "Bold", image: UIImage(systemName: "bold")) { [weak self] _ in self?.toggle(.bold) },
                         UIAction(title: "Italic", image: UIImage(systemName: "italic")) { [weak self] _ in self?.toggle(.italic) }]
            for block in [Block.body] + Block.headings {
                tools.append(UIAction(title: block.rawValue) { [weak self] _ in self?.setBlock(block) })
            }
            actions.append(UIMenu(title: "Format", children: tools))
        }
        return UIMenu(children: actions + suggestedActions)
    }
    func textViewDidChange(_ textView: UITextView) { changed() }
    func textViewDidChangeSelection(_ textView: UITextView) { sync() }
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        shouldChange(range, text)
    }
}
#endif
