import SwiftUI

/// Bảng làm đẹp kiểu app camera: chọn tính năng → kéo 1 thanh trượt; tab Bộ lọc.
struct BeautyControlsView: View {
    @Binding var settings: BeautySettings
    var resetValue: BeautySettings = .default

    @State private var tab: Tab = .beauty
    @State private var selected: BeautyFeature = .smoothing
    @State private var store = PresetStore.shared
    @State private var naming = false
    @State private var newName = ""

    enum Tab: String, CaseIterable { case presets = "Mẫu", beauty = "Làm đẹp", filter = "Bộ lọc", sticker = "Sticker" }

    var body: some View {
        VStack(spacing: 14) {
            if tab == .beauty || tab == .filter { sliderRow }

            if tab == .beauty, selected == .lipstick {
                lipColorRow
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    switch tab {
                    case .presets:
                        ForEach(store.all) { presetButton($0) }
                        saveButton
                    case .beauty:
                        ForEach(BeautyFeature.allCases) { featureButton($0) }
                    case .filter:
                        ForEach(FilterPreset.allCases) { filterButton($0) }
                    case .sticker:
                        ForEach(StickerKind.allCases) { stickerButton($0) }
                    }
                }
                .padding(.horizontal, 4)
            }

            HStack(spacing: 18) {
                ForEach(Tab.allCases, id: \.self) { t in
                    Button(t.rawValue) { withAnimation(.snappy) { tab = t } }
                        .font(.subheadline.weight(tab == t ? .bold : .regular))
                        .foregroundStyle(tab == t ? Color.accentColor : .white.opacity(0.7))
                }
                Spacer()
                Button {
                    settings = resetValue
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.subheadline)
                }
                .foregroundStyle(.white.opacity(0.8))
                .accessibilityLabel("Đặt lại")
            }
        }
        .padding(16)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 10)
        .alert("Lưu mẫu làm đẹp", isPresented: $naming) {
            TextField("Tên mẫu", text: $newName)
            Button("Huỷ", role: .cancel) {}
            Button("Lưu") { store.add(name: newName, settings: settings) }
        } message: {
            Text("Lưu thông số hiện tại để dùng lại nhanh.")
        }
    }

    private func presetButton(_ preset: BeautyPreset) -> some View {
        let isOn = store.matching(settings)?.id == preset.id
        return Button {
            withAnimation(.snappy) { settings = preset.settings }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(LinearGradient(colors: preset.settings.filter.swatch,
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 48, height: 48)
                        .overlay(Circle().stroke(isOn ? Color.accentColor : .clear, lineWidth: 3))
                    Text(String(preset.name.prefix(1)))
                        .font(.headline)
                        .foregroundStyle(.black.opacity(0.65))
                }
                Text(preset.name).font(.caption2).lineLimit(1)
                    .frame(maxWidth: 64)
                    .foregroundStyle(isOn ? Color.accentColor : .white)
            }
        }
        .contextMenu {
            if !preset.isBuiltIn {
                Button(role: .destructive) { store.delete(preset) } label: {
                    Label("Xoá mẫu", systemImage: "trash")
                }
            }
        }
    }

    private func stickerButton(_ kind: StickerKind) -> some View {
        let isOn = settings.sticker == kind
        return Button {
            settings.sticker = kind
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            VStack(spacing: 6) {
                Text(kind.preview)
                    .font(.system(size: 26))
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(isOn ? 0.25 : 0.1), in: Circle())
                    .overlay(Circle().stroke(isOn ? Color.accentColor : .clear, lineWidth: 3))
                Text(kind.title).font(.caption2)
                    .foregroundStyle(isOn ? Color.accentColor : .white)
            }
        }
    }

    private var saveButton: some View {
        Button {
            newName = ""
            naming = true
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.15), in: Circle())
                Text("Lưu mẫu").font(.caption2)
            }
            .foregroundStyle(.white)
        }
    }

    private var sliderRow: some View {
        HStack(spacing: 10) {
            Text(tab == .beauty ? selected.title : "Cường độ")
                .font(.caption.weight(.semibold))
                .frame(width: 66, alignment: .leading)
            Slider(value: sliderBinding, in: 0...1)
                .disabled(tab == .filter && settings.filter == .none)
            Text("\(Int(sliderBinding.wrappedValue * 100))")
                .font(.caption.monospacedDigit())
                .frame(width: 30, alignment: .trailing)
        }
        .foregroundStyle(.white)
    }

    private var lipColorRow: some View {
        HStack(spacing: 14) {
            ForEach(LipColor.allCases) { color in
                let c = color.rgb
                Button {
                    settings.lipColor = color
                    if settings.lipstick < 0.05 { settings.lipstick = 0.5 }
                } label: {
                    Circle()
                        .fill(Color(red: c.r, green: c.g, blue: c.b))
                        .frame(width: 26, height: 26)
                        .overlay(Circle().stroke(.white, lineWidth: settings.lipColor == color ? 2.5 : 0))
                }
                .accessibilityLabel("Son \(color.title)")
            }
            Spacer()
            Text(settings.lipColor.title).font(.caption).foregroundStyle(.white.opacity(0.8))
        }
    }

    private var sliderBinding: Binding<Double> {
        if tab != .filter {
            return Binding(get: { settings[selected] }, set: { settings[selected] = $0 })
        }
        return $settings.filterIntensity
    }

    private func featureButton(_ feature: BeautyFeature) -> some View {
        let isOn = selected == feature
        return Button { selected = feature } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(isOn ? Color.accentColor : .white.opacity(0.15))
                        .frame(width: 48, height: 48)
                    Image(systemName: feature.icon)
                        .font(.system(size: 20))
                        .foregroundStyle(.white)
                }
                .overlay(alignment: .topTrailing) {
                    if settings[feature] > 0.01 {
                        Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                            .overlay(Circle().stroke(.black, lineWidth: 1))
                    }
                }
                Text(feature.title).font(.caption2)
                    .foregroundStyle(isOn ? Color.accentColor : .white)
            }
        }
    }

    private func filterButton(_ preset: FilterPreset) -> some View {
        let isOn = settings.filter == preset
        return Button { settings.filter = preset } label: {
            VStack(spacing: 6) {
                Circle()
                    .fill(LinearGradient(colors: preset.swatch, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 48, height: 48)
                    .overlay(Circle().stroke(isOn ? Color.accentColor : .clear, lineWidth: 3))
                    .overlay {
                        if preset == .none {
                            Image(systemName: "nosign").foregroundStyle(.black.opacity(0.6))
                        }
                    }
                Text(preset.title).font(.caption2)
                    .foregroundStyle(isOn ? Color.accentColor : .white)
            }
        }
    }
}

#Preview {
    ZStack {
        Color.gray
        BeautyControlsView(settings: .constant(.default))
    }
}
