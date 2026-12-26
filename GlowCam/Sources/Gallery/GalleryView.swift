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
    @Environment(\.dismiss) private var dismiss

    enum Filter: String, CaseIterable { case all = "Tất cả", photo = "Ảnh", video = "Video" }

    private var shown: [CaptureItem] {
        switch filter {
        case .all: return store.items
        case .photo: return store.items.filter { $0.kind == .photo }
        case .video: return store.items.filter { $0.kind == .video }
        }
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
                                    .onTapGesture { open(item) }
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
                ToolbarItem(placement: .topBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(selection: $photoPick, matching: .images) {
                        Image(systemName: "photo.badge.plus")
                    }
                    .accessibilityLabel("Sửa ảnh từ ứng dụng Ảnh")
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
        }
        .preferredColorScheme(.dark)
        .task { image = UIImage(contentsOfFile: item.url.path) }
        .fullScreenCover(isPresented: $editing) {
            if let image { PhotoEditorView(image: image, initialSettings: .off) }
        }
    }
}
