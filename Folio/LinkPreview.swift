#if os(macOS)
import SwiftUI
import WebKit
import QuickLookThumbnailing

/// A preview owns one short-lived load. Leaving the link cancels both navigation
/// and pending work. Never hand document content or a local file URL to WebKit.
@MainActor
final class LinkPreview: NSObject, ObservableObject, WKNavigationDelegate {
    @Published private(set) var image: NSImage?
    @Published private(set) var message: String?
    private var web: WKWebView?
    private var task: Task<Void, Never>?
    private static let cache = NSCache<NSURL, NSImage>()
    private static let size = CGSize(width: 600, height: 338)

    func load(_ destination: LinkDestination, from editor: Editor) {
        switch destination {
        case .markdown(let url, let fragment):
            let style = editor.typography
            if let page = editor.view, editor.fileURL?.standardizedFileURL == url {
                render(page.store, style: style, fragment: fragment)
                return
            }
            task = Task { [weak self] in
                let result = await Task.detached(priority: .userInitiated) { () -> String? in
                    guard let info = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                          info.isRegularFile == true, (info.fileSize ?? 0) <= 4_000_000 else { return nil }
                    return try? String(contentsOf: url, encoding: .utf8)
                }.value
                guard let self, !Task.isCancelled else { return }
                guard let result else { message = "Document preview unavailable"; return }
                let text = Manuscript(result).content
                render(text, style: style, fragment: fragment, file: url)
            }
        case .document(let url):
            task = Task { [weak self] in
                let request = QLThumbnailGenerator.Request(fileAt: url, size: Self.size, scale: 2, representationTypes: .thumbnail)
                let result = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
                guard let self, !Task.isCancelled else { return }
                if let result { image = result.nsImage } else { message = "Document preview unavailable" }
            }
        case .web(let url):
            guard UserDefaults.standard.object(forKey: "folioWebPreviews") as? Bool != false else {
                message = "Web previews are off"
                return
            }
            if let cached = Self.cache.object(forKey: url as NSURL) { image = cached; return }
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            config.defaultWebpagePreferences.allowsContentJavaScript = false
            config.mediaTypesRequiringUserActionForPlayback = .all
            let browser = WKWebView(frame: CGRect(x: 0, y: 0, width: 864, height: 486), configuration: config)
            web = browser
            browser.navigationDelegate = self
            browser.load(URLRequest(url: url, timeoutInterval: 10))
            task = Task { [weak self] in
                try? await Task.sleep(for: .seconds(12))
                guard !Task.isCancelled else { return }
                self?.failed()
            }
        case .mail: message = "Email address"
        case .unsupported: message = "Preview unavailable"
        }
    }

    private func render(_ input: NSAttributedString, style: Typography, fragment: String?, file: URL? = nil) {
        guard input.length > 0 else { message = "Empty document"; return }
        let start = input.headingLocation(fragment) ?? 0
        let slice = (input.string as NSString).rangeOfComposedCharacterSequences(for:
            NSRange(location: start, length: min(3500, input.length - start)))
        guard slice.length > 0 else { message = "Empty document"; return }
        let text = NSTextStorage(attributedString: input.attributedSubstring(from: slice))
        if let file { Picture.attach(in: text, file: file) }
        let preview = Typography(prefs: style.prefs, dark: style.dark)
        preview.apply(text)
        let layout = PageLayout()
        layout.accent = style.accent
        text.addLayoutManager(layout)
        let container = NSTextContainer(size: CGSize(width: Self.size.width - 60, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        let snapshot = NSImage(size: Self.size)
        snapshot.lockFocusFlipped(true)
        preview.paper.setFill()
        NSRect(origin: .zero, size: Self.size).fill()
        let glyphs = layout.glyphRange(forBoundingRect: CGRect(origin: .zero, size: Self.size), in: container)
        let top = CGPoint(x: 30, y: 24)
        layout.drawBackground(forGlyphRange: glyphs, at: top)
        layout.drawGlyphs(forGlyphRange: glyphs, at: top)
        snapshot.unlockFocus()
        image = snapshot
    }

    func cancel() {
        task?.cancel()
        task = nil
        web?.navigationDelegate = nil
        web?.stopLoading()
        web = nil
    }

    private func failed() {
        message = "Web preview unavailable"
        cancel()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url, !navigationAction.shouldPerformDownload,
              case .web = LinkDestination(url.absoluteString, relativeTo: nil) else { return .cancel }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let config = WKSnapshotConfiguration()
        config.snapshotWidth = 648
        webView.takeSnapshot(with: config) { [weak self, weak webView] picture, _ in
            guard let self, let webView, self.web === webView else { return }
            guard let picture else { self.failed(); return }
            self.image = picture
            if let url = webView.url {
                Self.cache.countLimit = 16
                Self.cache.setObject(picture, forKey: url as NSURL)
            }
            self.cancel()
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed() }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failed() }
}

struct LinkCard: View {
    @ObservedObject var preview: LinkPreview
    let raw: String
    let destination: LinkDestination
    let open: () -> Void
    let edit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.primary.opacity(0.045)
                if let image = preview.image {
                    Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
                        .accessibilityLabel("Preview of \(raw)")
                } else if let message = preview.message {
                    VStack(spacing: 7) {
                        Image(systemName: "link").font(.title2)
                        Text(message).font(.callout)
                    }.foregroundStyle(.secondary)
                } else {
                    ProgressView().controlSize(.small).accessibilityLabel("Loading preview")
                }
            }
            .frame(width: 320, height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.10)))
            HStack(spacing: 4) {
                Text(raw).font(.system(size: 12)).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).help(raw)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 5)
                action(destination.openTitle, "arrow.up.right.square", open).disabled(destination == .unsupported)
                action("Edit Link", "pencil", edit)
            }.frame(height: 42)
        }.frame(width: 320).padding(.horizontal, 9).padding(.top, 9).padding(.bottom, 1)
    }

    private func action(_ label: String, _ symbol: String, _ handler: @escaping () -> Void) -> some View {
        Button(action: handler) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                .frame(width: 29, height: 28).contentShape(Rectangle())
        }.buttonStyle(.borderless).accessibilityLabel(label).help(label)
    }
}
#endif
