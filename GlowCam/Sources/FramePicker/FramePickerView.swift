import SwiftUI

/// Chọn ảnh từ video: tua từng khung, lấy nhiều khung, gợi ý khung đẹp bằng AI,
/// rồi sửa/lưu từng ảnh.
@MainActor
struct FramePickerView: View {
    let item: VideoItem
    @State private var model: FramePickerModel
    @State private var editing: PickedFrame?
    @State private var showCollage = false
    @State private var showGIF = false
    @State private var showTrim = false
    @State private var clip: VideoItem?
    @Environment(\.dismiss) private var dismiss

    init(item: VideoItem) {
        self.item = item
        _model = State(initialValue: FramePickerModel(url: item.url))
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            PlayerView(player: model.player)
                .overlay(alignment: .center) {
                    if !model.isPlaying {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(.white.opacity(0.8))
                            .allowsHitTesting(false)
                    }
                }
                .onTapGesture { model.togglePlay() }
                .overlay(alignment: .top) { toastView }

            VStack(spacing: 14) {
                timeInfo
                scrubber
                controls
                suggestionsSection
                pickedTray
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color(white: 0.08))
        }
        .background(.black)
        .foregroundStyle(.white)
        .task { await model.load() }
        .onDisappear { model.teardown() }
        .fullScreenCover(isPresented: $showTrim) {
            TrimView(url: item.url, duration: model.duration, thumbnails: model.thumbnails) { url in
                // Mở màn chọn ảnh mới cho đoạn đã cắt sau khi màn cắt đóng
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    clip = VideoItem(url: url, isFreshRecording: item.isFreshRecording)
                }
            }
        }
        .fullScreenCover(item: $clip) { c in
            FramePickerView(item: c)
        }
        .fullScreenCover(isPresented: $showGIF) {
            GIFMakerView(url: item.url, duration: model.duration, currentTime: model.currentTime,
                         thumbnails: model.thumbnails)
        }
        .fullScreenCover(isPresented: $showCollage) {
            CollageView(images: model.picked.map(\.image))
        }
        .fullScreenCover(item: $editing) { frame in
            PhotoEditorView(image: frame.image,
                            initialSettings: item.isFreshRecording ? .off : .default)
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).padding(10)
            }
            Spacer()
            Text("Chọn ảnh từ video").font(.headline)
            Spacer()
            Menu {
                if item.isFreshRecording {
                    Button { Task { await model.saveVideo() } } label: {
                        Label("Lưu video vào Ảnh", systemImage: "square.and.arrow.down")
                    }
                }
                Button { model.player.pause(); showTrim = true } label: {
                    Label("Cắt video", systemImage: "scissors")
                }
                Button { model.player.pause(); showGIF = true } label: {
                    Label("Tạo GIF từ đoạn video", systemImage: "photo.stack")
                }
                ShareLink(item: item.url) { Label("Chia sẻ video", systemImage: "square.and.arrow.up") }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3).padding(10)
            }
        }
        .padding(.horizontal, 6)
    }

    // MARK: Thông tin thời gian

    private var timeInfo: some View {
        HStack {
            Text(TimeFormat.precise(model.currentTime))
                .font(.subheadline.monospacedDigit().weight(.semibold))
            Text("/ \(TimeFormat.precise(model.duration))")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            Spacer()
            Text("Khung #\(model.frameIndex) · \(Int(model.frameRate.rounded())) fps")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Thanh tua với thumbnail

    private var scrubber: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let progress = model.duration > 0 ? model.currentTime / model.duration : 0
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    if model.thumbnails.isEmpty {
                        Rectangle().fill(Color(white: 0.2))
                    } else {
                        ForEach(Array(model.thumbnails.enumerated()), id: \.offset) { _, img in
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(width: width / CGFloat(model.thumbnails.count), height: 56)
                                .clipped()
                        }
                    }
                }
                .frame(width: width, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                // Đánh dấu khung đã lấy / gợi ý
                ForEach(model.suggestions) { s in
                    marker(at: s.time, width: width, color: .yellow)
                }
                ForEach(model.picked) { p in
                    marker(at: p.time, width: width, color: .accentColor)
                }

                // Đầu phát
                RoundedRectangle(cornerRadius: 2)
                    .fill(.white)
                    .frame(width: 4, height: 66)
                    .shadow(radius: 2)
                    .offset(x: max(0, min(width - 4, width * progress - 2)))
            }
            .frame(height: 66)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if model.isPlaying { model.togglePlay() }
                        model.isScrubbing = true
                        let ratio = min(max(value.location.x / width, 0), 1)
                        model.seek(to: ratio * model.duration)
                    }
                    .onEnded { _ in model.isScrubbing = false }
            )
        }
        .frame(height: 66)
    }

    private func marker(at time: Double, width: CGFloat, color: Color) -> some View {
        let x = model.duration > 0 ? width * time / model.duration : 0
        return Circle().fill(color).frame(width: 7, height: 7)
            .offset(x: x - 3.5, y: 36)
    }

    // MARK: Điều khiển

    private var controls: some View {
        HStack(spacing: 18) {
            Button { model.step(frames: -1) } label: {
                Image(systemName: "backward.frame.fill").font(.title2)
            }
            Button { model.togglePlay() } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill").font(.title2)
                    .frame(width: 30)
            }
            Button { model.step(frames: 1) } label: {
                Image(systemName: "forward.frame.fill").font(.title2)
            }

            Spacer()

            Button { Task { await model.snapToSharpest() } } label: {
                if model.isSearchingSharp {
                    ProgressView().tint(.white).frame(width: 30)
                } else {
                    Image(systemName: "scope").font(.title2)
                }
            }
            .disabled(model.isSearchingSharp)
            .accessibilityLabel("Tìm khung nét nhất gần đây")

            Menu {
                Section("Chụp liên tục từ vị trí này") {
                    Button("10 khung liên tiếp") { Task { await model.extractBurst(count: 10, stride: 1) } }
                    Button("10 khung, cách 3 khung") { Task { await model.extractBurst(count: 10, stride: 3) } }
                }
                Section("Chia đều cả video") {
                    ForEach([5, 10, 20], id: \.self) { n in
                        Button("\(n) khung") { Task { await model.extractEvenly(count: n) } }
                    }
                }
            } label: {
                if let p = model.batchProgress {
                    ProgressView(value: p).progressViewStyle(.circular).tint(.white)
                        .frame(width: 30)
                } else {
                    Image(systemName: "square.stack.3d.down.right").font(.title2)
                }
            }
            .disabled(model.batchProgress != nil)
            .accessibilityLabel("Tách nhiều khung")

            Button { Task { await model.captureCurrentFrame() } } label: {
                HStack(spacing: 6) {
                    if model.isCapturing {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "camera.viewfinder")
                    }
                    Text("Lấy khung này").fontWeight(.semibold)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Color.accentColor, in: Capsule())
            }
            .disabled(model.isCapturing)
        }
    }

    // MARK: Gợi ý AI

    private var suggestionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { model.analyze() } label: {
                    Label(model.isAnalyzing ? "Đang phân tích…" : "Gợi ý khung đẹp", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.yellow)
                }
                .disabled(model.isAnalyzing)
                if model.isAnalyzing {
                    ProgressView(value: model.analyzeProgress).tint(.yellow).frame(maxWidth: 120)
                }
                Spacer()
            }
            if !model.suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.suggestions) { s in
                            suggestionCell(s)
                        }
                    }
                }
            }
        }
    }

    private func suggestionCell(_ s: FrameExtractor.Suggestion) -> some View {
        Button { model.seek(to: s.time) } label: {
            Image(uiImage: s.thumbnail).resizable().scaledToFill()
                .frame(width: 64, height: 84).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .bottomLeading) {
                    Text("\(Int(s.score * 100))")
                        .font(.caption2.bold())
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.yellow, in: Capsule())
                        .foregroundStyle(.black)
                        .padding(4)
                }
                .overlay(alignment: .topTrailing) {
                    Button { Task { await model.capture(at: s.time) } } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.white, Color.accentColor)
                    }
                    .padding(2)
                }
        }
    }

    // MARK: Khay ảnh đã lấy

    @ViewBuilder
    private var pickedTray: some View {
        if !model.picked.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Đã lấy (\(model.picked.count)) · chạm để làm đẹp")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        Button { Task { await model.saveAllPicked() } } label: {
                            Label("Lưu tất cả vào Ảnh", systemImage: "square.and.arrow.down")
                        }
                        Button { showCollage = true } label: {
                            Label("Ghép ảnh", systemImage: "square.grid.2x2")
                        }
                        .disabled(model.picked.count < 2)
                        Button(role: .destructive) { model.removeAll() } label: {
                            Label("Bỏ hết", systemImage: "trash")
                        }
                    } label: {
                        Label("Tuỳ chọn", systemImage: "ellipsis.circle")
                            .font(.caption.weight(.semibold))
                    }
                    if model.picked.count >= 2 {
                        Button { showCollage = true } label: {
                            Label("Ghép", systemImage: "square.grid.2x2")
                                .font(.caption.weight(.semibold))
                        }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.picked) { frame in
                            Button { editing = frame } label: {
                                Image(uiImage: frame.image).resizable().scaledToFill()
                                    .frame(width: 64, height: 84).clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor, lineWidth: 2))
                            }
                            .overlay(alignment: .topTrailing) {
                                Button { model.remove(frame) } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.white, .black.opacity(0.6))
                                }
                                .padding(2)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast = model.toast {
            Text(toast)
                .font(.subheadline)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.black.opacity(0.75), in: Capsule())
                .padding(.top, 12)
                .transition(.opacity)
        }
    }
}
