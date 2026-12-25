import SwiftUI
import UIKit

enum CollageRenderer {
    /// Ghép ảnh. Ô thứ i lấy ảnh i (lặp lại nếu thiếu).
    static func render(images: [UIImage], layout: CollageLayout, background: UIColor,
                       cellWidth: CGFloat, spacingRatio: CGFloat) -> UIImage? {
        guard let first = images.first, first.size.height > 0 else { return nil }
        // Ô theo tỉ lệ ảnh đầu, nhưng giới hạn để dải 4 không quá dài.
        let cellAspect = min(max(first.size.width / first.size.height, 0.56), 1.78)
        let spacing = cellWidth * spacingRatio
        let size = layout.canvasSize(cellAspect: cellAspect, cellWidth: cellWidth, spacing: spacing)
        let rects = layout.cellRects(cellAspect: cellAspect, cellWidth: cellWidth, spacing: spacing)

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            background.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            for (i, rect) in rects.enumerated() {
                let image = images[i % images.count]
                guard let cg = image.uprightCGImage else { continue }
                let crop = CollageLayout.aspectFillCrop(imageSize: CGSize(width: cg.width, height: cg.height),
                                                        cellAspect: cellAspect)
                guard let piece = cg.cropping(to: crop.integral) else { continue }
                let path = UIBezierPath(roundedRect: rect, cornerRadius: spacing > 0 ? spacing * 0.6 : 0)
                ctx.cgContext.saveGState()
                path.addClip()
                UIImage(cgImage: piece).draw(in: rect)
                ctx.cgContext.restoreGState()
            }
        }
    }
}

extension UIImage {
    /// CGImage đã xoay đúng chiều (vẽ lại nếu imageOrientation khác .up).
    var uprightCGImage: CGImage? {
        if imageOrientation == .up, let cg = cgImage { return cg }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in draw(at: .zero) }.cgImage
    }
}

/// Ghép các khung đã lấy thành 1 ảnh (photobooth / lưới).
@MainActor
struct CollageView: View {
    let images: [UIImage]
    @Environment(\.dismiss) private var dismiss

    @State private var layout: CollageLayout
    @State private var background: CollageBackground = .white
    @State private var spacing = true
    @State private var preview: UIImage?
    @State private var isSaving = false
    @State private var toast: String?

    enum CollageBackground: String, CaseIterable, Identifiable {
        case white, black, pink, cream
        var id: String { rawValue }
        var color: UIColor {
            switch self {
            case .white: return .white
            case .black: return .black
            case .pink: return UIColor(red: 1, green: 0.84, blue: 0.89, alpha: 1)
            case .cream: return UIColor(red: 0.98, green: 0.95, blue: 0.88, alpha: 1)
            }
        }
    }

    init(images: [UIImage]) {
        self.images = images
        let available = CollageLayout.available(for: images.count)
        _layout = State(initialValue: available.last ?? .two)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                ZStack {
                    if let preview {
                        Image(uiImage: preview).resizable().scaledToFit()
                            .shadow(color: .black.opacity(0.4), radius: 8)
                    } else {
                        ProgressView()
                    }
                    if let toast {
                        VStack {
                            Text(toast)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(.black.opacity(0.75), in: Capsule())
                            Spacer()
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(CollageLayout.available(for: images.count)) { l in
                            Button { layout = l } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: l.icon).font(.title2)
                                    Text(l.rawValue).font(.caption2)
                                }
                                .frame(width: 62, height: 56)
                                .foregroundStyle(layout == l ? Color.accentColor : .white)
                                .background(.white.opacity(layout == l ? 0.15 : 0.06),
                                            in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                HStack(spacing: 14) {
                    ForEach(CollageBackground.allCases) { bg in
                        Button { background = bg } label: {
                            Circle().fill(Color(uiColor: bg.color)).frame(width: 28, height: 28)
                                .overlay(Circle().stroke(background == bg ? Color.accentColor : .gray, lineWidth: background == bg ? 3 : 1))
                        }
                    }
                    Spacer()
                    Toggle("Viền", isOn: $spacing).fixedSize()
                }
                .padding(.horizontal)
            }
            .padding(.vertical)
            .background(.black)
            .navigationTitle("Ghép ảnh (\(images.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Đóng") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await save() } } label: {
                        if isSaving { ProgressView() } else { Text("Lưu").bold() }
                    }
                    .disabled(isSaving || preview == nil)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task(id: renderKey) { await renderPreview() }
    }

    private var renderKey: String { "\(layout.rawValue)-\(background.rawValue)-\(spacing)" }

    private func make(cellWidth: CGFloat) async -> UIImage? {
        let images = self.images, layout = self.layout
        let bg = background.color, ratio: CGFloat = spacing ? 0.03 : 0
        return await Task.detached(priority: .userInitiated) {
            CollageRenderer.render(images: images, layout: layout, background: bg,
                                   cellWidth: cellWidth, spacingRatio: ratio)
        }.value
    }

    private func renderPreview() async {
        let img = await make(cellWidth: 360)
        if !Task.isCancelled { preview = img }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        // Ô rộng 1080 px (ảnh gốc từ video 1080p)
        guard let full = await make(cellWidth: 1080) else { return }
        do {
            try await PhotoLibrary.save(image: full)
            show("Đã lưu ảnh ghép vào thư viện")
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
