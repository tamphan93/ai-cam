import SwiftUI

/// Thanh chọn đoạn [lower, upper] với 2 tay nắm, nền là dải thumbnail.
struct RangeSlider: View {
    @Binding var lower: Double
    @Binding var upper: Double
    let bounds: ClosedRange<Double>
    var minSpan: Double = 0.2
    var maxSpan: Double = .infinity
    var thumbnails: [UIImage] = []
    var onEditing: (Double) -> Void = { _ in }

    private let handleWidth: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width - handleWidth * 2
            let span = max(bounds.upperBound - bounds.lowerBound, 0.0001)
            let x0 = CGFloat((lower - bounds.lowerBound) / span) * width
            let x1 = CGFloat((upper - bounds.lowerBound) / span) * width

            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    ForEach(Array(thumbnails.enumerated()), id: \.offset) { _, img in
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(width: width / CGFloat(max(thumbnails.count, 1)), height: 52)
                            .clipped()
                    }
                }
                .frame(width: width, height: 52, alignment: .leading)
                .background(Color(white: 0.2))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .offset(x: handleWidth)

                // Phủ tối phần ngoài đoạn chọn
                Rectangle().fill(.black.opacity(0.6))
                    .frame(width: max(x0, 0), height: 52).offset(x: handleWidth)
                Rectangle().fill(.black.opacity(0.6))
                    .frame(width: max(width - x1, 0), height: 52).offset(x: handleWidth + x1)

                // Khung đoạn chọn
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.yellow, lineWidth: 3)
                    .frame(width: max(x1 - x0, 0) + handleWidth * 2, height: 56)
                    .offset(x: x0)

                handle.offset(x: x0)
                    .gesture(DragGesture().onChanged { v in
                        let t = bounds.lowerBound + Double((v.location.x - handleWidth / 2) / width) * span
                        lower = min(max(t, bounds.lowerBound, upper - maxSpan), upper - minSpan)
                        onEditing(lower)
                    })
                handle.offset(x: x1 + handleWidth)
                    .gesture(DragGesture().onChanged { v in
                        let t = bounds.lowerBound + Double((v.location.x - handleWidth * 1.5) / width) * span
                        upper = max(min(t, bounds.upperBound, lower + maxSpan), lower + minSpan)
                        onEditing(upper)
                    })
            }
        }
        .frame(height: 56)
    }

    private var handle: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color.yellow)
            .frame(width: handleWidth, height: 56)
            .overlay(Capsule().fill(.black.opacity(0.5)).frame(width: 3, height: 18))
            .contentShape(Rectangle().inset(by: -10))
    }
}
