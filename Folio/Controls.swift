import SwiftUI

struct DocumentCommands: Commands {
    @FocusedObject private var editor: Editor?
    @AppStorage("showTabPanel") private var showTabPanel = true
    @AppStorage("folioSpell") private var spelling = true
    @AppStorage("folioGrammar") private var grammar = true

    var body: some Commands {
        CommandGroup(after: .textEditing) {
            Menu("Folio Proofreading") {
                Toggle("Check Spelling", isOn: $spelling)
                Toggle("Check Grammar", isOn: $grammar)
            }
        }
        CommandGroup(replacing: .printItem) {
            Button("Print…") { editor?.printDocument() }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(editor == nil)
        }
        CommandGroup(after: .toolbar) {
            #if os(macOS)
            Button(showTabPanel ? "Hide Tab Panel" : "Show Tab Panel") { showTabPanel.toggle() }
                .keyboardShortcut("s", modifiers: [.control, .command])
            #endif
            Divider()
            Button("Zoom In") {
                if let editor, let next = editor.zoom.next { editor.zoom = next }
            }
            .keyboardShortcut("+", modifiers: .control)
            .disabled(editor?.zoom.next == nil)
            Button("Zoom Out") {
                if let editor, let previous = editor.zoom.previous { editor.zoom = previous }
            }
            .keyboardShortcut("-", modifiers: .control)
            .disabled(editor?.zoom.previous == nil)
            Button("Actual Size (100%)") { editor?.zoom = .actual }
                .keyboardShortcut("0", modifiers: .control)
                .disabled(editor == nil)
            Menu("Zoom (\(editor?.zoom.label ?? "100%"))") {
                if let editor { ZoomLevels(editor: editor) }
            }
            .disabled(editor == nil)
        }
    }
}

private struct ZoomLevels: View {
    @ObservedObject var editor: Editor

    var body: some View {
        Picker("Zoom", selection: $editor.zoom) {
            ForEach(DocumentZoom.allCases, id: \.self) { level in
                Text(level.label).tag(level)
            }
        }.pickerStyle(.inline).labelsHidden()
    }
}

struct ZoomMenu: View {
    @ObservedObject var editor: Editor

    var body: some View {
        Menu {
            ZoomLevels(editor: editor)
        } label: {
            Text(editor.zoom.label).monospacedDigit()
        }
        .accessibilityLabel("Document zoom")
        .accessibilityValue(editor.zoom.label)
        .help("Document zoom")
    }
}

private extension ToolbarContent {
    @ToolbarContentBuilder
    var unframed: some ToolbarContent {
        if #available(macOS 26, iOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}

private extension View {
    var toolbarControl: some View {
        self.labelStyle(.iconOnly).tint(.primary).opacity(0.68)
    }
}

struct Workspace: View {
    @StateObject private var editor: Editor
    let url: URL?
    @AppStorage("typography") private var stored = ""
    @Environment(\.colorScheme) private var scheme
    @AppStorage("showTabPanel") private var showTabPanel = true
    @AppStorage("folioSpell") private var spelling = true
    @AppStorage("folioGrammar") private var grammar = true
    @State private var showingStyle = false
    @State private var showingOutline = false
    @ScaledMetric(relativeTo: .body) private var scale = 1.0

    init(document: FolioDocument, url: URL?) {
        _editor = StateObject(wrappedValue: Editor(document: document, fileURL: url))
        self.url = url
    }

    var body: some View {
        let prefs = Preferences(rawValue: stored) ?? Preferences()
        let style = Typography(prefs: prefs, dark: scheme == .dark, scale: scale, zoom: editor.zoom)
        HStack(spacing: 0) {
            #if os(macOS)
            if showTabPanel {
                TabPanel(editor: editor, accent: Color(style.accent))
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
            #endif
            documentArea(style, prefs: prefs)
        }
        #if os(macOS)
        .animation(.easeInOut(duration: 0.18), value: showTabPanel)
        .onChange(of: showTabPanel, initial: true) { _, visible in editor.tabBar.panelVisible = visible }
        #endif
        .focusedSceneObject(editor)
        .onChange(of: url, initial: true) { _, file in editor.fileURL = file }
        .onChange(of: [spelling, grammar], initial: true) { _, _ in
            editor.checkSpelling = spelling
            editor.checkGrammar = grammar
            editor.updateProofreading()
        }
        .background(Color(style.paper).ignoresSafeArea())
        .tint(Color(style.accent))
        .preferredColorScheme(prefs.theme == .automatic ? nil : (prefs.theme == .night ? .dark : .light))
        .toolbar {
            #if os(macOS)
            ToolbarItem(placement: .navigation) {
                Button { showTabPanel.toggle() } label: {
                    Label(showTabPanel ? "Hide Tab Panel" : "Show Tab Panel",
                          systemImage: showTabPanel ? "rectangle.leftthird.inset.filled" : "sidebar.left")
                }
                .toolbarControl
                .help(showTabPanel ? "Hide Tab Panel" : "Show Tab Panel")
            }
            .unframed
            #endif
            ToolbarItemGroup(placement: .primaryAction) {
                #if os(macOS)
                ZoomMenu(editor: editor).toolbarControl
                #else
                Button { editor.view?.undoManager?.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                    .toolbarControl
                    .contextMenu {
                        Button("Undo") { editor.view?.undoManager?.undo() }
                        Button("Redo") { editor.view?.undoManager?.redo() }
                    }
                #endif
                Button { showingOutline.toggle() } label: { Label("Outline", systemImage: "list.bullet.indent") }
                    .toolbarControl
                    .help("Document outline")
                    .popover(isPresented: $showingOutline) { outline }
                Button { showingStyle.toggle() } label: { Label("Appearance", systemImage: "textformat.size") }
                    .toolbarControl
                    .help("Appearance")
                    .popover(isPresented: $showingStyle) {
                        Appearance(editor: editor)
                            .preferredColorScheme(prefs.theme == .automatic ? nil : (prefs.theme == .night ? .dark : .light))
                            #if os(iOS)
                            .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
                            #endif
                    }
                Button { editor.printDocument() } label: { Label("Print", systemImage: "printer") }
                    .toolbarControl
                    .help("Print… (⌘P)")
                #if os(macOS)
                if let url { ShareLink(item: url).toolbarControl }
                #endif
            }
            .unframed
        }
        .fileImporter(isPresented: $editor.importingImage, allowedContentTypes: [.image]) { result in
            do { try editor.importImage(result.get()) }
            catch { editor.imageError = error.localizedDescription }
        }
        .sheet(item: $editor.imageEdit) { edit in ImagePanel(editor: editor, edit: edit) }
        .alert("Couldn’t Insert Image", isPresented: Binding(get: { editor.imageError != nil },
                                                         set: { if !$0 { editor.imageError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(editor.imageError ?? "") }
        .sheet(isPresented: $editor.showLink) { LinkPanel(editor: editor) }
        #if os(iOS)
        .alert("Couldn’t Print", isPresented: Binding(
            get: { editor.printError != nil },
            set: { if !$0 { editor.printError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(editor.printError ?? "") }
        #endif
    }

    #if os(macOS)
    private var formatBar: some View {
        FormatBar(editor: editor)
            .padding(.horizontal, 9).padding(.vertical, 6)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().stroke(.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.09), radius: 9, y: 3)
    }
    #endif

    private func documentArea(_ style: Typography, prefs: Preferences) -> some View {
        VStack(spacing: 0) {
            Canvas(editor: editor, style: style).frame(maxWidth: style.pageWidth)
            #if os(macOS)
            ViewThatFits(in: .horizontal) {
                if prefs.counts {
                    HStack(spacing: 8) {
                        let label = Text(wordCount).font(.callout.monospacedDigit())
                            .foregroundStyle(Color(style.ink).opacity(0.55)).fixedSize()
                        label
                        Spacer(minLength: 0)
                        formatBar
                        Spacer(minLength: 0)
                        label.hidden()
                    }.padding(.horizontal, 18)
                }
                formatBar
            }.padding(.top, 8).padding(.bottom, 18)
            #else
            HStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    FormatBar(editor: editor).padding(.horizontal, 6)
                }
                Button { editor.view?.resignFirstResponder() } label: {
                    Image(systemName: "keyboard.chevron.compact.down").frame(width: 44, height: 44)
                }.accessibilityLabel("Dismiss keyboard")
            }
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().stroke(.primary.opacity(0.07)))
            .padding(.horizontal, 10).padding(.vertical, 6)
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var wordCount: String { editor.words == 1 ? "1 word" : "\(editor.words.formatted()) words" }

    var outline: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Outline").font(.headline)
                Spacer()
                if (Preferences(rawValue: stored) ?? Preferences()).counts {
                    Text(wordCount).font(.caption).foregroundStyle(.secondary)
                }
            }
            Divider()
            if editor.outline.isEmpty {
                Text("Use a title or heading to add it to the outline.").foregroundStyle(.secondary)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(editor.outline) { item in
                            Button {
                                showingOutline = false
                                editor.jump(item.id)
                            } label: {
                                Text(item.title).lineLimit(2).multilineTextAlignment(.leading)
                                    .fontWeight(item.level == 1 ? .bold : .regular)
                                    .padding(.leading, CGFloat(item.level - 1) * 12)
                                    .padding(.vertical, 7)
                                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(maxHeight: 340)
            }
        }
        .padding(18)
        .frame(width: 290)
        #if os(iOS)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        #endif
    }
}

struct FormatBar: View {
    @ObservedObject var editor: Editor
    #if os(macOS)
    let side: CGFloat = 34
    #else
    let side: CGFloat = 44
    #endif

    var body: some View {
        HStack(spacing: 1) {
            Menu {
                ForEach([Block.body] + Block.headings, id: \.self) { b in
                    Button { editor.setBlock(b) } label: {
                        if b == editor.kind { Label(b.rawValue, systemImage: "checkmark") }
                        else { Text(b.rawValue) }
                    }
                }
                Divider()
                ForEach([Block.bullet, .ordered, .task, .quote, .code], id: \.self) { b in
                    Button(b.rawValue) { editor.setBlock(b) }
                }
                if editor.kind == .task || editor.kind == .done {
                    Button(editor.kind == .task ? "Mark Complete" : "Mark Incomplete") {
                        editor.setBlock(editor.kind == .task ? .done : .task)
                    }
                }
            } label: {
                HStack(spacing: 7) {
                    #if os(macOS)
                    Text(editor.kind.rawValue).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    #else
                    Text("Aa").font(.system(size: 18, weight: .semibold))
                    #endif
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }.frame(minWidth: side * 1.65, minHeight: side)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Paragraph style")
            divider
            tool("Bold", "bold", editor.marks.contains(.bold)) { editor.toggle(.bold) }.keyboardShortcut("b")
            tool("Italic", "italic", editor.marks.contains(.italic)) { editor.toggle(.italic) }.keyboardShortcut("i")
            tool("Strikethrough", "strikethrough", editor.marks.contains(.strike)) { editor.toggle(.strike) }
            tool("Inline code", "chevron.left.forwardslash.chevron.right", editor.marks.contains(.code)) { editor.toggle(.code) }
            divider
            tool("Bullets", "list.bullet", editor.kind == .bullet) { toggle(.bullet) }
            tool("Numbering", "list.number", editor.kind == .ordered) { toggle(.ordered) }
            tool("Checklist", "checklist", [.task, .done].contains(editor.kind)) { toggle(.task) }
            tool("Quote", "text.quote", editor.kind == .quote) { toggle(.quote) }
            divider
            tool("Insert Image", "photo", false) { editor.pickImage() }
            tool("Link", "link", editor.linked) { editor.editLink() }.keyboardShortcut("k")
        }
        .buttonStyle(.plain)
    }

    private func toggle(_ block: Block) {
        editor.setBlock(editor.kind == block || (block == .task && editor.kind == .done) ? .body : block)
    }

    var divider: some View { Divider().frame(height: 18).padding(.horizontal, 5) }

    func tool(_ name: String, _ icon: String, _ active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: side * 0.42, weight: .medium))
                .foregroundStyle(active ? Color.accentColor : Color.primary)
                .frame(width: side, height: side)
                .background(active ? Color.accentColor.opacity(0.13) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 9))
                .contentShape(Rectangle())
        }.accessibilityLabel(name).accessibilityAddTraits(active ? .isSelected : []).help(name)
    }
}

struct LinkPanel: View {
    @ObservedObject var editor: Editor
    @Environment(\.openURL) private var openURL
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Link").font(.title2.bold())
            TextField("Display text", text: $editor.linkTitle)
            TextField("URL", text: $editor.url)
                #if os(iOS)
                .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                #endif
            HStack {
                if editor.editingLink {
                    Button("Remove", role: .destructive) { editor.saveLink(remove: true) }
                }
                if let url = URL(string: editor.url), ["https","http","mailto"].contains(url.scheme?.lowercased()) {
                    Button("Open") { openURL(url) }
                }
                Spacer()
                Button("Cancel") { editor.showLink = false }.keyboardShortcut(.cancelAction)
                Button("Apply") { editor.saveLink() }.keyboardShortcut(.defaultAction)
                    .disabled(editor.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24).textFieldStyle(.roundedBorder)
        #if os(macOS)
        .frame(width: 390)
        #else
        .presentationDetents([.medium])
        #endif
    }
}
