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

    /// Giữ nút "so sánh" để xem ảnh gốc.
    var showOriginal: Bool {
        get { access(keyPath: \.showOriginal); return originalBox.value }
        set { withMutation(keyPath: \.showOriginal) { originalBox.value = newValue } }
    }

    // MARK: Nội bộ
    let renderer = PreviewRenderer()
    private let settingsBox = LockedBox(BeautySettings.load())
    private let originalBox = LockedBox(false)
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
    // Chỉ truy cập trên dataQueue:
    @ObservationIgnored private var wantsRecording = false
    @ObservationIgnored private var recorder: VideoRecorder?
    @ObservationIgnored private var timer: Timer?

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
                connection.isVideoMirrored = (currentPosition == .front)
            }
        }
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
            self.updateConnections()
            self.session.commitConfiguration()
        }
    }

    // MARK: - Chụp ảnh

    func capturePhoto() {
        flashTrigger += 1
        sessionQueue.async {
            let photoSettings = AVCapturePhotoSettings()
            photoSettings.photoQualityPrioritization = .balanced
            self.photoCaptureOutput.capturePhoto(with: photoSettings, delegate: self)
        }
    }

    // MARK: - Quay video

    func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        recordingDuration = 0
        let start = Date()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.recordingDuration = Date().timeIntervalSince(start)
        }
        dataQueue.async { self.wantsRecording = true }
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        timer?.invalidate()
        timer = nil
        dataQueue.async {
            self.wantsRecording = false
            guard let recorder = self.recorder else { return }
            self.recorder = nil
            recorder.finish { url in
                DispatchQueue.main.async {
                    if let url {
                        self.recordedVideo = VideoItem(url: url, isFreshRecording: true)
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
        let source = CIImage(cvPixelBuffer: pixelBuffer)

        let processed: CIImage
        if originalBox.value {
            processed = source
        } else {
            let faces = faceTracker.faces(for: pixelBuffer)
            processed = engine.apply(to: source, settings: settingsBox.value, faces: faces)
        }
        renderer.update(processed)

        if wantsRecording, recorder == nil {
            let size = CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer))
            do {
                recorder = try VideoRecorder(size: size, context: engine.context, includeAudio: hasAudio)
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
        let image = raw.transformed(by: CGAffineTransform(translationX: -raw.extent.minX, y: -raw.extent.minY))
        let settings = settingsBox.value
        let original = originalBox.value
        let engine = self.engine

        DispatchQueue.global(qos: .userInitiated).async {
            let result = original
                ? engine.render(image, settings: .off, faces: [])
                : engine.render(image, settings: settings)
            guard let result else { return }
            DispatchQueue.main.async { self.lastPhoto = result }
            Task {
                do { try await PhotoLibrary.save(image: result) } catch {
                    await MainActor.run { self.message = error.localizedDescription }
                }
            }
        }
    }
}
