import SwiftUI

struct Appearance: View {
    var editor: Editor? = nil
    @AppStorage("typography") private var stored = ""
    @AppStorage("folioWebPreviews") private var webPreviews = true
    @AppStorage("folioSpell") private var spelling = true
    @AppStorage("folioGrammar") private var grammar = true
    @Environment(\.colorScheme) private var scheme
    private var prefs: Preferences { Preferences(rawValue: stored) ?? Preferences() }
    private func bind<T>(_ path: WritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { prefs[keyPath: path] }, set: { choice in
            var next = prefs
            next[keyPath: path] = choice
            stored = next.rawValue
        })
    }

    var body: some View {
        let style = Typography(prefs: prefs, dark: scheme == .dark)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("Appearance").font(.title2.bold())
                    #if os(iOS)
                    if let editor {
                        Spacer()
                        ZoomMenu(editor: editor)
                            .menuIndicator(.visible)
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                    #endif
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("The quiet hours").font(Font(prefs.display.font(size: prefs.size * 1.43, bold: true)))
                    Text("Early light spills across the desk.\nA new page waits.").font(Font(prefs.body.font(size: prefs.size)))
                        .lineSpacing((prefs.spacing - 1) * prefs.size)
                }
                .foregroundStyle(Color(style.ink)).padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(style.paper), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(.primary.opacity(0.10)))
                HStack {
                    ForEach(Theme.allCases, id: \.self) { theme in
                        let selected = prefs.theme == theme
                        let swatch = theme == .automatic && scheme == .dark ? Theme.night : theme
                        Button {
                            bind(\.theme).wrappedValue = theme
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    Circle().fill(Color(Ink(hex: swatch.colors.paper)))
                                    if theme == .automatic {
                                        Image(systemName: "circle.lefthalf.filled").font(.title3)
                                    } else {
                                        Text("Aa").font(.system(size: 17, weight: .medium, design: .serif))
                                    }
                                }
                                .foregroundStyle(Color(Ink(hex: swatch.colors.text)))
                                .frame(width: 39, height: 39)
                                .overlay(Circle().stroke(.primary.opacity(0.14)))
                                .overlay(Circle().stroke(selected ? Color.accentColor : .clear, lineWidth: 2.5).padding(-3))
                                Text(theme.rawValue).font(.caption).foregroundStyle(selected ? .primary : .secondary)
                            }.frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                Divider()
                face("Display font", bind(\.display))
                face("Body font", bind(\.body))
                Stepper(value: bind(\.size), in: 13...30) {
                    HStack { Text("Text size"); Spacer(); Text("\(Int(prefs.size)) pt").monospacedDigit().foregroundStyle(.secondary) }
                }
                LabeledContent("Line spacing") {
                    Slider(value: bind(\.spacing), in: 1...1.65, step: 0.05).frame(maxWidth: 156).accessibilityLabel("Line spacing")
                }
                #if os(macOS)
                LabeledContent("Page width") {
                    Slider(value: bind(\.width), in: 480...980, step: 20).frame(maxWidth: 156).accessibilityLabel("Page width")
                }
                #endif
                Toggle("Show word count", isOn: bind(\.counts)).toggleStyle(.switch)
                #if os(macOS)
                VStack(alignment: .leading, spacing: 5) {
                    Toggle("Web previews on hover", isOn: $webPreviews).toggleStyle(.switch)
                    Text("Hovering over a web link loads the site in a private session.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                #endif
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Proofreading").font(.headline)
                    Toggle(isOn: $spelling) { HStack { Circle().fill(.red).frame(width: 8, height: 8); Text("Spelling") } }
                    Toggle(isOn: $grammar) { HStack { Circle().fill(.blue).frame(width: 8, height: 8); Text("Grammar") } }
                    Text("Folio checks US English on this device.").font(.caption).foregroundStyle(.secondary)
                }.toggleStyle(.switch)
                Divider()
                HStack {
                    Text("Applies to all documents").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset") { stored = ""; spelling = true; grammar = true; webPreviews = true }.buttonStyle(.borderless)
                }
            }.padding(22)
        }
        #if os(macOS)
        .frame(width: 362, height: 585)
        #endif
    }

    func face(_ label: String, _ choice: Binding<Face>) -> some View {
        HStack {
            Text(label)
            Spacer()
            Picker(label, selection: choice) {
                ForEach(Face.allCases, id: \.self) { f in
                    Text(f.rawValue).font(Font(f.font(size: 15))).tag(f)
                }
            }.labelsHidden().pickerStyle(.menu).fixedSize()
        }
    }
}
