import SwiftUI
import UniformTypeIdentifiers

struct ImageEdit: Identifiable {
    let id = UUID()
    var picture: Picture
    var preview: NativeImage?
    var data: Data?
    let range: NSRange
    let editing: Bool
}

struct ImagePanel: View {
    @ObservedObject var editor: Editor
    @State var edit: ImageEdit
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(edit.editing ? "Format Image" : "Insert Image").font(.title2.bold())
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(.secondary.opacity(0.09))
                if let preview = edit.preview {
                    GeometryReader { geo in
                        let width = geo.size.width * CGFloat(edit.picture.width) / 100
                        #if os(macOS)
                        let image = Image(nsImage: preview)
                        #else
                        let image = Image(uiImage: preview)
                        #endif
                        image.resizable().interpolation(.high).scaledToFit().frame(width: width, height: geo.size.height)
                            .frame(maxWidth: .infinity, alignment: edit.picture.alignment == .left ? .leading :
                                    edit.picture.alignment == .right ? .trailing : .center)
                    }.padding(10)
                } else { Label("Image unavailable", systemImage: "photo").foregroundStyle(.secondary) }
            }.frame(height: 165)
            if !edit.picture.inline {
                HStack {
                    Text("Width")
                    Slider(value: Binding(get: { Double(edit.picture.width) },
                                          set: { edit.picture.width = Int($0) }), in: 5...100, step: 5)
                    Text("\(edit.picture.width)%").monospacedDigit().frame(width: 55, alignment: .trailing)
                }
                Picker("Alignment", selection: $edit.picture.alignment) {
                    ForEach(AlignmentChoice.allCases, id: \.self) { choice in
                        Label(choice.rawValue, systemImage: "text.align" + choice.rawValue.lowercased()).tag(choice)
                    }
                }.pickerStyle(.segmented)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Alt text").font(.headline)
                TextField("Describe this image", text: $edit.picture.alt).textFieldStyle(.roundedBorder)
            }
            if let problem { Text(problem).foregroundStyle(.red) }
            else if edit.data != nil { Text("A copy will be saved in the images folder beside this document.").font(.caption).foregroundStyle(.secondary) }
            HStack {
                if edit.editing {
                    Button("Remove", role: .destructive) { editor.removeImage(edit); dismiss() }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(edit.editing ? "Apply" : "Insert") {
                    do { try editor.saveImage(edit); dismiss() }
                    catch { problem = error.localizedDescription }
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(24)
        #if os(macOS)
        .frame(width: 420)
        #else
        .presentationDetents([.large])
        #endif
    }
}
