import PhotosUI
import SwiftUI

struct CameraView: View {
    @State private var camera = CameraManager()
    @State private var mode: CaptureMode = .photo
    @State private var showBeauty = false
    @State private var flash = false

    @State private var videoPick: PhotosPickerItem?
    @State private var photoPick: PhotosPickerItem?
    @State private var importedVideo: VideoItem?
    @State private var editingImage: ImageItem?
    @State private var viewingPhoto: ImageItem?
    @State private var isImporting = false

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            MetalPreview(renderer: camera.renderer)
                .ignoresSafeArea()
                .onTapGesture { withAnimation(.snappy) { showBeauty = false } }

            if camera.permissionDenied {
                permissionView
            }

            VStack(spacing: 12) {
                topBar
                Spacer()
                if showBeauty {
                    BeautyControlsView(settings: $camera.settings)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                modePicker
                bottomBar
            }
            .padding(.bottom, 8)

            if flash {
                Color.white.opacity(0.8).ignoresSafeArea().allowsHitTesting(false)
            }
            if isImporting {
                ProgressView("Đang mở video…")
                    .padding(20)
                    .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .task { camera.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !isCoverPresented { camera.start() } else if phase == .background { camera.stop() }
        }
        // Tạm dừng camera khi đang ở màn chọn ảnh từ video / sửa ảnh (tiết kiệm pin, tránh nóng máy).
        .onChange(of: isCoverPresented) { _, presented in
            presented ? camera.stop() : camera.start()
        }
        .onChange(of: camera.flashTrigger) { _, _ in
            flash = true
            withAnimation(.easeOut(duration: 0.25)) { flash = false }
        }
        .onChange(of: videoPick) { _, item in loadVideo(item) }
        .onChange(of: photoPick) { _, item in loadPhoto(item) }
        .fullScreenCover(item: $camera.recordedVideo) { item in
            FramePickerView(item: item)
        }
        .fullScreenCover(item: $importedVideo) { item in
            FramePickerView(item: item)
        }
        .fullScreenCover(item: $editingImage) { item in
            PhotoEditorView(image: item.image, initialSettings: .default)
        }
        .sheet(item: $viewingPhoto) { item in
            PhotoViewer(image: item.image)
        }
        .alert("Thông báo", isPresented: Binding(get: { camera.message != nil },
                                               set: { if !$0 { camera.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(camera.message ?? "")
        }
        .statusBarHidden()
    }

    private var isCoverPresented: Bool {
        camera.recordedVideo != nil || importedVideo != nil || editingImage != nil
    }

    // MARK: - Thanh trên

    private var topBar: some View {
        HStack(spacing: 14) {
            PhotosPicker(selection: $photoPick, matching: .images) {
                circleIcon("photo.on.rectangle")
            }
            .accessibilityLabel("Sửa ảnh từ thư viện")

            Spacer()

            if camera.isRecording {
                HStack(spacing: 6) {
                    Circle().fill(.red).frame(width: 8, height: 8)
                    Text(TimeFormat.short(camera.recordingDuration))
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(.black.opacity(0.5), in: Capsule())
            }

            Spacer()

            // Giữ để xem ảnh gốc
            circleIcon(camera.showOriginal ? "eye.slash" : "rectangle.split.2x1")
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !camera.showOriginal { camera.showOriginal = true } }
                    .onEnded { _ in camera.showOriginal = false })
                .accessibilityLabel("Giữ để so sánh với ảnh gốc")

            Button { camera.switchCamera() } label: {
                circleIcon("arrow.triangle.2.circlepath.camera")
            }
            .disabled(camera.isRecording)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - Chọn chế độ

    private var modePicker: some View {
        HStack(spacing: 28) {
            ForEach(CaptureMode.allCases) { m in
                Button(m.rawValue) {
                    withAnimation(.snappy) { mode = m }
                }
                .font(.subheadline.weight(mode == m ? .bold : .regular))
                .foregroundStyle(mode == m ? Color.accentColor : .white)
            }
        }
        .disabled(camera.isRecording)
    }

    // MARK: - Thanh dưới

    private var bottomBar: some View {
        HStack {
            // Trái: ảnh vừa chụp + chọn ảnh từ video trong thư viện
            HStack(spacing: 14) {
                if let photo = camera.lastPhoto {
                    Button { viewingPhoto = ImageItem(image: photo) } label: {
                        Image(uiImage: photo).resizable().scaledToFill()
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white, lineWidth: 1.5))
                    }
                }
                PhotosPicker(selection: $videoPick, matching: .videos) {
                    VStack(spacing: 3) {
                        Image(systemName: "film.stack").font(.system(size: 22))
                        Text("Ảnh từ video").font(.caption2)
                    }
                    .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity)

            shutterButton

            Button {
                withAnimation(.snappy) { showBeauty.toggle() }
            } label: {
                VStack(spacing: 3) {
                    Image(systemName: "sparkles").font(.system(size: 24))
                    Text("Làm đẹp").font(.caption2)
                }
                .foregroundStyle(showBeauty ? Color.accentColor : .white)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
    }

    private var shutterButton: some View {
        Button {
            switch mode {
            case .photo: camera.capturePhoto()
            case .video: camera.toggleRecording()
            }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: 5).frame(width: 78, height: 78)
                if mode == .photo {
                    Circle().fill(.white).frame(width: 64, height: 64)
                } else if camera.isRecording {
                    RoundedRectangle(cornerRadius: 6).fill(.red).frame(width: 30, height: 30)
                } else {
                    Circle().fill(.red).frame(width: 64, height: 64)
                }
            }
            .animation(.snappy, value: camera.isRecording)
        }
        .accessibilityLabel(mode == .photo ? "Chụp ảnh" : (camera.isRecording ? "Dừng quay" : "Quay video"))
    }

    private func circleIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 42, height: 42)
            .background(.black.opacity(0.4), in: Circle())
    }

    private var permissionView: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.fill").font(.largeTitle)
            Text("GlowCam cần quyền truy cập camera").font(.headline)
            Button("Mở Cài đặt") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .foregroundStyle(.white)
    }

    // MARK: - Nhập từ thư viện

    private func loadVideo(_ item: PhotosPickerItem?) {
        guard let item else { return }
        isImporting = true
        Task {
            defer { isImporting = false; videoPick = nil }
            do {
                if let movie = try await item.loadTransferable(type: PickedMovie.self) {
                    importedVideo = VideoItem(url: movie.url, isFreshRecording: false)
                }
            } catch {
                camera.message = "Không mở được video: \(error.localizedDescription)"
            }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            defer { photoPick = nil }
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                editingImage = ImageItem(image: image)
            }
        }
    }
}

/// Xem nhanh ảnh vừa chụp.
struct PhotoViewer: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Image(uiImage: image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Đóng") { dismiss() } }
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: Image(uiImage: image), preview: SharePreview("Ảnh GlowCam", image: Image(uiImage: image)))
                    }
                }
                .navigationTitle("Đã lưu vào Ảnh")
                .navigationBarTitleDisplayMode(.inline)
        }
    }
}
