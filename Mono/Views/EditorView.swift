import SwiftUI

struct EditorView: View {
    @State private var model: EditorModel
    @State private var tab = Tab.look
    @Environment(\.dismiss) private var dismiss

    enum Tab: String, CaseIterable { case look = "Look", adjust = "Adjust", frame = "Frame" }

    init(source: EditSource) {
        _model = State(initialValue: EditorModel(source: source))
    }

    var body: some View {
        VStack(spacing: 14) {
            header
            previewArea
            Picker("Section", selection: $tab) {
                ForEach(Tab.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            Group {
                switch tab {
                case .look: lookTab
                case .adjust: adjustTab
                case .frame: frameTab
                }
            }
            .frame(height: 170)
        }
        .padding(.vertical, 8)
        .background(Color.monoBackground.ignoresSafeArea())
        .disabled(model.isSaving)
        .overlay { if model.isSaving { savingOverlay } }
        .overlay(alignment: .top) { if model.message == .saved { savedToast } }
        .task { await model.prepare() }
        .alert("Mono can't save to Photos", isPresented: binding(for: .denied)) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow Mono to add photos in Settings. Your edit is still here.")
        }
        .alert(failedText ?? "", isPresented: Binding(get: { failedText != nil }, set: { if !$0 { model.message = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    private var failedText: String? {
        if case let .failed(text) = model.message { return text }
        return nil
    }

    private func binding(for message: EditorMessage) -> Binding<Bool> {
        Binding(get: { model.message == message }, set: { if !$0 { model.message = nil } })
    }

    // MARK: Header & preview

    private var header: some View {
        HStack {
            Button { dismiss() } label: { Image(systemName: "xmark").font(.title3) }
                .accessibilityLabel("Close editor")
            Spacer()
            Button("Save") { Task { await model.save() } }
                .font(.headline)
                .disabled(model.preview == nil)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 20)
    }

    private var previewArea: some View {
        ZStack {
            if let preview = model.preview {
                Image(decorative: preview, scale: 1).resizable().scaledToFit()
            } else if model.unreadable {
                Text("Mono can't open this photo.").foregroundStyle(.white.opacity(0.7))
            } else {
                ProgressView().tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 12)
    }

    private var savingOverlay: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            ProgressView("Saving…").tint(.white).foregroundStyle(.white)
                .padding(24).background(Color.monoSurface, in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var savedToast: some View {
        Text("Saved to Photos")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Color.monoSurface, in: Capsule())
            .foregroundStyle(.white)
            .padding(.top, 56)
            .task {
                try? await Task.sleep(for: .seconds(1.2))
                if model.message == .saved { model.message = nil }
            }
    }

    // MARK: Tabs

    private func chip(_ title: String, selected: Bool, caption: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Color.white : Color.monoSurface))
                    .foregroundStyle(selected ? Color.black : Color.white)
                Text(caption ?? " ").font(.caption2).foregroundStyle(.yellow)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var lookTab: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Presets.all) { preset in
                    chip(preset.name, selected: model.edit.presetID == preset.id,
                         caption: model.suggestion?.presetID == preset.id ? "Suggested" : nil) {
                        model.edit.presetID = preset.id
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    private var adjustTab: some View {
        ScrollView {
            VStack(spacing: 10) {
                if model.edit.aspect != .original {
                    Picker("Crop", selection: Binding(get: { model.cropMode }, set: { model.setCropMode($0) })) {
                        Text("Auto crop").tag(CropMode.auto)
                        Text("Center").tag(CropMode.center)
                    }
                    .pickerStyle(.segmented)
                }
                slider("Exposure", \.exposure, -2...2)
                slider("Contrast", \.contrast, -1...1)
                slider("Fade", \.fade, 0...1)
                slider("Temperature", \.temperature, -1...1)
                slider("Tint", \.tint, -1...1)
                slider("Vignette", \.vignette, 0...1)
                slider("Grain", \.grain, 0...1)
            }
            .padding(.horizontal)
        }
    }

    private func slider(_ title: String, _ key: WritableKeyPath<Adjustments, Double>, _ range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title).font(.caption).frame(width: 84, alignment: .leading)
            Slider(value: Binding(get: { model.edit.user[keyPath: key] }, set: { model.edit.user[keyPath: key] = $0 }), in: range)
                .accessibilityLabel(title)
            Button { model.edit.user[keyPath: key] = 0 } label: { Image(systemName: "arrow.counterclockwise") }
                .font(.caption)
                .disabled(model.edit.user[keyPath: key] == 0)
                .accessibilityLabel("Reset \(title)")
        }
        .foregroundStyle(.white)
    }

    private var frameTab: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(FrameStyle.allCases, id: \.self) { style in
                        chip(style.label, selected: model.edit.frame == style,
                             caption: model.suggestion?.frame == style ? "Suggested" : nil) {
                            model.edit.frame = style
                        }
                    }
                }
                .padding(.horizontal)
            }
            HStack {
                Toggle("Date stamp", isOn: Binding(
                    get: { model.edit.dateStamp != nil },
                    set: { model.edit.dateStamp = $0 ? .yymmdd : nil }))
                    .fixedSize()
                Spacer()
                if model.edit.dateStamp != nil {
                    Picker("Format", selection: Binding(
                        get: { model.edit.dateStamp ?? .yymmdd }, set: { model.edit.dateStamp = $0 })) {
                        Text("'YY MM DD").tag(DateStampFormat.yymmdd)
                        Text("DD.MM.YYYY").tag(DateStampFormat.ddmmyyyy)
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal)
        }
    }
}
