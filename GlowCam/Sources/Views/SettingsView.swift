import SwiftUI

struct SettingsView: View {
    @AppStorage(AppPreferences.Key.videoFPS) private var fps = 30
    @AppStorage(AppPreferences.Key.useHEVC) private var useHEVC = false
    @AppStorage(AppPreferences.Key.autoSaveVideo) private var autoSave = false
    @AppStorage(AppPreferences.Key.mirrorFrontPhoto) private var mirrorFront = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Tốc độ khung hình", selection: $fps) {
                        Text("30 fps").tag(30)
                        Text("60 fps").tag(60)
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
                } header: {
                    Text("Ảnh chụp")
                } footer: {
                    Text("Bật: ảnh giống hệt khung xem trước. Tắt: chữ trong ảnh không bị ngược.")
                }

                Section("Thông tin") {
                    LabeledContent("Phiên bản", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    LabeledContent("Xử lý ảnh", value: "Trên máy, không gửi đi đâu")
                }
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
