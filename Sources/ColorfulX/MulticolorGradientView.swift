//
//  MulticolorGradientView.swift
//  ColorfulX
//
//  Created by QAQ on 2023/12/3.
//

import ColorVector
import MetalKit

open class MulticolorGradientView: MetalView {
    public var parameters: Parameters = .init() {
        didSet {
            if oldValue != parameters {
                needsRender = true
            }
        }
    }

    private(set) var needsRender: Bool = false
    private(set) var computePipelineState: MTLComputePipelineState?
    /// Lets one frame be in flight at a time. Taken on the main thread and
    /// returned from Metal's completion thread, which an NSLock does not allow.
    private let frameInFlight = DispatchSemaphore(value: 1)

    public var renderScale: Double {
        get { metalLink?.scaleFactor ?? 1 }
        set { metalLink?.scaleFactor = newValue }
    }

    override public init() {
        super.init()

        if let device = metalLink?.metalDevice,
           let pipelineState = try? MetalResourceCache.shared.computePipelineState(
               for: device,
               functionName: "blend_colors",
           )
        {
            computePipelineState = pipelineState
        } else {
            computePipelineState = nil
        }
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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setAnimationDuration(0)

        let frameInFlight = frameInFlight
        guard frameInFlight.wait(timeout: .now()) == .success else {
            CATransaction.commit()
            return
        }

        guard let metalLink,
              let drawable = metalLink.metalLayer.nextDrawable(),
              let commandBuffer = metalLink.commandQueue.makeCommandBuffer(),
              encodeRender(into: drawable.texture, commandBuffer: commandBuffer)
        else {
            frameInFlight.signal()
            CATransaction.commit()
            return
        }
        commandBuffer.addCompletedHandler { _ in
            frameInFlight.signal()
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()

        CATransaction.commit()
    }

    func encodeRender(into texture: any MTLTexture, commandBuffer: any MTLCommandBuffer) -> Bool {
        guard texture.width > 0,
              texture.height > 0,
              let computePipelineState,
              let commandEncoder = commandBuffer.makeComputeCommandEncoder()
        else {
            return false
        }

        var shaderPoints: [(simd_float2, simd_float4)] = Array(
            repeating: (
                simd_float2(0.0, 0.0),
                simd_float4(0.0, 0.0, 0.0, 0.0),
            ),
            count: Uniforms.COLOR_SLOT,
        )

        let parms = parameters
        let pointCount = min(parms.points.count, Uniforms.COLOR_SLOT)

        for i in 0 ..< pointCount {
            let point = parms.points[i]
            let color = point.color.color(in: .lab)
            shaderPoints[i] = (
                simd_float2(Float(point.position.x), Float(point.position.y)),
                simd_float4(color.v),
            )
        }

        var uniforms = Uniforms(
            pointCount: simd_int1(pointCount),
            bias: simd_float1(parms.bias),
            power: simd_float1(parms.power),
            noise: simd_float1(parms.noise),

            point0: shaderPoints[0].0,
            point1: shaderPoints[1].0,
            point2: shaderPoints[2].0,
            point3: shaderPoints[3].0,
            point4: shaderPoints[4].0,
            point5: shaderPoints[5].0,
            point6: shaderPoints[6].0,
            point7: shaderPoints[7].0,

            color0: shaderPoints[0].1,
            color1: shaderPoints[1].1,
            color2: shaderPoints[2].1,
            color3: shaderPoints[3].1,
            color4: shaderPoints[4].1,
            color5: shaderPoints[5].1,
            color6: shaderPoints[6].1,
            color7: shaderPoints[7].1,
        )

        commandEncoder.setComputePipelineState(computePipelineState)
        commandEncoder.setBytes(&uniforms, length: MemoryLayout<Uniforms>.size, index: 0)
        commandEncoder.setTexture(texture, index: 4)

        let threadGroupCount = MTLSizeMake(1, 1, 1)
        let threadGroups = MTLSizeMake(
            texture.width / threadGroupCount.width,
            texture.height / threadGroupCount.height,
            1,
        )

        commandEncoder.dispatchThreadgroups(threadGroups, threadsPerThreadgroup: threadGroupCount)
        commandEncoder.endEncoding()
        return true
    }
}
