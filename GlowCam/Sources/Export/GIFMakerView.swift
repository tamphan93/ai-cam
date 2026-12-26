import AVFoundation
import SwiftUI
import UIKit

/// Hiển thị ảnh động (UIImageView vì SwiftUI Image không phát animation).
struct AnimatedImageView: UIViewRepresentable {
    let image: UIImage?

    func makeUIView(context: Context) -> UIImageView {
        let v = UIImageView()
        v.contentMode = .scaleAspectFit
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return v
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {
        uiView.image = image
    }
}

/// Tạo GIF từ một đoạn video (tối đa 6 giây).
@MainActor
struct GIFMakerView: View {
    let url: URL
    let duration: Double
    let thumbnails: [UIImage]
    @Environment(\.dismiss) private var dismiss

    @State private var start: Double
    @State private var end: Double
    @State private var fps: Double = 12
    @State private var boomerang = false
    @State private var width: CGFloat = 480
    @State private var preview: UIImage?
    @State private var gifData: Data?
    @State private var frames: [CGImage] = []
    @State private var isWorking = false
    @State private var toast: String?

    init(url: URL, duration: Double, currentTime: Double, thumbnails: [UIImage]) {
        self.url = url
        self.duration = duration
        self.thumbnails = thumbnails
        let r = GIFPlan.clampRange(start: currentTime, end: currentTime + 2, duration: duration)
        _start = State(initialValue: r.lowerBound)
        _end = State(initialValue: r.upperBound)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    AnimatedImageView(image: preview)
                    if isWorking { ProgressView().scaleEffect(1.4) }
                    if preview == nil, !isWorking {
                        Text("Chọn đoạn rồi bấm Xem trước").foregroundStyle(.secondary)
                    }
                    if let toast {
                        VStack {
                            Text(toast).padding(.horizontal, 14).padding(.vertical, 8)
                                .background(.black.opacity(0.75), in: Capsule())
                            Spacer()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("\(TimeFormat.precise(start)) → \(TimeFormat.precise(end))")
                            .font(.caption.monospacedDigit())
                        Spacer()
                        Text(String(format: "%.1fs · tối đa %.0fs", end - start, GIFPlan.maxDuration))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    RangeSlider(lower: $start, upper: $end, bounds: 0...max(duration, 0.2),
                                minSpan: 0.3, maxSpan: GIFPlan.maxDuration, thumbnails: thumbnails)

                    Picker("Tốc độ", selection: $fps) {
                        Text("8 fps").tag(8.0)
                        Text("12 fps").tag(12.0)
                        Text("15 fps").tag(15.0)
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Toggle("Boomerang", isOn: $boomerang).fixedSize()
                        Spacer()
                        Picker("Kích thước", selection: $width) {
                            Text("Nhỏ").tag(CGFloat(320))
                            Text("Vừa").tag(CGFloat(480))
                            Text("Lớn").tag(CGFloat(720))
                        }
                    }

                    HStack(spacing: 12) {
                        Button { Task { await build() } } label: {
                            Label("Xem trước", systemImage: "play.rectangle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(isWorking)

                        Button { Task { await save() } } label: {
                            Label("Lưu GIF", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isWorking)
                    }
                    if let file = gifFileURL {
                        ShareLink(item: file) {
                            Label("Chia sẻ GIF", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical)
            .navigationTitle("Tạo GIF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Đóng") { dismiss() } } }
            .onChange(of: settingsKey) { _, _ in gifData = nil }
        }
        .preferredColorScheme(.dark)
    }

    private var settingsKey: String { "\(start)-\(end)-\(fps)-\(boomerang)-\(width)" }

    @State private var gifFileURL: URL?

    /// Lấy khung + mã hoá GIF + ảnh xem trước.
    private func build() async {
        isWorking = true
        defer { isWorking = false }
        let range = GIFPlan.clampRange(start: start, end: end, duration: duration)
        let times = GIFPlan.times(range: range, fps: fps)
        let url = self.url, maxW = width, fps = self.fps, boomerang = self.boomerang

        let result: (Data?, [CGImage]) = await Task.detached(priority: .userInitiated) {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxW, height: maxW)
            let tol = CMTime(seconds: 0.5 / fps, preferredTimescale: 600)
            generator.requestedTimeToleranceBefore = tol
            generator.requestedTimeToleranceAfter = tol
            var images: [CGImage] = []
            for t in times {
                if let r = try? await generator.image(at: CMTime(seconds: t, preferredTimescale: 600)) {
                    images.append(r.image)
                }
            }
            let ordered = GIFPlan.order(count: images.count, boomerang: boomerang).map { images[$0] }
            return (GIFEncoder.encode(ordered, frameDelay: 1 / fps), ordered)
        }.value

        guard let data = result.0 else { show("Không tạo được GIF"); return }
        gifData = data
        frames = result.1
        preview = UIImage.animatedImage(with: frames.map { UIImage(cgImage: $0) },
                                        duration: Double(frames.count) / fps)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("GlowCam-\(UUID().uuidString.prefix(8)).gif")
        try? data.write(to: file)
        gifFileURL = file
    }

    private func save() async {
        if gifData == nil { await build() }
        guard let data = gifData else { return }
        do {
            try await PhotoLibrary.save(imageData: data)
            show("Đã lưu GIF (\(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)))")
        } catch {
            show(error.localizedDescription)
        }
    }

    private func show(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toast == text { toast = nil }
        }
    }
}
