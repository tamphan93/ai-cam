import Photos
import UIKit

enum PhotoLibraryError: LocalizedError {
    case denied
    var errorDescription: String? { "Chưa cho phép lưu vào thư viện Ảnh. Vào Cài đặt > GlowCam > Ảnh để bật." }
}

enum PhotoLibrary {
    private static func ensureAccess() async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw PhotoLibraryError.denied }
    }

    static func save(image: UIImage) async throws {
        try await ensureAccess()
        guard let data = image.jpegData(compressionQuality: 0.95) else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
        }
    }

    /// Lưu dữ liệu ảnh nguyên bản (JPEG/HEIC/GIF động…).
    static func save(imageData: Data) async throws {
        try await ensureAccess()
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: imageData, options: nil)
        }
    }

    static func saveVideo(at url: URL) async throws {
        try await ensureAccess()
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }
}
