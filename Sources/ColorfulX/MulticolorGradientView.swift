import MetalKit

open class MulticolorGradientView: MetalView {
    public var parameters: Parameters = .init() { didSet { if oldValue != parameters { needsRender = true } } }
    private(set) var needsRender: Bool = false
    private(set) var computePipelineState: MTLComputePipelineState?
    // Taken on main thread, signaled from Metal's completion thread.
    private let frameInFlight = DispatchSemaphore(value: 1)

    public var renderScale: Double {
        get { metalLink?.scaleFactor ?? 1 }
        set { metalLink?.scaleFactor = newValue }
    }

    override public init() {
        super.init()
        computePipelineState = metalLink.flatMap {
            try? MetalResourceCache.shared.computePipelineState(for: $0.metalDevice, functionName: "blend_colors")
        }
    }

    /// Builds the GPU resources shared by all gradient views away from the calling actor, so that
    /// the first view does not have to build them on the main thread. Repeated calls do no extra work.
    @concurrent public nonisolated static func prewarm() async {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        _ = MetalResourceCache.shared.commandQueue(for: device)
        _ = try? MetalResourceCache.shared.computePipelineState(for: device, functionName: "blend_colors")
    }

    override func vsync() {
        super.vsync()
        renderIfNeeded()
    }

    func renderIfNeeded() {
        guard needsRender else { return }
        defer { needsRender = false }
        render()
    }

    func render() {
        withoutActions {
            let frameInFlight = frameInFlight
            guard frameInFlight.wait(timeout: .now()) == .success else { return }
            guard let metalLink,
                let drawable = metalLink.metalLayer.nextDrawable(),
                let commandBuffer = metalLink.commandQueue.makeCommandBuffer(),
                encodeRender(into: drawable.texture, commandBuffer: commandBuffer)
            else {
                frameInFlight.signal()
                return
            }
            commandBuffer.addCompletedHandler { _ in frameInFlight.signal() }
            commandBuffer.present(drawable)
            commandBuffer.commit()
        }
    }

    func encodeRender(into texture: any MTLTexture, commandBuffer: any MTLCommandBuffer) -> Bool {
        guard texture.width > 0, texture.height > 0,
            let computePipelineState,
            let encoder = commandBuffer.makeComputeCommandEncoder()
        else { return false }

        var uniforms = Uniforms(parameters: parameters)
        encoder.setComputePipelineState(computePipelineState)
        encoder.setBytes(&uniforms, length: MemoryLayout<Uniforms>.size, index: 0)
        encoder.setTexture(texture, index: 4)
        encoder.dispatchThreadgroups(
            MTLSizeMake(texture.width, texture.height, 1), threadsPerThreadgroup: MTLSizeMake(1, 1, 1))
        encoder.endEncoding()
        return true
    }
}

public extension MulticolorGradientView {
    struct Parameters: Equatable, Sendable {
        public struct ColorStop: Equatable, Sendable {
            public struct CoordinateVec2D: Equatable, Sendable {
                public let x, y: Double
                public init(x: Double, y: Double) {
                    self.x = x
                    self.y = y
                }
            }

            public let color: ColorVector
            public let position: CoordinateVec2D
            public init(color: ColorVector, position: CoordinateVec2D) {
                self.color = color
                self.position = position
            }
        }

        public var points: [ColorStop]
        public var bias, power, noise: Double
        public init(points: [ColorStop] = [], bias: Double = 0.01, power: Double = 4, noise: Double = 0) {
            self.points = points
            self.bias = bias
            self.power = power
            self.noise = noise
        }
    }
}

struct Uniforms: Sendable {
    static let COLOR_SLOT = 8
    typealias Slots<T> = (T, T, T, T, T, T, T, T)

    let pointCount: simd_int1
    let bias, power, noise: simd_float1
    let points: Slots<simd_float2>
    let colors: Slots<simd_float4>

    init(parameters: MulticolorGradientView.Parameters) {
        let stops = parameters.points.prefix(Self.COLOR_SLOT)
        pointCount = simd_int1(stops.count)
        bias = simd_float1(parameters.bias)
        power = simd_float1(parameters.power)
        noise = simd_float1(parameters.noise)
        points = Self.pack(stops, zero: .zero) { simd_float2(Float($0.position.x), Float($0.position.y)) }
        colors = Self.pack(stops, zero: .zero) { simd_float4($0.color.color(in: .lab).v) }
    }

    private static func pack<S: Collection, T>(_ stops: S, zero: T, _ map: (S.Element) -> T) -> Slots<T> {
        var slots: Slots<T> = (zero, zero, zero, zero, zero, zero, zero, zero)
        withUnsafeMutablePointer(to: &slots) {
            $0.withMemoryRebound(to: T.self, capacity: COLOR_SLOT) { buf in
                for (i, stop) in stops.enumerated() { buf[i] = map(stop) }
            }
        }
        return slots
    }
}
