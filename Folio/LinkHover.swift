#if os(macOS)
import SwiftUI

@MainActor
final class LinkHover: NSObject, NSPopoverDelegate {
    private weak var page: WritingView?
    private var job: Task<Void, Never>?
    private var hit: LinkHit?
    private var current: LinkPreview?
    private var pinned = false
    private let popover = NSPopover()
    var visible: Bool { popover.isShown }

    init(_ page: WritingView) {
        self.page = page
        super.init()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        if let clip = page.enclosingScrollView?.contentView {
            NotificationCenter.default.addObserver(self, selector: #selector(dismiss),
                name: NSView.boundsDidChangeNotification, object: clip)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(dismiss),
            name: NSApplication.didResignActiveNotification, object: nil)
    }

    func moved(to point: CGPoint) {
        guard !pinned else { return }
        guard let page, (page.window?.isKeyWindow == true || visible), page.selection.length == 0,
              !page.hasMarkedText(), NSEvent.pressedMouseButtons == 0 else { dismiss(); return }
        let next = page.linkHit(at: point)
        if next != nil { NSCursor.pointingHand.set() }
        else if hit != nil { NSCursor.iBeam.set() }
        guard next != hit else { return }
        if next == nil && visible { return } // the pointer may be moving onto the card
        dismiss()
        guard let next else { return }
        hit = next
        job = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled, let self, let page = self.page, let window = page.window, window.isKeyWindow,
                  let editor = page.owner, !editor.showLink, page.selection.length == 0,
                  page.linkHit(at: page.convert(window.mouseLocationOutsideOfEventStream, from: nil)) == next
            else { if !Task.isCancelled { self?.dismiss() }; return }
            self.show(next, in: page, editor: editor)
        }
    }

    func show(_ link: LinkHit, in page: WritingView, editor: Editor, pinned: Bool = false) {
        self.pinned = pinned
        self.hit = link
        let destination = LinkDestination(link.url, relativeTo: editor.fileURL)
        let preview = LinkPreview()
        current = preview
        let card = LinkCard(preview: preview, raw: link.url, destination: destination) { [weak self, weak page] in
            self?.dismiss()
            page?.openDestination(destination)
        } edit: { [weak self, weak editor] in
            self?.dismiss()
            editor?.editLink(at: link.range)
        }
        let host = NSHostingController(rootView: card)
        popover.contentViewController = host
        popover.contentSize = NSSize(width: 338, height: 232)
        popover.show(relativeTo: link.anchor, of: page, preferredEdge: .maxY)
        guard visible else { dismiss(); return }
        preview.load(destination, from: editor)

        if pinned { return }
        // Include the popover arrow and allow a short crossing between windows.
        job = Task { [weak self] in
            var outside = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled, let self, let page = self.page, let window = page.window,
                      let cardWindow = self.popover.contentViewController?.view.window else { return }
                let anchor = window.convertToScreen(page.convert(link.anchor, to: nil))
                let mouse = window.convertPoint(toScreen: window.mouseLocationOutsideOfEventStream)
                let inside = anchor.insetBy(dx: -4, dy: -7).contains(mouse) ||
                    cardWindow.frame.insetBy(dx: -3, dy: -5).contains(mouse)
                outside = inside ? 0 : outside + 1
                if outside >= 3 || !window.isVisible || page.selection.length > 0 {
                    self.dismiss()
                    return
                }
            }
        }
    }

    @objc func dismiss() {
        clear()
        if visible { popover.close() }
    }

    func popoverDidClose(_ notification: Notification) {
        clear()
        popover.contentViewController = nil
    }

    private func clear() {
        job?.cancel()
        job = nil
        current?.cancel()
        current = nil
        hit = nil
        pinned = false
    }
}
#endif
