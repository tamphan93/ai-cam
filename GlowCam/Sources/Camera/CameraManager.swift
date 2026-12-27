import AVFoundation
import CoreImage
import Observation
import UIKit

enum CaptureMode: String, CaseIterable, Identifiable {
    case photo = "Ảnh"
    case video = "Video"
    var id: String { rawValue }
}

/// Điều khiển camera: phiên chụp, làm đẹp live, chụp ảnh, quay video đã làm đẹp.
/// Trạng thái UI chỉ được thay đổi trên main thread.
@Observable
final class CameraManager: NSObject {
    // MARK: Trạng thái cho UI (main thread)
    var permissionDenied = false
    var position: AVCaptureDevice.Position = .front
    var isRecording = false
    var recordingDuration: TimeInterval = 0
    var isPaused = false
    var isBursting = false
    var recordingLimit = 0
    var burstCount = 0
    var lastPhoto: UIImage?
    var recordedVideo: VideoItem?
    var flashTrigger = 0
    var message: String?

    /// Thông số làm đẹp – đọc từ hàng đợi video qua LockedBox.
    var settings: BeautySettings {
        get { access(keyPath: \.settings); return settingsBox.value }
        set {
            withMutation(keyPath: \.settings) { settingsBox.value = newValue }
            newValue.save()
        }
    }

    /// Tỉ lệ khung (cắt cả preview, ảnh chụp và video).
    var aspect: AspectRatio {
        get { access(keyPath: \.aspect); return aspectBox.value }
        set {
            guard !isRecording else { return }
            withMutation(keyPath: \.aspect) { aspectBox.value = newValue }
            renderer.fillMode.value = (newValue == .full)
            UserDefaults.standard.set(newValue.rawValue, forKey: "glowcam.aspect")
        }
    }

    var zoomFactor: CGFloat = 1
    var exposureBias: Float = 0          // EV, -2...2
    var focusPoint: CGPoint?          // vị trí chạm (toạ độ view) để vẽ khung lấy nét

    /// Giữ nút "so sánh" để xem ảnh gốc.
    var showOriginal: Bool {
        get { access(keyPath: \.showOriginal); return originalBox.value }
        set { withMutation(keyPath: \.showOriginal) { originalBox.value = newValue } }
    }

    // MARK: Nội bộ
    let renderer = PreviewRenderer()
    private let settingsBox = LockedBox(BeautySettings.load())
    private let originalBox = LockedBox(false)
    private let aspectBox = LockedBox(AspectRatio(rawValue: UserDefaults.standard.string(forKey: "glowcam.aspect") ?? "") ?? .full)
    /// Kích thước khung gốc (sau xoay) – dùng quy đổi điểm chạm.
    private let frameExtentBox = LockedBox(CGRect(x: 0, y: 0, width: 1080, height: 1920))
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "glowcam.session")
    private let dataQueue = DispatchQueue(label: "glowcam.data", qos: .userInitiated)
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private let photoCaptureOutput = AVCapturePhotoOutput()
    @ObservationIgnored private var videoInput: AVCaptureDeviceInput?
    @ObservationIgnored private var currentPosition: AVCaptureDevice.Position = .front // sessionQueue
    @ObservationIgnored private var configured = false                                // sessionQueue
    @ObservationIgnored private var hasAudio = false
    private let engine = BeautyFilterEngine.shared
    private let faceTracker = FaceTracker()
    private let segmentationTracker = SegmentationTracker()
    // Chỉ truy cập trên dataQueue:
    @ObservationIgnored private var thermalWarned = false
    @ObservationIgnored private var wantsRecording = false
    @ObservationIgnored private var recorder: VideoRecorder?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var burstTimer: Timer?
    @ObservationIgnored private let smileDetector = SmileDetector()   // chỉ dùng trên dataQueue
    @ObservationIgnored private var smileCheckCount = 0

    override init() {
        super.init()
        renderer.fillMode.value = (aspectBox.value == .full)
        NotificationCenter.default.addObserver(self, selector: #selector(subjectAreaChanged),
                                               name: AVCaptureDevice.subjectAreaDidChangeNotification, object: nil)
    }

    // MARK: - Vòng đời

    func start() {
        Task {
            let videoOK = await AVCaptureDevice.requestAccess(for: .video)
            let audioOK = await AVCaptureDevice.requestAccess(for: .audio)
            await MainActor.run { self.permissionDenied = !videoOK }
            guard videoOK else { return }
            sessionQueue.async {
                if !self.configured {
                    self.configure(withAudio: audioOK)
                }
                if !self.session.isRunning { self.session.startRunning() }
            }
        }
    }

    func stop() {
        if isRecording { stopRecording() }
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func configure(withAudio: Bool) {
        session.beginConfiguration()
        session.sessionPreset = .hd1920x1080

        if let device = Self.camera(for: currentPosition),
           let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
            videoInput = input
        }
        applyFrameRate()

        if withAudio, let mic = AVCaptureDevice.default(for: .audio),
           let micInput = try? AVCaptureDeviceInput(device: mic), session.canAddInput(micInput) {
            session.addInput(micInput)
        }

        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: dataQueue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }

        if withAudio {
            audioOutput.setSampleBufferDelegate(self, queue: dataQueue)
            if session.canAddOutput(audioOutput) {
                session.addOutput(audioOutput)
                hasAudio = true
            }
        }

        if session.canAddOutput(photoCaptureOutput) {
            session.addOutput(photoCaptureOutput)
            photoCaptureOutput.maxPhotoQualityPrioritization = .balanced
        }

        updateConnections()
        session.commitConfiguration()
        configured = true
    }

    /// Khung hình dọc (portrait); camera trước được lật như gương.
    private func updateConnections() {
        for output in [videoOutput, photoCaptureOutput] as [AVCaptureOutput] {
            guard let connection = output.connection(with: .video) else { continue }
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                let mirror = output === photoCaptureOutput ? AppPreferences.mirrorFrontPhoto : true
                connection.isVideoMirrored = (currentPosition == .front) && mirror
            }
        }
    }

    /// Áp lại tuỳ chọn sau khi đóng màn Cài đặt.
    func applyPreferences() {
        guard !isRecording else { return }
        sessionQueue.async {
            guard self.configured else { return }
            self.session.beginConfiguration()
            self.applyFrameRate()
            self.updateConnections()
            self.session.commitConfiguration()
        }
    }

    /// 30 fps: preset 1080p. 60 fps: chọn format 1920x1080 hỗ trợ 60 fps (nếu có).
    private func applyFrameRate() {
        guard let device = videoInput?.device else { return }
        let fps = AppPreferences.videoFPS
        if fps <= 30 {
            if session.sessionPreset != .hd1920x1080, session.canSetSessionPreset(.hd1920x1080) {
                session.sessionPreset = .hd1920x1080
            }
            return
        }
        let candidates = device.formats.filter { f in
            let d = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return d.width == 1920 && d.height == 1080
                && f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= Double(fps) }
        }
        let fullRange = candidates.first {
            CMFormatDescriptionGetMediaSubType($0.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        }
        guard let format = fullRange ?? candidates.first, (try? device.lockForConfiguration()) != nil else {
            if session.canSetSessionPreset(.hd1920x1080) { session.sessionPreset = .hd1920x1080 }
            DispatchQueue.main.async { self.message = "Camera này không hỗ trợ 60 fps, đang dùng 30 fps." }
            return
        }
        device.activeFormat = format
        let duration = CMTime(value: 1, timescale: CMTimeScale(fps))
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration
        device.unlockForConfiguration()
    }

    private static func camera(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    // MARK: - Đổi camera

    func switchCamera() {
        guard !isRecording else { return }
        let newPosition: AVCaptureDevice.Position = position == .front ? .back : .front
        position = newPosition
        faceTracker.reset()
        segmentationTracker.reset()
        sessionQueue.async {
            guard let device = Self.camera(for: newPosition),
                  let newInput = try? AVCaptureDeviceInput(device: device) else { return }
            self.session.beginConfiguration()
            if let old = self.videoInput { self.session.removeInput(old) }
            if self.session.canAddInput(newInput) {
                self.session.addInput(newInput)
                self.videoInput = newInput
            } else if let old = self.videoInput {
                self.session.addInput(old)
            }
            self.currentPosition = newPosition
            self.applyFrameRate()
            self.updateConnections()
            DispatchQueue.main.async { self.zoomFactor = 1; self.focusPoint = nil; self.exposureBias = 0 }
            self.session.commitConfiguration()
        }
    }

    // MARK: - Lấy nét / phơi sáng / zoom

    /// Chạm vào preview: lấy nét + đo sáng tại điểm đó.
    func focus(atViewPoint point: CGPoint, viewSize: CGSize) {
        let fullExtent = frameExtentBox.value
        let crop = aspectBox.value.cropRect(for: fullExtent)
        guard let local = PreviewGeometry.normalizedPoint(point, imageSize: crop.size, viewSize: viewSize,
                                                          fill: aspectBox.value == .full) else { return }
        let inFull = PreviewGeometry.toFullFrame(local, crop: crop, full: fullExtent)
        let devicePoint = PreviewGeometry.devicePoint(fromPortrait: inFull, mirrored: position == .front)
        focusPoint = point
        sessionQueue.async {
            self.configureFocus(at: devicePoint, mode: .autoFocus, exposure: .autoExpose, monitorChanges: true)
        }
    }

    /// Bù sáng (EV) sau khi chạm lấy nét.
    func setExposureBias(_ ev: Float) {
        exposureBias = ev
        sessionQueue.async {
            guard let device = self.videoInput?.device, (try? device.lockForConfiguration()) != nil else { return }
            let v = min(max(ev, max(device.minExposureTargetBias, -2)), min(device.maxExposureTargetBias, 2))
            device.setExposureTargetBias(v, completionHandler: nil)
            device.unlockForConfiguration()
        }
    }

    @objc private func subjectAreaChanged() {
        DispatchQueue.main.async { self.focusPoint = nil }
        setExposureBias(0)
        sessionQueue.async {
            self.configureFocus(at: CGPoint(x: 0.5, y: 0.5), mode: .continuousAutoFocus,
                                exposure: .continuousAutoExposure, monitorChanges: false)
        }
    }

    private func configureFocus(at p: CGPoint, mode: AVCaptureDevice.FocusMode,
                                exposure: AVCaptureDevice.ExposureMode, monitorChanges: Bool) {
        guard let device = videoInput?.device, (try? device.lockForConfiguration()) != nil else { return }
        if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(mode) {
            device.focusPointOfInterest = p
            device.focusMode = mode
        }
        if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(exposure) {
            device.exposurePointOfInterest = p
            device.exposureMode = exposure
        }
        device.isSubjectAreaChangeMonitoringEnabled = monitorChanges
        device.unlockForConfiguration()
    }

    /// Zoom 1x...5x (giới hạn theo thiết bị).
    func setZoom(_ factor: CGFloat) {
        sessionQueue.async {
            guard let device = self.videoInput?.device, (try? device.lockForConfiguration()) != nil else { return }
            let maxZoom = min(device.activeFormat.videoMaxZoomFactor, 5)
            let z = min(max(factor, 1), maxZoom)
            device.videoZoomFactor = z
            device.unlockForConfiguration()
            DispatchQueue.main.async { self.zoomFactor = z }
        }
    }

    // MARK: - Chụp ảnh

    func capturePhoto(flash: FlashMode = .off, fast: Bool = false) {
        flashTrigger += 1
        sessionQueue.async {
            let photoSettings = AVCapturePhotoSettings()
            photoSettings.photoQualityPrioritization = fast ? .speed : .balanced
            if self.currentPosition == .back {
                let wanted: AVCaptureDevice.FlashMode = flash == .on ? .on : (flash == .auto ? .auto : .off)
                if self.photoCaptureOutput.supportedFlashModes.contains(wanted) {
                    photoSettings.flashMode = wanted
                }
            }
            self.photoCaptureOutput.capturePhoto(with: photoSettings, delegate: self)
        }
    }

    // MARK: - Chụp liên tục (giữ nút chụp)

    func startBurst() {
        guard !isBursting, !isRecording else { return }
        isBursting = true
        burstCount = 0
        burstTick()
        burstTimer = Timer.scheduledTimer(withTimeInterval: BurstPolicy.interval, repeats: true) { [weak self] _ in
            self?.burstTick()
        }
    }

    func stopBurst() {
        burstTimer?.invalidate()
        burstTimer = nil
        isBursting = false
    }

    private func burstTick() {
        guard BurstPolicy.shouldContinue(taken: burstCount) else { stopBurst(); return }
        burstCount += 1
        capturePhoto(flash: .off, fast: true)
    }

    /// Đèn pin (camera sau) – dùng khi quay video với flash Bật.
    func setTorch(_ on: Bool) {
        sessionQueue.async {
            guard let device = self.videoInput?.device, device.hasTorch,
                  (try? device.lockForConfiguration()) != nil else { return }
            if on, device.isTorchModeSupported(.on) {
                try? device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
        }
    }

    // MARK: - Quay video

    func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        isPaused = false
        recordingDuration = 0
        recordingLimit = AppPreferences.maxRecordSeconds
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, !self.isPaused else { return }
            self.recordingDuration += 0.1
            if RecordingLimit.shouldStop(elapsed: self.recordingDuration, limit: self.recordingLimit) {
                self.stopRecording()
            }
        }
        dataQueue.async { self.wantsRecording = true }
    }

    /// Tạm dừng / tiếp tục quay (video ghép liền, không có đoạn trống).
    func togglePause() {
        guard isRecording else { return }
        isPaused.toggle()
        let paused = isPaused
        dataQueue.async {
            if paused { self.recorder?.pause() } else { self.recorder?.resume() }
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        isPaused = false
        setTorch(false)
        timer?.invalidate()
        timer = nil
        dataQueue.async {
            self.wantsRecording = false
            guard let recorder = self.recorder else { return }
            self.recorder = nil
            recorder.finish { url in
                DispatchQueue.main.async {
                    if let tempURL = url {
                        // Giữ bản quay trong thư viện app (file tạm có thể bị dọn)
                        let saved = MainActor.assumeIsolated {
                            (try? CaptureStore.shared.addVideo(from: tempURL))?.url
                        } ?? tempURL
                        if saved != tempURL { try? FileManager.default.removeItem(at: tempURL) }
                        if AppPreferences.autoSaveVideo {
                            Task { try? await PhotoLibrary.saveVideo(at: saved) }
                        }
                        self.recordedVideo = VideoItem(url: saved, isFreshRecording: true)
                    } else {
                        self.message = "Video quá ngắn hoặc ghi bị lỗi."
                    }
                }
            }
        }
    }
}

// MARK: - Luồng khung hình

extension CameraManager: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        if output === audioOutput {
            recorder?.appendAudio(sampleBuffer)
            return
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let full = CIImage(cvPixelBuffer: pixelBuffer)
        frameExtentBox.value = full.extent
        let crop = aspectBox.value.cropRect(for: full.extent)
        let source = full.cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))

        let processed: CIImage
        if originalBox.value {
            processed = source
        } else {
            let faces = faceTracker.faces(for: pixelBuffer).map { $0.translated(dx: -crop.minX, dy: -crop.minY) }
            let thermal = ProcessInfo.processInfo.thermalState
            let settings = settingsBox.value.throttled(for: thermal)
            var personMask: CIImage?
            if settings.bokeh > 0.01, let m = segmentationTracker.mask(for: pixelBuffer) {
                personMask = PersonSegmenter.scaled(m, to: full.extent)
                    .cropped(to: crop)
                    .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
            }
            processed = engine.apply(to: source, settings: settings, faces: faces, personMask: personMask)
            if thermal.rawValue >= ProcessInfo.ThermalState.serious.rawValue, !thermalWarned {
                thermalWarned = true
                DispatchQueue.main.async { self.message = "Máy đang nóng – tạm giảm bớt hiệu ứng để camera mượt hơn." }
            } else if thermal == .nominal {
                thermalWarned = false
            }
        }
        renderer.update(processed)

        // Cười để chụp: đọc cài đặt thưa thớt, phát hiện trên ảnh gốc (chưa làm đẹp)
        smileCheckCount += 1
        if smileCheckCount % 8 == 0, AppPreferences.smileShutter, !wantsRecording, recorder == nil,
           smileDetector.process(source, now: time.seconds) {
            DispatchQueue.main.async {
                guard !self.isRecording, !self.isBursting else { return }
                self.capturePhoto(flash: .off)   // nháy màn hình như chụp thường
            }
        }

        if wantsRecording, recorder == nil {
            let size = processed.extent.size
            do {
                recorder = try VideoRecorder(size: size, context: engine.context, includeAudio: hasAudio,
                                             codec: AppPreferences.videoCodec, fps: AppPreferences.videoFPS)
            } catch {
                wantsRecording = false
                DispatchQueue.main.async {
                    self.message = "Không thể bắt đầu quay: \(error.localizedDescription)"
                    self.stopRecording()
                }
            }
        }
        recorder?.appendVideo(processed, at: time)
    }
}

// MARK: - Ảnh chụp

extension CameraManager: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil, let data = photo.fileDataRepresentation(),
              let raw = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            DispatchQueue.main.async { self.message = "Chụp ảnh thất bại." }
            return
        }
        let crop = aspectBox.value.cropRect(for: raw.extent)
        let image = raw.cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
        let settings = settingsBox.value
        let original = originalBox.value
        let engine = self.engine

        DispatchQueue.global(qos: .userInitiated).async {
            let rendered = original
                ? engine.render(image, settings: .off, faces: [])
                : engine.render(image, settings: settings)
            guard let rendered else { return }
            let mark = Watermark.content(mode: AppPreferences.watermarkMode,
                                         custom: AppPreferences.watermarkText, date: Date())
            let result = Watermark.apply(mark, to: rendered)
            DispatchQueue.main.async { self.lastPhoto = result }
            if let jpeg = result.jpegData(compressionQuality: 0.92) {
                Task { @MainActor in try? CaptureStore.shared.addPhoto(data: jpeg) }
            }
            Task {
                do { try await PhotoLibrary.save(image: result) } catch {
                    await MainActor.run { self.message = error.localizedDescription }
                }
            }
        }
    }
}

/// Trạng thái nội bộ được đồng bộ bằng sessionQueue / dataQueue / LockedBox,
/// trạng thái UI chỉ đổi trên main thread.
extension CameraManager: @unchecked Sendable {}

/// Nhịp chụp liên tục.
enum BurstPolicy {
    static let interval: TimeInterval = 0.25   // 4 ảnh/giây
    static let maxCount = 30

    static func shouldContinue(taken: Int) -> Bool { taken < maxCount }
}
