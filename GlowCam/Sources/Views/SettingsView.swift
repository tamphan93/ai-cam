import SwiftUI

@MainActor
struct SettingsView: View {
    @AppStorage(AppPreferences.Key.videoFPS) private var fps = 30
    @AppStorage(AppPreferences.Key.useHEVC) private var useHEVC = false
    @AppStorage(AppPreferences.Key.autoSaveVideo) private var autoSave = false
    @AppStorage(AppPreferences.Key.mirrorFrontPhoto) private var mirrorFront = true
    @AppStorage(AppPreferences.Key.showGrid) private var showGrid = false
    @AppStorage(AppPreferences.Key.maxRecordSeconds) private var maxRecord = 0
    @AppStorage(AppPreferences.Key.watermarkMode) private var watermarkMode = 0
    @AppStorage(AppPreferences.Key.watermarkText) private var watermarkText = ""
    @AppStorage(AppPreferences.Key.smileShutter) private var smileShutter = false
    @Environment(\.dismiss) private var dismiss
    @State private var store = CaptureStore.shared
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tốc độ khung hình", selection: $fps) {
                        Text("30 fps").tag(30)
                        Text("60 fps").tag(60)
                    }
                    Picker("Giới hạn độ dài", selection: $maxRecord) {
                        ForEach(RecordingLimit.options, id: \.self) { Text(RecordingLimit.label($0)).tag($0) }
                    }
                    Toggle("Nén HEVC (file nhỏ hơn)", isOn: $useHEVC)
                    Toggle("Tự lưu video vào Ảnh", isOn: $autoSave)
                } header: {
                    Text("Quay video")
                } footer: {
                    Text("60 fps cho gấp đôi số khung hình để chọn ảnh từ video, nhưng tốn pin và nóng máy hơn. Một số camera trước không hỗ trợ 60 fps ở 1080p – khi đó app tự dùng 30 fps.")
                }

                Section {
                    Toggle("Lưu ảnh camera trước như gương", isOn: $mirrorFront)
                    Toggle("Hiện lưới căn khung (1/3)", isOn: $showGrid)
                    Toggle("Cười để chụp", isOn: $smileShutter)
                    Picker("Hình mờ", selection: $watermarkMode) {
                        ForEach(Watermark.Mode.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
                    }
                    if watermarkMode == Watermark.Mode.text.rawValue {
                        TextField("Nội dung hình mờ", text: $watermarkText)
                    }
                } header: {
                    Text("Ảnh chụp")
                } footer: {
                    Text("Bật: ảnh giống hệt khung xem trước. Tắt: chữ trong ảnh không bị ngược.")
                }

                Section {
                    LabeledContent("Đã lưu", value: "\(store.items.count) mục · \(ByteCountFormatter.string(fromByteCount: store.totalBytes, countStyle: .file))")
                    Button("Xoá thư viện trong app", role: .destructive) { confirmClear = true }
                        .disabled(store.items.isEmpty)
                } header: {
                    Text("Thư viện GlowCam")
                } footer: {
                    Text("Ảnh/video cũng được lưu trong ứng dụng Ảnh; xoá ở đây không ảnh hưởng bản đó (video chỉ có trong Ảnh nếu bật Tự lưu).")
                }

                Section("Thông tin") {
                    LabeledContent("Phiên bản", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    LabeledContent("Xử lý ảnh", value: "Trên máy, không gửi đi đâu")
                }
            }
            .confirmationDialog("Xoá toàn bộ thư viện trong app?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Xoá tất cả", role: .destructive) { store.deleteAll() }
            }
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } }
            }
        }
    }
}

#Preview { SettingsView() }
