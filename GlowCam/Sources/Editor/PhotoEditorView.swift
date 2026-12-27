import CoreImage
import Observation
import SwiftUI

@MainActor
@Observable
final class PhotoEditorModel {
    var settings: BeautySettings
    var adjustments = ImageAdjustments()
    var preview: UIImage?
    var showOriginal = false
    var isSaving = false
    var toast: String?
    private(set) var history: EditHistory<EditorState>

    let original: UIImage
    @ObservationIgnored private var commitTask: Task<Void, Never>?
    @ObservationIgnored private var fullImage: CIImage?
    @ObservationIgnored private var previewImage: CIImage?
    @ObservationIgnored private var previewFaces: [FaceGeometry]?
    @ObservationIgnored private var previewMask: CIImage?
    @ObservationIgnored private var renderTask: Task<Void, Never>?

    init(image: UIImage, settings: BeautySettings) {
        original = image
        self.settings = settings
        history = EditHistory(EditorState(settings: settings, adjustments: ImageAdjustments()))
        let full = image.uprightCIImage
        fullImage = full
        if let full {
            let longest = max(full.extent.width, full.extent.height)
            let scale = min(1, 1600 / longest)
            previewImage = full.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        } else {
            previewImage = nil
        }
    }

    func start() {
        guard let previewImage else { return }
        Task {
            previewFaces = await Task.detached { FaceDetector.detect(in: previewImage) }.value
            scheduleRender()
        }
    }

    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }

    /// Ghi lịch sử sau khi người dùng ngừng kéo 0.5s (không ghi từng bước kéo).
    func scheduleCommit() {
        commitTask?.cancel()
        let state = EditorState(settings: settings, adjustments: adjustments)
        commitTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { history.record(state) }
        }
    }

    func undo() {
        commitTask?.cancel()
        history.record(EditorState(settings: settings, adjustments: adjustments))   // chốt thay đổi đang dở
        if let s = history.undo() { restore(s) }
    }

    func redo() {
        commitTask?.cancel()
        if let s = history.redo() { restore(s) }
    }

    private func restore(_ s: EditorState) {
        settings = s.settings
        adjustments = s.adjustments
    }

    func scheduleRender() {
        guard let previewImage, let faces = previewFaces else { return }
        renderTask?.cancel()
        let s = settings
        let adj = adjustments
        renderTask = Task {
            try? await Task.sleep(for: .milliseconds(40))   // gom các lần kéo slider
            if Task.isCancelled { return }
            // Mặt nạ tách người chỉ tính một lần cho ảnh xem trước
            if s.bokeh > 0.01, previewMask == nil {
                previewMask = await Task.detached(priority: .userInitiated) {
                    PersonSegmenter.mask(for: previewImage)
                }.value
            }
            let mask = previewMask
            let image = await Task.detached(priority: .userInitiated) {
                BeautyFilterEngine.shared.render(previewImage, settings: s, faces: faces, adjustments: adj,
                                                 personMask: mask)
            }.value
            if !Task.isCancelled { preview = image }
        }
    }

    func save() async {
        guard let fullImage else { return }
        isSaving = true
        defer { isSaving = false }
        let s = settings
        let adj = adjustments
        let result = await Task.detached(priority: .userInitiated) {
            BeautyFilterEngine.shared.render(fullImage, settings: s, adjustments: adj)
        }.value
        guard let result else { return }
        do {
            try await PhotoLibrary.save(image: result)
            flash("Đã lưu vào thư viện Ảnh")
        } catch {
            flash(error.localizedDescription)
        }
    }

    private func flash(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toast == text { toast = nil }
        }
    }
}

/// Làm đẹp ảnh tĩnh (khung hình lấy từ video hoặc ảnh trong thư viện).
@MainActor
struct PhotoEditorView: View {
    @State private var model: PhotoEditorModel
    private let resetValue: BeautySettings
    @Environment(\.dismiss) private var dismiss
    @State private var tab: EditorTab = .beauty
    @State private var param: ImageAdjustments.Param = .brightness
    @State private var splitCompare = false

    enum EditorTab: String, CaseIterable { case beauty = "Làm đẹp", adjust = "Chỉnh màu", crop = "Cắt & xoay" }

    init(image: UIImage, initialSettings: BeautySettings) {
        resetValue = initialSettings
        _model = State(initialValue: PhotoEditorModel(image: image, settings: initialSettings))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Đóng") { dismiss() }
                Spacer()
                HStack(spacing: 18) {
                    Button { model.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                        .disabled(!model.canUndo && model.history.current == EditorState(settings: model.settings, adjustments: model.adjustments))
                        .accessibilityLabel("Hoàn tác")
                    Button { model.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                        .disabled(!model.canRedo)
                        .accessibilityLabel("Làm lại")
                }
                .font(.headline)
                Spacer()
                Button {
                    Task { await model.save() }
                } label: {
                    if model.isSaving { ProgressView() } else { Text("Lưu").bold() }
                }
                .disabled(model.isSaving)
            }
            .padding()

            ZStack {
                if splitCompare, let after = model.preview,
                   CompareSplitView.canCompare(model.original.size, after.size) {
                    CompareSplitView(before: model.original, after: after)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Image(uiImage: model.showOriginal ? model.original : (model.preview ?? model.original))
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { _ in model.showOriginal = true }
                            .onEnded { _ in model.showOriginal = false })
                }

                VStack {
                    if let toast = model.toast {
                        Text(toast)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(.black.opacity(0.75), in: Capsule())
                    }
                    Spacer()
                    if !splitCompare {
                        Text(model.showOriginal ? "Ảnh gốc" : "Giữ ảnh để so sánh")
                            .font(.caption)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(.black.opacity(0.5), in: Capsule())
                    }
                }
                .padding(10)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .topTrailing) {
                Button { withAnimation(.snappy) { splitCompare.toggle() } } label: {
                    Image(systemName: splitCompare ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .background(.black.opacity(0.5), in: Circle())
                }
                .padding(10)
                .accessibilityLabel("So sánh trước / sau")
            }

            Picker("Chế độ", selection: $tab) {
                ForEach(EditorTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.top, 8)

            Group {
                switch tab {
                case .beauty:
                    BeautyControlsView(settings: $model.settings, resetValue: resetValue)
                case .adjust:
                    adjustPanel
                case .crop:
                    cropPanel
                }
            }
            .frame(minHeight: 170)
            .padding(.vertical, 10)
        }
        .background(.black)
        .foregroundStyle(.white)
        .task { model.start() }
        .onChange(of: model.settings) { _, _ in model.scheduleRender(); model.scheduleCommit() }
        .onChange(of: model.adjustments) { _, _ in model.scheduleRender(); model.scheduleCommit() }
    }

    // MARK: Chỉnh màu

    private var adjustPanel: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text(param.rawValue).font(.caption.weight(.semibold)).frame(width: 74, alignment: .leading)
                Slider(value: Binding(get: { model.adjustments[param] }, set: { model.adjustments[param] = $0 }),
                       in: param.range)
                Text("\(Int(model.adjustments[param] * 100))").font(.caption.monospacedDigit()).frame(width: 34)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(ImageAdjustments.Param.allCases) { p in
                        Button { param = p } label: {
                            VStack(spacing: 6) {
                                Image(systemName: p.icon).font(.system(size: 20))
                                    .frame(width: 46, height: 46)
                                    .background(param == p ? Color.accentColor : .white.opacity(0.15), in: Circle())
                                    .overlay(alignment: .topTrailing) {
                                        if model.adjustments[p] != 0 {
                                            Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                                        }
                                    }
                                Text(p.rawValue).font(.caption2)
                            }
                            .foregroundStyle(.white)
                        }
                    }
                    Button {
                        let keep = (model.adjustments.quarterTurns, model.adjustments.crop)
                        model.adjustments = ImageAdjustments(quarterTurns: keep.0, crop: keep.1)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "arrow.counterclockwise").font(.system(size: 18))
                                .frame(width: 46, height: 46)
                                .background(.white.opacity(0.08), in: Circle())
                            Text("Đặt lại").font(.caption2)
                        }
                        .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(16)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 10)
    }

    // MARK: Cắt & xoay

    private var cropPanel: some View {
        VStack(spacing: 16) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(EditorCrop.allCases) { c in
                        Button { model.adjustments.crop = c } label: {
                            Text(c.rawValue).font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(model.adjustments.crop == c ? Color.accentColor : .white.opacity(0.12),
                                            in: Capsule())
                                .foregroundStyle(.white)
                        }
                    }
                }
                .padding(.horizontal, 4)
            }
            HStack(spacing: 30) {
                Button { model.adjustments.rotate(clockwise: false) } label: {
                    Label("Xoay trái", systemImage: "rotate.left")
                }
                Button { model.adjustments.rotate(clockwise: true) } label: {
                    Label("Xoay phải", systemImage: "rotate.right")
                }
            }
            .font(.subheadline.weight(.semibold))
        }
        .padding(16)
        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 10)
    }
}
