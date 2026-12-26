import AVFoundation
import SwiftUI

/// Cắt video: chọn đoạn, xem lặp lại trong đoạn, xuất / lưu / chia sẻ.
@MainActor
struct TrimView: View {
    let url: URL
    let duration: Double
    let thumbnails: [UIImage]
    var onUseClip: ((URL) -> Void)?
    @Environment(\.dismiss) private var dismiss

    @State private var player: AVPlayer
    @State private var start: Double = 0
    @State private var end: Double
    @State private var mute = false
    @State private var speed: Double = 1
    @State private var isExporting = false
    @State private var exported: URL?
    @State private var toast: String?
    @State private var observer: Any?

    init(url: URL, duration: Double, thumbnails: [UIImage], onUseClip: ((URL) -> Void)? = nil) {
        self.url = url
        self.duration = duration
        self.thumbnails = thumbnails
        self.onUseClip = onUseClip
        _player = State(initialValue: AVPlayer(url: url))
        _end = State(initialValue: duration)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                PlayerView(player: player)
                    .overlay(alignment: .top) {
                        if let toast {
                            Text(toast).padding(.horizontal, 14).padding(.vertical, 8)
                                .background(.black.opacity(0.75), in: Capsule()).padding(.top, 8)
                        }
                    }
                    .onTapGesture { player.rate == 0 ? playRange() : player.pause() }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("\(TimeFormat.precise(start)) → \(TimeFormat.precise(end))")
                            .font(.caption.monospacedDigit())
                        Spacer()
                        Text("Độ dài \(TimeFormat.precise((end - start) / speed))").font(.caption).foregroundStyle(.secondary)
                    }
                    RangeSlider(lower: $start, upper: $end, bounds: 0...max(duration, 0.3),
                                minSpan: 0.3, thumbnails: thumbnails) { t in
                        player.pause()
                        player.seek(to: CMTime(seconds: t, preferredTimescale: 600),
                                    toleranceBefore: .zero, toleranceAfter: .zero)
                    }
                    HStack {
                        Text("Tốc độ").font(.subheadline)
                        Picker("Tốc độ", selection: $speed) {
                            ForEach(VideoTrimmer.speeds, id: \.self) { s in
                                Text(s == 1 ? "1x" : String(format: "%gx", s)).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    Toggle("Tắt tiếng", isOn: $mute)

                    HStack(spacing: 12) {
                        Button { playRange() } label: {
                            Label("Phát đoạn", systemImage: "play.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button { Task { await exportAndSave() } } label: {
                            Group {
                                if isExporting { ProgressView() } else {
                                    Label("Lưu đoạn cắt", systemImage: "scissors")
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isExporting)
                    }
                    if let exported {
                        HStack {
                            ShareLink(item: exported) { Label("Chia sẻ", systemImage: "square.and.arrow.up") }
                            Spacer()
                            if let onUseClip {
                                Button {
                                    onUseClip(exported)
                                    dismiss()
                                } label: { Label("Chọn ảnh từ đoạn này", systemImage: "film.stack") }
                            }
                        }
                        .font(.subheadline)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical)
            .navigationTitle("Cắt video")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Đóng") { dismiss() } } }
            .onChange(of: "\(start)-\(end)-\(mute)-\(speed)") { _, _ in exported = nil }
        }
        .preferredColorScheme(.dark)
        .onAppear(perform: installLoop)
        .onDisappear {
            player.pause()
            if let observer { player.removeTimeObserver(observer) }
        }
    }

    /// Phát lặp trong đoạn đã chọn.
    private func installLoop() {
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { time in
            MainActor.assumeIsolated {
                if player.rate > 0, time.seconds >= end {
                    player.seek(to: CMTime(seconds: start, preferredTimescale: 600),
                                toleranceBefore: .zero, toleranceAfter: .zero)
                }
            }
        }
    }

    private func playRange() {
        player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        player.playImmediately(atRate: Float(speed))
    }

    private func exportAndSave() async {
        player.pause()
        isExporting = true
        defer { isExporting = false }
        do {
            let out = try await VideoTrimmer.trim(url: url, start: start, end: end, mute: mute, speed: speed)
            exported = out
            try await PhotoLibrary.saveVideo(at: out)
            show("Đã lưu đoạn cắt vào Ảnh")
        } catch {
            show(error.localizedDescription)
        }
    }

    private func show(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            if toast == text { toast = nil }
        }
    }
}
