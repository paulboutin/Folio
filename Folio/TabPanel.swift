#if os(macOS)
import SwiftUI

struct TabPanel: View {
    let editor: Editor
    let accent: Color
    @ObservedObject private var directory = DocumentTabs.shared

    var body: some View {
        let tree = TabTree(directory.tabs)
        let rows = tree.rows(collapsed: directory.collapsed)
        let hiddenPath = tree.ancestors(of: editor.tabID).intersection(directory.collapsed)
        let currentTitle = directory.tabs.first { $0.id == editor.tabID }?.title
        let openFiles = Set(directory.tabs.compactMap(\.file))
        let linked = Set(directory.tabs.flatMap(\.links).map(\.file)).subtracting(openFiles)
        let duplicates = Dictionary(grouping: rows, by: \.title).filter { Set($0.value.compactMap(\.file)).count > 1 }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text("Tabs").font(.system(size: 15, weight: .semibold))
                Spacer()
                control("Open Document", "folder") {
                    if let window = editor.view?.window { directory.choose(in: window) }
                }
                control("New Tab", "plus") {
                    if let window = editor.view?.window { directory.newTab(in: window) }
                }
            }
            .padding(.leading, 18).padding(.trailing, 10).padding(.top, 13).padding(.bottom, 10)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(rows) { row in
                            if row.depth == 0 && row.id != rows.first?.id {
                                Divider().padding(.vertical, 6).padding(.horizontal, 9)
                            }
                            TabRow(row: row, active: row.id == .tab(editor.tabID), accent: accent,
                                   hiddenSelection: row.link == nil && row.tab.map(hiddenPath.contains) == true ? currentTitle : nil,
                                   expanded: row.tab.map { !directory.collapsed.contains($0) } ?? false,
                                   disambiguate: duplicates[row.title] != nil,
                                   select: { directory.select(row, editor: editor) },
                                   toggle: { if let id = row.tab { directory.toggle(id) } },
                                   close: { if let id = row.tab { directory.close(id) } })
                                .id(row.id)
                        }
                    }.padding(.horizontal, 9).padding(.bottom, 12)
                }
                .onChange(of: directory.focused, initial: true) { _, current in
                    guard current == editor.tabID else { return }
                    DispatchQueue.main.async { proxy.scrollTo(TabTree.Key.tab(editor.tabID)) }
                }
            }
            Divider().padding(.horizontal, 13)
            HStack(spacing: 15) {
                Label("\(directory.tabs.count) open", systemImage: "doc.text").foregroundStyle(.primary)
                if !linked.isEmpty {
                    Label("\(linked.count) linked", systemImage: "link")
                }
                Spacer()
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            .padding(.horizontal, 17).frame(height: 41)
        }
        .frame(width: 244)
        .background(.regularMaterial)
        .overlay(alignment: .trailing) { Divider() }
    }

    func control(_ name: String, _ symbol: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.borderless).foregroundStyle(.secondary).help(name).accessibilityLabel(name)
    }
}

private struct TabRow: View {
    let row: TabTree.Row
    let active: Bool
    let accent: Color
    let hiddenSelection: String?
    let expanded: Bool
    let disambiguate: Bool
    let select: () -> Void
    let toggle: () -> Void
    let close: () -> Void
    @State private var hovering = false

    var symbol: String {
        if row.isReference { return "arrow.turn.up.left" }
        if row.link != nil { return "link" }
        return active ? "doc.text.fill" : "doc.text"
    }

    var action: String {
        if row.tab == nil { return "Open linked document" }
        return row.isReference ? "Go to open tab" : "Show tab"
    }

    var body: some View {
        let indent = CGFloat(min(row.depth, 5)) * 15
        HStack(spacing: 0) {
            if row.depth > 0 {
                Color.clear.frame(width: indent)
                    .overlay(alignment: .trailing) {
                        Rectangle().fill(.quaternary).frame(width: 1).padding(.trailing, 2)
                    }
            }
            if row.linkCount > 0 {
                Button(action: toggle) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 22, height: 29).contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel((expanded ? "Collapse " : "Expand ") + row.title)
                    .help(expanded ? "Hide linked documents" : "Show linked documents")
            } else { Color.clear.frame(width: 22, height: 1) }
            Button(action: select) {
                HStack(spacing: 8) {
                    Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(active ? accent : row.tab == nil ? Color.secondary : Color.primary.opacity(0.75))
                        .frame(width: 16)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title).font(.system(size: 13, weight: active ? .semibold : row.link == nil ? .medium : .regular))
                            .foregroundStyle(row.tab == nil ? .secondary : .primary)
                            .lineLimit(1).truncationMode(.middle)
                        if disambiguate, let file = row.file {
                            Text(file.deletingLastPathComponent().lastPathComponent).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                        if let hiddenSelection {
                            Label(hiddenSelection, systemImage: "doc.text.fill")
                                .font(.caption).foregroundStyle(accent).lineLimit(1).truncationMode(.middle)
                        }
                    }.padding(.vertical, 6)
                    Spacer(minLength: 0)
                    if row.tab == nil && hovering {
                        Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity, minHeight: 34, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(row.title)
            .accessibilityValue(hiddenSelection.map { "Contains current tab, \($0)" } ?? (active ? "Current tab" : action))
            .accessibilityAddTraits(active ? .isSelected : [])
            .help(action + "\n" + (row.file?.path ?? row.title))
            if row.link == nil {
                ZStack {
                    if !hovering && row.linkCount > 0 {
                        Text("\(row.linkCount)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Button(action: close) {
                        Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                            .frame(width: 19, height: 21).contentShape(Rectangle())
                    }.buttonStyle(.borderless).help("Close Tab").accessibilityLabel("Close " + row.title)
                        .opacity(hovering ? 1 : 0).allowsHitTesting(hovering)
                }.frame(width: 20)
            }
        }
        .padding(.trailing, 7)
        .background(active ? accent.opacity(0.18) : Color.primary.opacity(hovering ? 0.065 : 0),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu {
            Button(action, action: select)
            if row.link == nil { Button("Close Tab", action: close) }
            if let url = row.file {
                Divider()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
        }
    }
}
#endif
