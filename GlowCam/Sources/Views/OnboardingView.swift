import SwiftUI

/// Giới thiệu nhanh khi mở app lần đầu.
struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private struct Page: Identifiable {
        let id: Int
        let icon: String
        let title: String
        let text: String
    }

    private let pages = [
        Page(id: 0, icon: "sparkles", title: "Làm đẹp tức thì",
             text: "Mịn da, trắng da, gọn mặt, mắt to, son môi, má hồng và 9 bộ lọc – xem trực tiếp khi chụp và quay. Giữ nút so sánh để xem ảnh gốc."),
        Page(id: 1, icon: "film.stack", title: "Chọn ảnh đẹp từ video",
             text: "Quay xong, tua từng khung để lấy ảnh độ phân giải gốc. Bấm “Gợi ý khung đẹp” để AI chọn giúp, hoặc nút ống ngắm để tìm khung nét nhất."),
        Page(id: 2, icon: "square.grid.2x2", title: "Ghép ảnh, GIF, cắt video",
             text: "Ghép các khung đã lấy kiểu photobooth, tạo GIF từ một đoạn video, cắt video và lưu vào Ảnh."),
        Page(id: 3, icon: "lock.shield", title: "Riêng tư",
             text: "Mọi xử lý diễn ra trên iPhone của bạn. GlowCam không tải ảnh hay video lên đâu cả."),
    ]

    var body: some View {
        VStack(spacing: 24) {
            TabView(selection: $page) {
                ForEach(pages) { p in
                    VStack(spacing: 20) {
                        Image(systemName: p.icon)
                            .font(.system(size: 64))
                            .foregroundStyle(Color.accentColor)
                            .frame(height: 90)
                        Text(p.title).font(.title2.bold())
                        Text(p.text)
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 32)
                    }
                    .tag(p.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if page < pages.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    dismiss()
                }
            } label: {
                Text(page < pages.count - 1 ? "Tiếp" : "Bắt đầu")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        .padding(.top, 40)
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

#Preview { OnboardingView() }
