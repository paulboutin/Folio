import Combine
import SwiftUI
import UniformTypeIdentifiers

final class FolioDocument: ReferenceFileDocument, @unchecked Sendable {
    static let readableContentTypes = [UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText)]
    private let lock = NSLock()
    private var source: String
    let objectWillChange = ObservableObjectPublisher()

    init(_ content: String = "") { source = content }
    required init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let string = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        source = string
    }

    var text: String { lock.withLock { source } }
    func edit(_ new: String) {
        guard new != text else { return }
        objectWillChange.send()
        lock.withLock { source = new }
    }

    func snapshot(contentType: UTType) throws -> String { text }
    func fileWrapper(snapshot: String, configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(snapshot.utf8))
    }
}

#if !SWIFT_PACKAGE
@main
struct FolioApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: { FolioDocument() }) { file in
            Workspace(document: file.document, url: file.fileURL)
                #if os(macOS)
                .frame(minWidth: 580, minHeight: 400)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 930, height: 810)
        #endif
        .commands {
            #if os(macOS)
            TextEditingCommands()
            #endif
            DocumentCommands()
        }
        #if os(macOS)
        Settings { Appearance() }
        #else
        DocumentGroupLaunchScene("Folio") {
            NewDocumentButton("New Document")
            NewDocumentButton("Explore Folio", for: FolioDocument.self) {
                FolioDocument(Self.example)
            }
        } background: {
            LinearGradient(colors: [Color.teal.opacity(0.32), Color.mint.opacity(0.10), Color.clear],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        #endif
    }

    static let example = """
    # Welcome to Folio

    This is an editable document. Select a few words and try **bold**, *italics*, or a [link](https://www.apple.com).

    ## Make it yours

    Tap the two A’s in the top toolbar to change the zoom, page color, and fonts. Your choices stay in Folio, and your file stays in Markdown.

    > A page can look different every day without changing a word.

    ## Try a checklist

    - [x] Open your first document
    - [ ] Tap a circle to check an item
    - [ ] Add a heading and find it in the outline

    """
}
#endif
