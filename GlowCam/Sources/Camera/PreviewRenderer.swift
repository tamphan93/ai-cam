import CoreImage
import MetalKit

/// Vẽ CIImage mới nhất lên MTKView (aspect-fill), ~30 fps.
final class PreviewRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private let context: CIContext?
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private let latest = LockedBox<CIImage?>(nil)
    /// true = phủ kín màn hình (9:16), false = vừa khung có viền đen (3:4, 1:1).
    let fillMode = LockedBox(true)

    override init() {
        device = BeautyFilterEngine.shared.device
        commandQueue = device?.makeCommandQueue()
        context = device.map { CIContext(mtlDevice: $0, options: [.cacheIntermediates: false]) }
        super.init()
    }

    func update(_ image: CIImage) { latest.value = image }
    func clear() { latest.value = nil }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let image = latest.value,
              let context, let drawable = view.currentDrawable,
              let buffer = commandQueue?.makeCommandBuffer() else { return }

        let size = view.drawableSize
        guard size.width > 0, size.height > 0, image.extent.width > 0 else { return }

        let sx = size.width / image.extent.width, sy = size.height / image.extent.height
        let scale = fillMode.value ? max(sx, sy) : min(sx, sy)
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let dx = (size.width - scaled.extent.width) / 2 - scaled.extent.minX
        let dy = (size.height - scaled.extent.height) / 2 - scaled.extent.minY
        let bounds = CGRect(origin: .zero, size: size)
        let output = scaled
            .transformed(by: CGAffineTransform(translationX: dx, y: dy))
            .composited(over: CIImage(color: .black).cropped(to: bounds))

        context.render(output, to: drawable.texture, commandBuffer: buffer,
                       bounds: bounds, colorSpace: colorSpace)
        buffer.present(drawable)
        buffer.commit()
    }
}
