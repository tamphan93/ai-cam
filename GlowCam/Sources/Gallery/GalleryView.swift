import PhotosUI
import SwiftUI

/// Lưới ảnh/video đã chụp trong app.
@MainActor
struct GalleryView: View {
    @State private var store = CaptureStore.shared
    @State private var openedVideo: VideoItem?
    @State private var openedPhoto: CaptureItem?
    @State private var filter: Filter = .all
    @State private var photoPick: PhotosPickerItem?
    @State private var editingImage: ImageItem?
    @State private var selecting = false
    @State private var selected: Set<URL> = []
    @State private var confirmDelete = false
    @State private var collageImages: CollageImages?
    @State private var toast: String?
    @State private var isWorking = false
    @State private var sort: GallerySort = .newest
    @Environment(\.dismiss) private var dismiss

    struct CollageImages: Identifiable {
        let id = UUID()
        let images: [UIImage]
    }

    private var selectedItems: [CaptureItem] { store.items.filter { selected.contains($0.id) } }

    enum Filter: String, CaseIterable { case all = "Tất cả", photo = "Ảnh", video = "Video" }

    private var shown: [CaptureItem] {
        let base: [CaptureItem]
        switch filter {
        case .all: base = store.items
        case .photo: base = store.items.filter { $0.kind == .photo }
        case .video: base = store.items.filter { $0.kind == .video }
        }
        return sort.sorted(base) { MediaInfo.fileSize($0.url) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if shown.isEmpty {
                    ContentUnavailableView("Chưa có gì", systemImage: "photo.on.rectangle.angled",
                                           description: Text("Ảnh và video chụp bằng GlowCam sẽ hiện ở đây. Bấm biểu tượng ở góc trên để làm đẹp ảnh có sẵn trong ứng dụng Ảnh."))
                } else {
                    ScrollView {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                            ForEach(shown) { item in
                                GalleryCell(item: item)
                                    .overlay(alignment: .topTrailing) {
                                        if selecting {
                                            Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                                .font(.title3)
                                                .foregroundStyle(.white, Color.accentColor)
                                                .shadow(radius: 2)
                                                .padding(6)
                                        }
                                    }
                                    .opacity(selecting && !selected.contains(item.id) ? 0.7 : 1)
                                    .onTapGesture {
                                        if selecting {
                                            if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) }
                                        } else {
                                            open(item)
                                        }
                                    }
                                    .contextMenu {
                                        ShareLink(item: item.url) { Label("Chia sẻ", systemImage: "square.and.arrow.up") }
                                        Button(role: .destructive) { store.delete(item) } label: {
                                            Label("Xoá", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Thư viện GlowCam")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if selecting {
                        Button("Huỷ") { selecting = false; selected.removeAll() }
                    } else {
                        Button("Đóng") { dismiss() }
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !selecting {
                        Menu {
                            Picker("Sắp xếp", selection: $sort) {
                                ForEach(GallerySort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                        }
                        .accessibilityLabel("Sắp xếp")
                        PhotosPicker(selection: $photoPick, matching: .images) {
                            Image(systemName: "photo.badge.plus")
                        }
                        .accessibilityLabel("Sửa ảnh từ ứng dụng Ảnh")
                    }
                    if !store.items.isEmpty {
                        Button(selecting ? (selected.count == shown.count ? "Bỏ chọn" : "Chọn hết") : "Chọn") {
                            if !selecting {
                                selecting = true
                            } else if selected.count == shown.count {
                                selected.removeAll()
                            } else {
                                selected = Set(shown.map(\.id))
                            }
                        }
                    }
                }
                ToolbarItem(placement: .principal) {
                    Picker("Lọc", selection: $filter) {
                        ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if selecting { selectionBar }
        }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast).padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.8), in: Capsule())
                    .padding(.top, 60)
            }
        }
        .confirmationDialog("Xoá \(selected.count) mục khỏi thư viện GlowCam?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Xoá", role: .destructive) {
                store.delete(selectedItems)
                selected.removeAll()
                selecting = false
            }
        }
        .fullScreenCover(item: $collageImages) { CollageView(images: $0.images) }
        .preferredColorScheme(.dark)
        .fullScreenCover(item: $openedVideo) { FramePickerView(item: $0) }
        .fullScreenCover(item: $openedPhoto) { CapturedPhotoView(item: $0) }
        .fullScreenCover(item: $editingImage) { PhotoEditorView(image: $0.image, initialSettings: .default) }
        .onChange(of: photoPick) { _, item in
            guard let item else { return }
            Task {
                defer { photoPick = nil }
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    editingImage = ImageItem(image: image)
                }
            }
        }
    }

    // MARK: Chọn nhiều

    private var selectionBar: some View {
        let items = selectedItems
        let photos = items.filter { $0.kind == .photo }
        return HStack(spacing: 22) {
            Text("Đã chọn \(items.count)").font(.subheadline.weight(.semibold))
            Spacer()
            if isWorking { ProgressView() }
            ShareLink(items: items.map(\.url)) { Image(systemName: "square.and.arrow.up") }
                .disabled(items.isEmpty)
            Button { Task { await saveToPhotos(items) } } label: { Image(systemName: "square.and.arrow.down") }
                .disabled(items.isEmpty || isWorking)
                .accessibilityLabel("Lưu vào Ảnh")
            Button { makeCollage(photos) } label: { Image(systemName: "square.grid.2x2") }
                .disabled(photos.count < 2)
                .accessibilityLabel("Ghép ảnh")
            Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                .disabled(items.isEmpty)
        }
        .font(.title3)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private func saveToPhotos(_ items: [CaptureItem]) async {
        isWorking = true
        defer { isWorking = false }
        do {
            for item in items {
                switch item.kind {
                case .photo: try await PhotoLibrary.save(imageData: try Data(contentsOf: item.url))
                case .video: try await PhotoLibrary.saveVideo(at: item.url)
                }
            }
            show("Đã lưu \(items.count) mục vào Ảnh")
        } catch {
            show(error.localizedDescription)
        }
    }

    private func makeCollage(_ photos: [CaptureItem]) {
        let images = photos.prefix(9).compactMap { UIImage(contentsOfFile: $0.url.path) }
        guard images.count >= 2 else { return }
        collageImages = CollageImages(images: Array(images))
    }

    private func show(_ text: String) {
        toast = text
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toast == text { toast = nil }
        }
    }

    private func open(_ item: CaptureItem) {
        switch item.kind {
        case .video: openedVideo = VideoItem(url: item.url, isFreshRecording: true)
        case .photo: openedPhoto = item
        }
    }
}

private struct GalleryCell: View {
    let item: CaptureItem
    @State private var thumb: UIImage?

    var body: some View {
        Color(white: 0.15)
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                if let thumb {
                    Image(uiImage: thumb).resizable().scaledToFill()
                }
            }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                if item.kind == .video {
                    Image(systemName: "video.fill").font(.caption)
                        .padding(5)
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                }
            }
            .contentShape(Rectangle())
            .task(id: item.url) { thumb = await ThumbnailCache.shared.thumbnail(for: item) }
    }
}

/// Xem ảnh đã chụp: sửa (làm đẹp thêm), chia sẻ, xoá.
@MainActor
struct CapturedPhotoView: View {
    let item: CaptureItem
    @State private var image: UIImage?
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var info: MediaInfo?
    @State private var showInfo = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(item.date.formatted(date: .abbreviated, time: .shortened))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItemGroup(placement: .bottomBar) {
                    ShareLink(item: item.url) { Image(systemName: "square.and.arrow.up") }
                    Spacer()
                    Button { editing = true } label: { Label("Sửa", systemImage: "wand.and.stars") }
                        .disabled(image == nil)
                    Spacer()
                    Button { showInfo = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel("Thông tin")
                    Spacer()
                    Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                }
            }
            .confirmationDialog("Xoá ảnh này khỏi thư viện GlowCam?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Xoá", role: .destructive) {
                    CaptureStore.shared.delete(item)
                    dismiss()
                }
            } message: {
                Text("Bản đã lưu trong ứng dụng Ảnh không bị ảnh hưởng.")
            }
            .sheet(isPresented: $showInfo) {
                List {
                    LabeledContent("Ngày chụp", value: item.date.formatted(date: .long, time: .shortened))
                    LabeledContent("Độ phân giải", value: MediaInfo.resolutionText(info?.pixelSize))
                    LabeledContent("Dung lượng", value: ByteCountFormatter.string(fromByteCount: info?.bytes ?? 0, countStyle: .file))
                    LabeledContent("Tên file", value: item.url.lastPathComponent)
                }
                .presentationDetents([.medium])
                .task { info = await MediaInfo.load(item) }
            }
        }
        .preferredColorScheme(.dark)
        .task { image = UIImage(contentsOfFile: item.url.path) }
        .fullScreenCover(isPresented: $editing) {
            if let image { PhotoEditorView(image: image, initialSettings: .off) }
        }
    }
}
