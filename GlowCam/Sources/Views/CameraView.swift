import PhotosUI
import SwiftUI

@MainActor
struct CameraView: View {
    @State private var camera = CameraManager()
    @State private var mode: CaptureMode = .photo
    @State private var showBeauty = false
    @State private var shutterFlash = false

    @State private var videoPick: PhotosPickerItem?
    @State private var importedVideo: VideoItem?
    @State private var showGallery = false
    @State private var store = CaptureStore.shared
    @State private var latestThumb: UIImage?
    @State private var isImporting = false
    @AppStorage("glowcam.selfTimer") private var selfTimer: SelfTimer = .off
    @State private var countdown: Int?
    @State private var timerTask: Task<Void, Never>?
    @State private var zoomBase: CGFloat = 1
    @State private var focusVisible = false
    @State private var showSettings = false
    @AppStorage("glowcam.flash") private var flash: FlashMode = .off
    @State private var screenFlash = false
    @AppStorage(AppPreferences.Key.showGrid) private var showGrid = false
    @State private var showExposure = false
    @AppStorage("glowcam.onboarded") private var onboarded = false
    @State private var showOnboarding = false
    @State private var burstArm: Task<Void, Never>?
    @State private var pressing = false
    @State private var exposureHideTask: Task<Void, Never>?

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            GeometryReader { geo in
                MetalPreview(renderer: camera.renderer)
                    .onTapGesture(coordinateSpace: .local) { location in
                        if showBeauty {
                            withAnimation(.snappy) { showBeauty = false }
                        } else {
                            camera.focus(atViewPoint: location, viewSize: geo.size)
                        }
                    }
                    .gesture(MagnifyGesture()
                        .onChanged { value in camera.setZoom(zoomBase * value.magnification) }
                        .onEnded { _ in zoomBase = camera.zoomFactor })
                    .overlay {
                        if showGrid {
                            GridOverlay(rect: PreviewGeometry.displayRect(
                                imageSize: camera.aspect.cropRect(for: CGRect(x: 0, y: 0, width: 1080, height: 1920)).size,
                                viewSize: geo.size, fill: camera.aspect == .full))
                                .allowsHitTesting(false)
                        }
                    }
                    .overlay {
                        if focusVisible, let p = camera.focusPoint {
                            RoundedRectangle(cornerRadius: 4)
                                .stroke(.yellow, lineWidth: 1.5)
                                .frame(width: 72, height: 72)
                                .position(p)
                                .allowsHitTesting(false)
                                .transition(.scale(scale: 1.4).combined(with: .opacity))
                        }
                    }
            }
            .ignoresSafeArea()

            if let countdown {
                Text("\(countdown)")
                    .font(.system(size: 120, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(radius: 8)
                    .contentTransition(.numericText(countsDown: true))
                    .allowsHitTesting(false)
            }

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
                if showExposure {
                    HStack(spacing: 8) {
                        Image(systemName: "sun.min").font(.caption)
                        Slider(value: Binding(get: { Double(camera.exposureBias) },
                                              set: { camera.setExposureBias(Float($0)); scheduleExposureHide() }),
                               in: -2...2)
                            .tint(.yellow)
                        Image(systemName: "sun.max.fill").font(.caption)
                        Text(String(format: "%+.1f", camera.exposureBias))
                            .font(.caption.monospacedDigit()).frame(width: 34)
                    }
                    .foregroundStyle(.yellow)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(.black.opacity(0.45), in: Capsule())
                    .padding(.horizontal, 40)
                    .transition(.opacity)
                }
                if camera.zoomFactor > 1.01 {
                    Button { camera.setZoom(1); zoomBase = 1 } label: {
                        Text(String(format: "%.1fx", camera.zoomFactor))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(.black.opacity(0.5), in: Capsule())
                            .foregroundStyle(.yellow)
                    }
                }
                modePicker
                bottomBar
            }
            .padding(.bottom, 8)

            if shutterFlash {
                Color.white.opacity(0.8).ignoresSafeArea().allowsHitTesting(false)
            }
            if screenFlash {
                Color.white.ignoresSafeArea().allowsHitTesting(false)
            }
            if isImporting {
                ProgressView("Đang mở video…")
                    .padding(20)
                    .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
            }
        }
        .task {
            if !onboarded { showOnboarding = true }
            camera.start()
        }
        .fullScreenCover(isPresented: $showOnboarding, onDismiss: { onboarded = true }) {
            OnboardingView()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !isCoverPresented { camera.start() } else if phase == .background { camera.stop() }
        }
        // Tạm dừng camera khi đang ở màn chọn ảnh từ video / sửa ảnh (tiết kiệm pin, tránh nóng máy).
        .onChange(of: isCoverPresented) { _, presented in
            presented ? camera.stop() : camera.start()
        }
        .onChange(of: camera.flashTrigger) { _, _ in
            shutterFlash = true
            withAnimation(.easeOut(duration: 0.25)) { shutterFlash = false }
        }
        .onChange(of: camera.focusPoint) { _, p in
            guard p != nil else { focusVisible = false; withAnimation { showExposure = false }; return }
            withAnimation(.snappy) { focusVisible = true; showExposure = true }
            scheduleExposureHide()
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(.easeOut) { focusVisible = false }
            }
        }
        .onChange(of: camera.position) { _, _ in zoomBase = 1 }
        .onChange(of: videoPick) { _, item in loadVideo(item) }
        .fullScreenCover(item: $camera.recordedVideo) { item in
            FramePickerView(item: item)
        }
        .fullScreenCover(item: $importedVideo) { item in
            FramePickerView(item: item)
        }
        .sheet(isPresented: $showSettings, onDismiss: { camera.applyPreferences() }) {
            SettingsView()
        }
        .fullScreenCover(isPresented: $showGallery) {
            GalleryView()
        }
        .task(id: store.items.first?.id) {
            if let first = store.items.first {
                latestThumb = await ThumbnailCache.shared.thumbnail(for: first, maxPixel: 120)
            } else {
                latestThumb = nil
            }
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
        camera.recordedVideo != nil || importedVideo != nil || showGallery
    }

    // MARK: - Thanh trên

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { showSettings = true } label: { circleIcon("gearshape") }
                .disabled(camera.isRecording)
                .accessibilityLabel("Cài đặt")

            Button { camera.aspect = camera.aspect.next } label: {
                Text(camera.aspect.rawValue)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(.black.opacity(0.4), in: Circle())
            }
            .disabled(camera.isRecording)
            .accessibilityLabel("Tỉ lệ khung \(camera.aspect.rawValue)")

            Button { flash = flash.next } label: {
                circleIcon(flash.icon, tint: flash == .off ? .white : .yellow)
            }
            .accessibilityLabel(flash.label)

            Button { selfTimer = selfTimer.next } label: {
                ZStack(alignment: .bottomTrailing) {
                    circleIcon(selfTimer.icon)
                    if selfTimer != .off {
                        Text(selfTimer.label).font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 3)
                            .background(Color.accentColor, in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
            }
            .accessibilityLabel("Hẹn giờ: \(selfTimer.label)")

            Spacer()

            if camera.isRecording {
                HStack(spacing: 6) {
                    Circle().fill(camera.isPaused ? .yellow : .red).frame(width: 8, height: 8)
                    Text(camera.recordingLimit > 0
                         ? "\(TimeFormat.short(camera.recordingDuration)) / \(TimeFormat.short(Double(camera.recordingLimit)))"
                         : TimeFormat.short(camera.recordingDuration))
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
        .disabled(camera.isRecording || countdown != nil)
    }

    // MARK: - Thanh dưới

    private var bottomBar: some View {
        HStack {
            // Trái: ảnh vừa chụp + chọn ảnh từ video trong thư viện
            HStack(spacing: 14) {
                Button { showGallery = true } label: {
                    Group {
                        if let thumb = camera.lastPhoto ?? latestThumb {
                            Image(uiImage: thumb).resizable().scaledToFill()
                        } else {
                            Image(systemName: "photo.stack").font(.system(size: 20)).foregroundStyle(.white)
                        }
                    }
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.4))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white, lineWidth: 1.5))
                }
                .accessibilityLabel("Thư viện GlowCam")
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

            Group {
                if camera.isRecording {
                    Button { camera.togglePause() } label: {
                        VStack(spacing: 3) {
                            Image(systemName: camera.isPaused ? "record.circle" : "pause.circle.fill")
                                .font(.system(size: 28))
                            Text(camera.isPaused ? "Tiếp tục" : "Tạm dừng").font(.caption2)
                        }
                        .foregroundStyle(camera.isPaused ? .red : .white)
                    }
                } else {
                    Button {
                        withAnimation(.snappy) { showBeauty.toggle() }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "sparkles").font(.system(size: 24))
                            Text("Làm đẹp").font(.caption2)
                        }
                        .foregroundStyle(showBeauty ? Color.accentColor : .white)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 12)
    }

    private var shutterButton: some View {
        ZStack {
                Circle().stroke(.white, lineWidth: 5).frame(width: 78, height: 78)
                if countdown != nil {
                    Image(systemName: "xmark").font(.title.bold()).foregroundStyle(.white)
                } else if mode == .photo {
                    Circle().fill(.white).frame(width: 64, height: 64)
                } else if camera.isRecording {
                    RoundedRectangle(cornerRadius: 6).fill(.red).frame(width: 30, height: 30)
                } else {
                    Circle().fill(.red).frame(width: 64, height: 64)
                }
        }
        .overlay {
            if camera.isRecording,
               let progress = RecordingLimit.progress(elapsed: camera.recordingDuration, limit: camera.recordingLimit) {
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.red, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 78, height: 78)
                    .animation(.linear(duration: 0.1), value: progress)
            }
        }
        .scaleEffect(pressing ? 0.92 : 1)
        .animation(.snappy, value: camera.isRecording)
        .animation(.snappy, value: pressing)
        .overlay(alignment: .top) {
            if camera.isBursting {
                Text("\(camera.burstCount)")
                    .font(.caption.bold().monospacedDigit())
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.accentColor, in: Capsule())
                    .foregroundStyle(.white)
                    .offset(y: -26)
            }
        }
        .contentShape(Circle())
        // Chạm: chụp / quay. Giữ (chế độ Ảnh): chụp liên tục đến khi thả tay.
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard !pressing else { return }
                pressing = true
                burstArm = Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    if !Task.isCancelled, mode == .photo, countdown == nil, timerTask == nil {
                        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                        camera.startBurst()
                    }
                }
            }
            .onEnded { _ in
                pressing = false
                burstArm?.cancel()
                burstArm = nil
                if camera.isBursting {
                    camera.stopBurst()
                } else {
                    shutterTapped()
                }
            })
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(mode == .photo ? "Chụp ảnh, giữ để chụp liên tục" : (camera.isRecording ? "Dừng quay" : "Quay video"))
        .accessibilityAction { shutterTapped() }
    }

    private func scheduleExposureHide() {
        exposureHideTask?.cancel()
        exposureHideTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { withAnimation { showExposure = false } }
        }
    }

    /// Nút chụp: hẹn giờ (bấm lần nữa để huỷ), chụp ảnh, bắt đầu/dừng quay.
    private func shutterTapped() {
        if let task = timerTask {
            task.cancel()
            timerTask = nil
            countdown = nil
            return
        }
        if mode == .video, camera.isRecording {
            camera.stopRecording()
            return
        }
        guard selfTimer != .off else { performCapture(); return }
        timerTask = Task {
            for n in stride(from: selfTimer.rawValue, to: 0, by: -1) {
                withAnimation { countdown = n }
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            countdown = nil
            timerTask = nil
            performCapture()
        }
    }

    private func performCapture() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let front = camera.position == .front
        switch mode {
        case .photo:
            if flash.usesScreenFlash(front: front) {
                Task { await captureWithScreenFlash() }
            } else {
                camera.capturePhoto(flash: flash)
            }
        case .video:
            if flash.usesTorchForVideo(front: front) { camera.setTorch(true) }
            camera.startRecording()
        }
    }

    /// Camera trước: phủ màn hình trắng + tăng độ sáng tối đa để chiếu sáng mặt.
    private func captureWithScreenFlash() async {
        let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen
        let oldBrightness = screen?.brightness ?? 0.5
        screenFlash = true
        screen?.brightness = 1
        try? await Task.sleep(for: .milliseconds(350))   // chờ camera chỉnh phơi sáng theo ánh sáng mới
        camera.capturePhoto(flash: .off)
        try? await Task.sleep(for: .milliseconds(350))
        screenFlash = false
        screen?.brightness = oldBrightness
    }

    private func circleIcon(_ name: String, tint: Color = .white) -> some View {
        Image(systemName: name)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 38, height: 38)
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
}

/// Lưới 1/3 phủ lên vùng ảnh hiển thị.
struct GridOverlay: View {
    let rect: CGRect

    var body: some View {
        Path { p in
            for i in 1...2 {
                let x = rect.minX + rect.width * CGFloat(i) / 3
                let y = rect.minY + rect.height * CGFloat(i) / 3
                p.move(to: CGPoint(x: x, y: rect.minY)); p.addLine(to: CGPoint(x: x, y: rect.maxY))
                p.move(to: CGPoint(x: rect.minX, y: y)); p.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
        }
        .stroke(.white.opacity(0.45), lineWidth: 0.7)
    }
}
