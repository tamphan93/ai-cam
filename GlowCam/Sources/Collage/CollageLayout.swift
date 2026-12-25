import CoreGraphics

/// Bố cục ghép ảnh (photobooth / lưới).
enum CollageLayout: String, CaseIterable, Identifiable {
    case two = "2 dọc"
    case twoSide = "2 ngang"
    case strip3 = "Dải 3"
    case strip4 = "Dải 4"
    case grid4 = "Lưới 4"
    case grid6 = "Lưới 6"
    case grid9 = "Lưới 9"

    var id: String { rawValue }

    var columns: Int {
        switch self {
        case .two, .strip3, .strip4: return 1
        case .twoSide, .grid4, .grid6: return 2
        case .grid9: return 3
        }
    }

    var rows: Int {
        switch self {
        case .two: return 2
        case .twoSide: return 1
        case .strip3: return 3
        case .strip4: return 4
        case .grid6: return 3
        case .grid4: return 2
        case .grid9: return 3
        }
    }

    var capacity: Int { columns * rows }

    var icon: String {
        switch self {
        case .two: return "rectangle.split.1x2"
        case .twoSide: return "rectangle.split.2x1"
        case .strip3: return "square.split.1x2"
        case .strip4: return "rectangle.grid.1x2"
        case .grid4: return "square.grid.2x2"
        case .grid6: return "rectangle.grid.2x2"
        case .grid9: return "square.grid.3x3"
        }
    }

    /// Kích thước canvas: các ô cùng tỉ lệ `cellAspect` (w/h), rộng `cellWidth`, cách nhau `spacing`
    /// (kể cả viền ngoài).
    func canvasSize(cellAspect: CGFloat, cellWidth: CGFloat, spacing: CGFloat) -> CGSize {
        let cellHeight = cellWidth / max(cellAspect, 0.01)
        return CGSize(width: CGFloat(columns) * cellWidth + CGFloat(columns + 1) * spacing,
                      height: CGFloat(rows) * cellHeight + CGFloat(rows + 1) * spacing)
    }

    /// Hình chữ nhật từng ô (gốc trên-trái), theo thứ tự trái→phải, trên→dưới.
    func cellRects(cellAspect: CGFloat, cellWidth: CGFloat, spacing: CGFloat) -> [CGRect] {
        let cellHeight = cellWidth / max(cellAspect, 0.01)
        var rects: [CGRect] = []
        for r in 0..<rows {
            for c in 0..<columns {
                rects.append(CGRect(x: spacing + CGFloat(c) * (cellWidth + spacing),
                                    y: spacing + CGFloat(r) * (cellHeight + spacing),
                                    width: cellWidth, height: cellHeight))
            }
        }
        return rects
    }

    /// Bố cục dùng được với `count` ảnh.
    static func available(for count: Int) -> [CollageLayout] {
        allCases.filter { $0.capacity <= count }
    }

    /// Vùng cắt aspect-fill của ảnh `imageSize` để lấp ô có tỉ lệ `cellAspect`, toạ độ ảnh.
    static func aspectFillCrop(imageSize: CGSize, cellAspect: CGFloat) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let imageAspect = imageSize.width / imageSize.height
        if imageAspect > cellAspect {
            let w = imageSize.height * cellAspect
            return CGRect(x: (imageSize.width - w) / 2, y: 0, width: w, height: imageSize.height)
        } else {
            let h = imageSize.width / cellAspect
            return CGRect(x: 0, y: (imageSize.height - h) / 2, width: imageSize.width, height: h)
        }
    }
}
