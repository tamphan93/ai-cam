# GlowCam – Camera làm đẹp cho iOS (SwiftUI, native)

[![GlowCam iOS](https://github.com/tamphan93/ai-cam/actions/workflows/glowcam-ios.yml/badge.svg)](https://github.com/tamphan93/ai-cam/actions/workflows/glowcam-ios.yml)

App chụp ảnh / quay video **làm đẹp thời gian thực** (theo phong cách các app camera làm đẹp),
kèm tính năng **tự chọn ảnh từ video đã quay**.

## Tính năng

### 📷 Camera làm đẹp (live)
- Làm đẹp thời gian thực trên khung xem trước (Core Image + Metal, ~30 fps)
  - **Mịn da**: làm mờ vùng da, giữ nét mắt/môi/tóc, chỉ áp vào vùng mặt (dò bằng Vision)
  - **Trắng da**, **Hồng hào**
  - **Gọn mặt** và **Mắt to**: biến dạng cục bộ theo điểm mốc khuôn mặt (Vision landmarks + Metal warp kernel)
  - **Son môi** (5 màu, mặt nạ theo viền môi), **Má hồng**, **Làm nét**
  - **Xoá phông**: làm mờ nền bằng Vision person segmentation
  - **Sáng mắt**, **Trắng răng** (theo viền mắt / vùng miệng)
  - **Chế độ đêm**: khử nhiễu, nâng vùng tối, tăng phơi sáng
- **Sticker theo khuôn mặt**: vương miện, kính, tim, hoa, lấp lánh – bám theo độ nghiêng đầu
- 9 **bộ lọc màu** (Tự nhiên, Hồng, Trong trẻo, Ấm, Lạnh, Hoài cổ, Phai, Đen trắng) + chỉnh cường độ
- Giữ nút **so sánh** để xem ảnh gốc
- Camera trước/sau; camera trước lật như gương
- **Hẹn giờ** 3s / 10s, **tỉ lệ khung** 9:16 / 3:4 / 1:1 (áp cho cả ảnh và video)
- **Chạm để lấy nét + đo sáng**, **pinch để zoom** 1x–5x
- **Cài đặt**: quay 30/60 fps, nén HEVC, tự lưu video, lật ảnh camera trước
- Chế độ **Ảnh** (lưu thẳng vào thư viện Ảnh) và **Video** (quay video **đã làm đẹp** kèm âm thanh,
  **tạm dừng / tiếp tục** – các đoạn được nối liền, **giới hạn 15/30/60 giây** với vòng tiến độ)
- **Giữ nút chụp** để chụp liên tục 4 ảnh/giây (tối đa 30)
- **Cười để chụp** (bật trong Cài đặt) và **hình mờ** ngày giờ / chữ tuỳ chọn trên ảnh
- Thông số làm đẹp được nhớ giữa các lần mở app

- **Mẫu làm đẹp**: 5 mẫu dựng sẵn (Tự nhiên, Ngọt ngào, Idol, Trong veo…) + lưu mẫu riêng
- **Flash**: camera sau Tắt/Tự động/Bật (đèn pin khi quay), camera trước dùng màn hình làm đèn
- **Bù sáng** sau khi chạm lấy nét, **lưới 1/3**
- Tự giảm hiệu ứng nặng khi máy nóng; điểm mốc khuôn mặt được làm mượt để hiệu ứng không rung

### 🎞️ Chọn ảnh từ video
Tự mở sau khi quay xong, hoặc bấm **"Ảnh từ video"** để chọn video có sẵn trong thư viện:
- Thanh tua có **dải thumbnail**, kéo để tua **chính xác từng khung** (seek tolerance = 0)
- Nút **lùi/tiến 1 khung hình**, hiện số khung và fps
- **"Lấy khung này"**: trích khung ở **độ phân giải gốc**, lấy được nhiều khung
- **Tách nhiều khung**: chụp liên tục 10 khung từ vị trí đang xem, hoặc 5/10/20 khung chia đều cả video
- **"Gợi ý khung đẹp"** (AI, chạy trên máy): lấy mẫu cả video, chấm điểm bằng
  `VNDetectFaceCaptureQualityRequest` (mắt mở, mặt nét, góc mặt) + độ nét tổng thể,
  đề xuất ~6 khung tốt nhất (có điểm số); bấm ➕ để lấy luôn
- Khay ảnh đã lấy: chạm vào để **làm đẹp tiếp** (trình sửa ảnh), **Lưu tất cả**, hoặc **Ghép ảnh**
- **Ghép ảnh** kiểu photobooth: 7 bố cục (2 dọc/ngang, dải 3/4, lưới 4/6/9), màu nền, viền bo góc
- **Nút ống ngắm**: tìm khung nét nhất trong ±0.5s quanh vị trí đang xem (chống mờ do rung tay)
- **Tạo GIF** từ đoạn tối đa 6s (8/12/15 fps, boomerang), **cắt video** (tắt tiếng, tốc độ 0.5x–2x)
- Lưu / chia sẻ video vừa quay

### 🗂️ Thư viện trong app
- Ảnh/video đã chụp lưu trong app, lưới 3 cột lọc Ảnh/Video
- Mở lại video để chọn khung, mở ảnh để sửa tiếp; làm đẹp ảnh có sẵn trong ứng dụng Ảnh
- **Chọn nhiều**: chia sẻ, lưu vào Ảnh, ghép ảnh, xoá hàng loạt
- **Sắp xếp** (mới / cũ / dung lượng) và **thông tin ảnh** (độ phân giải, dung lượng)

### ✨ Trình sửa ảnh
- Áp các hiệu ứng làm đẹp/bộ lọc lên ảnh tĩnh (khung lấy từ video hoặc ảnh từ thư viện)
- **Chỉnh màu** (sáng, tương phản, bão hoà, nhiệt độ, viền tối), **cắt** (1:1, 3:4, 4:5, 9:16, 16:9) và **xoay**
- **So sánh trước/sau** bằng vạch chia kéo được, **hoàn tác / làm lại** (50 bước)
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

## CI
Mỗi lần push thay đổi trong `GlowCam/`, GitHub Actions (`.github/workflows/glowcam-ios.yml`) chạy
`xcodegen` + `xcodebuild test` trên simulator macOS. Lỗi biên dịch / cảnh báo hiện thành annotation trên commit.

Unit test (`GlowCam/Tests`): chấm điểm khung đẹp, hình học camera (cắt khung, quy đổi điểm chạm),
mặt nạ môi, bố cục ghép ảnh, GIF, cắt video, chỉnh màu/cắt/xoay, mẫu làm đẹp, thư viện,
làm mượt điểm mốc khuôn mặt, tạm dừng quay, xoá phông, sticker, di chuyển dữ liệu cài đặt, định dạng thời gian.

Test tích hợp (`PipelineIntegrationTests`): ghi video thật bằng `VideoRecorder` trên simulator rồi chạy
trích khung, gợi ý khung đẹp, tìm khung nét nhất, cắt video (kể cả 0.5x / 2x), mã hoá GIF, và ghi video có tạm dừng.

## Phát hành
- `Resources/PrivacyInfo.xcprivacy`: khai báo lý do dùng UserDefaults (CA92.1) và thời gian file (C617.1),
  không thu thập dữ liệu, không tracking
- Phiên bản 1.4 (build 5) trong `project.yml`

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
    │   ├── FrameRanking.swift       # logic chọn khung đẹp / chụp liên tục (thuần, có test)
    ├── Collage/                     # bố cục + màn ghép ảnh
    ├── Export/                      # GIF (encoder + màn tạo), cắt video, RangeSlider
    ├── Gallery/                     # thư viện trong app (CaptureStore, lưới, xem ảnh)
    ├── Editor/PhotoEditorView.swift # làm đẹp ảnh tĩnh
    ├── Views/                       # CameraView, BeautyControlsView, SettingsView, MetalPreview
    └── Utils/                       # PhotoLibrary, AppPreferences, TempFiles, LockedBox, helpers
    Camera/CameraGeometry.swift      # tỉ lệ khung, hẹn giờ, quy đổi toạ độ preview ↔ cảm biến
```

## Gợi ý phát triển tiếp
- Sticker / AR theo khuôn mặt
- Quay 4K, xuất GIF / Live Photo từ đoạn video đã chọn
- Bản tiếng Anh (String Catalog)
- Xuất Live Photo từ đoạn video
