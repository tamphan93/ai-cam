# GlowCam – Camera làm đẹp cho iOS (SwiftUI, native)

App chụp ảnh / quay video **làm đẹp thời gian thực** (theo phong cách các app camera làm đẹp),
kèm tính năng **tự chọn ảnh từ video đã quay**.

## Tính năng

### 📷 Camera làm đẹp (live)
- Làm đẹp thời gian thực trên khung xem trước (Core Image + Metal, ~30 fps)
  - **Mịn da**: làm mờ vùng da, giữ nét mắt/môi/tóc, chỉ áp vào vùng mặt (dò bằng Vision)
  - **Trắng da**, **Hồng hào**
  - **Gọn mặt** và **Mắt to**: biến dạng cục bộ theo điểm mốc khuôn mặt (Vision landmarks + Metal warp kernel)
- 9 **bộ lọc màu** (Tự nhiên, Hồng, Trong trẻo, Ấm, Lạnh, Hoài cổ, Phai, Đen trắng) + chỉnh cường độ
- Giữ nút **so sánh** để xem ảnh gốc
- Camera trước/sau; camera trước lật như gương
- Chế độ **Ảnh** (lưu thẳng vào thư viện Ảnh) và **Video** (quay video **đã làm đẹp** kèm âm thanh)
- Thông số làm đẹp được nhớ giữa các lần mở app

### 🎞️ Chọn ảnh từ video
Tự mở sau khi quay xong, hoặc bấm **"Ảnh từ video"** để chọn video có sẵn trong thư viện:
- Thanh tua có **dải thumbnail**, kéo để tua **chính xác từng khung** (seek tolerance = 0)
- Nút **lùi/tiến 1 khung hình**, hiện số khung và fps
- **"Lấy khung này"**: trích khung ở **độ phân giải gốc**, lấy được nhiều khung
- **"Gợi ý khung đẹp"** (AI, chạy trên máy): lấy mẫu cả video, chấm điểm bằng
  `VNDetectFaceCaptureQualityRequest` (mắt mở, mặt nét, góc mặt) + độ nét tổng thể,
  đề xuất ~6 khung tốt nhất (có điểm số); bấm ➕ để lấy luôn
- Khay ảnh đã lấy: chạm vào để **làm đẹp tiếp** (trình sửa ảnh), hoặc **Lưu tất cả**
- Lưu / chia sẻ video vừa quay

### ✨ Trình sửa ảnh
- Áp các hiệu ứng làm đẹp/bộ lọc lên ảnh tĩnh (khung lấy từ video hoặc ảnh từ thư viện, nút góc trên-trái)
- Xem trước nhanh, lưu ở độ phân giải gốc; giữ ảnh để so sánh

## Yêu cầu
- macOS + **Xcode 15 trở lên** (khuyến nghị Xcode 26)
- iOS **17.0+**
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- Nên chạy trên **iPhone thật**: Simulator không có camera (chỉ thử được phần chọn ảnh từ video / sửa ảnh)

## Build & chạy
```bash
cd GlowCam
xcodegen generate          # sinh GlowCam.xcodeproj từ project.yml
open GlowCam.xcodeproj
```
Trong Xcode: chọn target **GlowCam → Signing & Capabilities → Team**, đổi Bundle ID
(`com.example.GlowCam`) thành của bạn, cắm iPhone và bấm ▶.

Build bằng dòng lệnh (simulator):
```bash
xcodebuild -project GlowCam.xcodeproj -scheme GlowCam \
  -destination 'platform=iOS Simulator,OS=latest,name=iPhone 16' build
```

> `project.yml` bật `MTL_COMPILER_FLAGS=-fcikernel` / `MTLLINKER_FLAGS=-cikernel` để biên dịch
> `BeautyKernels.metal` thành Core Image kernel. Nếu kernel không nạp được, "Mắt to" tự
> chuyển sang `CIBumpDistortion`, còn "Gọn mặt" sẽ tắt.

## Cấu trúc code
```
GlowCam/
├── project.yml                      # XcodeGen spec (Info.plist, quyền, cờ Metal)
├── Resources/Assets.xcassets
└── Sources/
    ├── App/GlowCamApp.swift
    ├── Camera/
    │   ├── CameraManager.swift      # AVCaptureSession, làm đẹp live, chụp ảnh, quay video
    │   ├── PreviewRenderer.swift    # vẽ CIImage lên MTKView
    │   └── VideoRecorder.swift      # AVAssetWriter ghi khung hình đã làm đẹp + audio
    ├── Filters/
    │   ├── BeautyFilterEngine.swift # pipeline làm đẹp (mịn/trắng/hồng/gọn mặt/mắt to)
    │   ├── BeautyKernels.metal      # warp kernel cho gọn mặt / mắt to
    │   ├── BeautySettings.swift
    │   ├── FilterPreset.swift       # bộ lọc màu
    │   └── FaceDetector.swift       # Vision landmarks + tracker bất đồng bộ
    ├── FramePicker/
    │   ├── FramePickerView.swift    # UI chọn ảnh từ video
    │   ├── FramePickerModel.swift
    │   ├── FrameExtractor.swift     # trích khung chính xác + chấm điểm khung đẹp
    │   ├── PlayerView.swift
    │   └── PickedMovie.swift        # nhập video từ thư viện Ảnh
    ├── Editor/PhotoEditorView.swift # làm đẹp ảnh tĩnh
    ├── Views/                       # CameraView, BeautyControlsView, MetalPreview
    └── Utils/                       # PhotoLibrary, LockedBox, helpers
```

## Gợi ý phát triển tiếp
- Thêm icon app (ảnh 1024×1024 vào `AppIcon.appiconset`)
- Sticker / AR theo khuôn mặt, hẹn giờ chụp, tỉ lệ khung 1:1 / 3:4
- Quay HEVC/4K, chọn 60 fps để có nhiều khung hơn khi chọn ảnh từ video
