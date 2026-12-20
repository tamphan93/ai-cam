import CoreImage
import UIKit

struct VideoItem: Identifiable {
    let id = UUID()
    let url: URL
    let isFreshRecording: Bool
}

struct ImageItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

enum TimeFormat {
    /// 75.25 -> "01:15.25"
    static func precise(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00.00" }
        let total = Int(seconds)
        let hundredths = Int((seconds - Double(total)) * 100)
        return String(format: "%02d:%02d.%02d", total / 60, total % 60, hundredths)
    }

    /// 75 -> "01:15"
    static func short(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

extension CGImagePropertyOrientation {
    init(_ o: UIImage.Orientation) {
        switch o {
        case .up: self = .up
        case .down: self = .down
        case .left: self = .left
        case .right: self = .right
        case .upMirrored: self = .upMirrored
        case .downMirrored: self = .downMirrored
        case .leftMirrored: self = .leftMirrored
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}

extension UIImage {
    /// CIImage đã xoay đúng chiều, extent bắt đầu tại (0,0).
    var uprightCIImage: CIImage? {
        let base: CIImage? = cgImage.map { CIImage(cgImage: $0) } ?? ciImage
        guard let base else { return nil }
        let oriented = base.oriented(CGImagePropertyOrientation(imageOrientation))
        return oriented.transformed(by: CGAffineTransform(translationX: -oriented.extent.minX,
                                                          y: -oriented.extent.minY))
    }
}
