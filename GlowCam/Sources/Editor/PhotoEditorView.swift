import CoreImage
import Observation
import SwiftUI

@MainActor
@Observable
final class PhotoEditorModel {
    var settings: BeautySettings
    var preview: UIImage?
    var showOriginal = false
    var isSaving = false
    var toast: String?

    let original: UIImage
    @ObservationIgnored private var fullImage: CIImage?
    @ObservationIgnored private var previewImage: CIImage?
    @ObservationIgnored private var previewFaces: [FaceGeometry]?
    @ObservationIgnored private var renderTask: Task<Void, Never>?

    init(image: UIImage, settings: BeautySettings) {
        original = image
        self.settings = settings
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

    func scheduleRender() {
        guard let previewImage, let faces = previewFaces else { return }
        renderTask?.cancel()
        let s = settings
        renderTask = Task {
            try? await Task.sleep(for: .milliseconds(40))   // gom các lần kéo slider
            if Task.isCancelled { return }
            let image = await Task.detached(priority: .userInitiated) {
                BeautyFilterEngine.shared.render(previewImage, settings: s, faces: faces)
            }.value
            if !Task.isCancelled { preview = image }
        }
    }

    func save() async {
        guard let fullImage else { return }
        isSaving = true
        defer { isSaving = false }
        let s = settings
        let result = await Task.detached(priority: .userInitiated) {
            BeautyFilterEngine.shared.render(fullImage, settings: s)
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

    init(image: UIImage, initialSettings: BeautySettings) {
        resetValue = initialSettings
        _model = State(initialValue: PhotoEditorModel(image: image, settings: initialSettings))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Đóng") { dismiss() }
                Spacer()
                Text("Làm đẹp ảnh").font(.headline)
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
                Image(uiImage: model.showOriginal ? model.original : (model.preview ?? model.original))
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { _ in model.showOriginal = true }
                        .onEnded { _ in model.showOriginal = false })

                VStack {
                    if let toast = model.toast {
                        Text(toast)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(.black.opacity(0.75), in: Capsule())
                    }
                    Spacer()
                    Text(model.showOriginal ? "Ảnh gốc" : "Giữ ảnh để so sánh")
                        .font(.caption)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(.black.opacity(0.5), in: Capsule())
                }
                .padding(10)
                .allowsHitTesting(false)
            }

            BeautyControlsView(settings: $model.settings, resetValue: resetValue)
                .padding(.vertical, 10)
        }
        .background(.black)
        .foregroundStyle(.white)
        .task { model.start() }
        .onChange(of: model.settings) { _, _ in model.scheduleRender() }
    }
}
