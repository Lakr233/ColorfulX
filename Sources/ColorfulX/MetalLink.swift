import DisplayLink
import MetalKit

func withoutActions(_ body: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    CATransaction.setAnimationDuration(0)
    defer { CATransaction.commit() }
    body()
}

@MainActor
class MetalLink: DisplayLinkDelegate {
    static let disabledLayerActions: [String: CAAction] = [
        "position", "bounds", "frame", "transform",
        "sublayerTransform", "contents", "contentsRect", "contentsCenter",
    ].reduce(into: [:]) { $0[$1] = NSNull() }

    let metalDevice: MTLDevice
    let metalLayer = CAMetalLayer()
    let commandQueue: MTLCommandQueue
    let displayLink = DisplayLink()
    typealias SynchornizationUpdate = @MainActor () -> Void
    var onSynchronizationUpdate: SynchornizationUpdate?
    var scaleFactor: Double = 1.0 { didSet { updateDrawableSizeFromFrame() } }
    enum MetalError: Error, Sendable { case missingQualifiedHardware }

    init() throws {
        guard let metalDevice = MTLCreateSystemDefaultDevice(),
            let commandQueue = MetalResourceCache.shared.commandQueue(for: metalDevice)
        else { throw MetalError.missingQualifiedHardware }
        self.metalDevice = metalDevice
        self.commandQueue = commandQueue

        metalLayer.device = metalDevice
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        metalLayer.framebufferOnly = false
        metalLayer.isOpaque = false
        metalLayer.presentsWithTransaction = false
        metalLayer.backgroundColor = CGColor(red: 0, green: 0, blue: 0, alpha: 0)
        metalLayer.allowsNextDrawableTimeout = true
        metalLayer.actions = Self.disabledLayerActions
        displayLink.delegate = self
    }

    deinit { MainActor.assumeIsolated { metalLayer.removeFromSuperlayer() } }

    func updateDrawableSize(withBounds bounds: CGRect) {
        withoutActions {
            guard metalLayer.frame != bounds else { return }
            metalLayer.frame = bounds
            updateDrawableSizeFromFrame()
        }
    }

    func updateDrawableSizeFromFrame() {
        withoutActions {
            let size = metalLayer.bounds.size
            metalLayer.drawableSize = CGSize(
                width: min(max(1, Double(size.width) * scaleFactor), 8192),
                height: min(max(1, Double(size.height) * scaleFactor), 8192)
            )
        }
    }

    func displayLink(_: DisplayLink, didUpdate _: DisplayLinkFrame) { onSynchronizationUpdate?() }
}
