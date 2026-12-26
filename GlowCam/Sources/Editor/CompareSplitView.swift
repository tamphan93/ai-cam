import SwiftUI

/// So sánh trước/sau: kéo vạch chia để xem ảnh gốc (trái) và ảnh đã sửa (phải).
struct CompareSplitView: View {
    let before: UIImage
    let after: UIImage
    @State private var split: CGFloat = 0.5

    var body: some View {
        GeometryReader { geo in
            let rect = CompareSplitView.fitRect(imageSize: after.size, in: geo.size)
            let x = rect.minX + rect.width * split
            ZStack(alignment: .topLeading) {
                Image(uiImage: after).resizable().scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                Image(uiImage: before).resizable().scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: max(x, 0))
                    }
                // Vạch chia + tay nắm
                Rectangle().fill(.white).frame(width: 2, height: rect.height)
                    .offset(x: x - 1, y: rect.minY)
                Image(systemName: "arrow.left.and.right.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.white, .black.opacity(0.5))
                    .offset(x: x - 16, y: rect.midY - 16)
                HStack {
                    tag("Trước")
                    Spacer()
                    tag("Sau")
                }
                .padding(8)
                .frame(width: rect.width)
                .offset(x: rect.minX, y: rect.minY)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                split = CompareSplitView.clampSplit((v.location.x - rect.minX) / max(rect.width, 1))
            })
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text).font(.caption2.bold())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(.black.opacity(0.55), in: Capsule())
            .foregroundStyle(.white)
    }

    /// Vùng ảnh khi scaledToFit trong khung.
    static func fitRect(imageSize: CGSize, in size: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return CGRect(origin: .zero, size: size) }
        let s = min(size.width / imageSize.width, size.height / imageSize.height)
        let w = imageSize.width * s, h = imageSize.height * s
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    static func clampSplit(_ v: CGFloat) -> CGFloat { min(max(v, 0.02), 0.98) }

    /// Chỉ so sánh chia đôi được khi 2 ảnh cùng tỉ lệ (chưa cắt / xoay).
    static func canCompare(_ a: CGSize, _ b: CGSize) -> Bool {
        guard a.height > 0, b.height > 0 else { return false }
        return abs(a.width / a.height - b.width / b.height) < 0.01
    }
}
