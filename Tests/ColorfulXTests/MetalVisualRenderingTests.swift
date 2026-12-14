//
//  MetalVisualRenderingTests.swift
//  ColorfulX
//

import CoreGraphics
import ImageIO
import Metal
import QuartzCore
import SwiftUI
import UniformTypeIdentifiers
import XCTest

@testable import ColorfulX

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

struct RenderedFrame {
    let width: Int
    let height: Int
    /// Tightly packed `bgra8Unorm` premultiplied sRGB bytes (`width * height * 4`).
    let bgraBytes: [UInt8]

    struct RegionStats {
        let meanR: Double
        let meanG: Double
        let meanB: Double
        let meanA: Double
        let minChannel: Double
        let maxChannel: Double
        let meanLuminance: Double
        let rgbStdDev: Double
    }

    func stats(xRange: Range<Int>? = nil, yRange: Range<Int>? = nil) -> RegionStats {
        let xs = xRange ?? (0..<width)
        let ys = yRange ?? (0..<height)
        let count = Double(max(xs.count * ys.count, 1))

        var sumR = 0.0
        var sumG = 0.0
        var sumB = 0.0
        var sumA = 0.0
        var sumR2 = 0.0
        var sumG2 = 0.0
        var sumB2 = 0.0
        var minC = 1.0
        var maxC = 0.0

        for y in ys {
            let rowOffset = y * width * 4
            for x in xs {
                let idx = rowOffset + x * 4
                let b = Double(bgraBytes[idx]) / 255.0
                let g = Double(bgraBytes[idx + 1]) / 255.0
                let r = Double(bgraBytes[idx + 2]) / 255.0
                let a = Double(bgraBytes[idx + 3]) / 255.0

                sumR += r
                sumG += g
                sumB += b
                sumA += a
                sumR2 += r * r
                sumG2 += g * g
                sumB2 += b * b
                minC = min(minC, r, g, b)
                maxC = max(maxC, r, g, b)
            }
        }

        let meanR = sumR / count
        let meanG = sumG / count
        let meanB = sumB / count
        let meanA = sumA / count
        let varR = max(0, sumR2 / count - meanR * meanR)
        let varG = max(0, sumG2 / count - meanG * meanG)
        let varB = max(0, sumB2 / count - meanB * meanB)
        let stdDev = sqrt((varR + varG + varB) / 3.0)
        let luminance = 0.2126 * meanR + 0.7152 * meanG + 0.0722 * meanB

        return RegionStats(
            meanR: meanR,
            meanG: meanG,
            meanB: meanB,
            meanA: meanA,
            minChannel: minC,
            maxChannel: maxC,
            meanLuminance: luminance,
            rgbStdDev: stdDev,
        )
    }

    func highFrequencyGradientEnergy() -> Double {
        guard width > 1, height > 1 else { return 0 }
        var total = 0.0
        var samples = 0.0
        for y in 1..<height {
            for x in 1..<width {
                let idx = (y * width + x) * 4
                let left = (y * width + (x - 1)) * 4
                let top = ((y - 1) * width + x) * 4
                for c in 0..<3 {
                    let center = Double(bgraBytes[idx + c])
                    total += abs(center - Double(bgraBytes[left + c]))
                    total += abs(center - Double(bgraBytes[top + c]))
                }
                samples += 6.0
            }
        }
        return total / (samples * 255.0)
    }

    func meanAbsoluteDiff(to other: RenderedFrame) -> Double {
        precondition(width == other.width && height == other.height)
        var sum = 0.0
        for i in bgraBytes.indices {
            sum += abs(Double(bgraBytes[i]) - Double(other.bgraBytes[i]))
        }
        return sum / (Double(bgraBytes.count) * 255.0)
    }

    func rmsDiff(to other: RenderedFrame) -> Double {
        precondition(width == other.width && height == other.height)
        var sumSq = 0.0
        for i in bgraBytes.indices {
            let d = (Double(bgraBytes[i]) - Double(other.bgraBytes[i])) / 255.0
            sumSq += d * d
        }
        return sqrt(sumSq / Double(bgraBytes.count))
    }

    func maxPremultipliedAlphaExcess() -> Int {
        var maxExcess = 0
        for i in stride(from: 0, to: bgraBytes.count, by: 4) {
            let a = Int(bgraBytes[i + 3])
            maxExcess = max(maxExcess, Int(bgraBytes[i]) - a)
            maxExcess = max(maxExcess, Int(bgraBytes[i + 1]) - a)
            maxExcess = max(maxExcess, Int(bgraBytes[i + 2]) - a)
        }
        return maxExcess
    }

    func encodePNG() throws -> Data {
        let colorSpace = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        let data = Data(bgraBytes)
        let provider = try XCTUnwrap(CGDataProvider(data: data as CFData))
        let image = try XCTUnwrap(
            CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent,
            ))
        let output = NSMutableData()
        let destination = try XCTUnwrap(
            CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil),
        )
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return output as Data
    }
}

@MainActor
func renderGradientOffscreen(view: MulticolorGradientView, width: Int, height: Int) throws -> RenderedFrame {
    let link = try XCTUnwrap(view.metalLink)
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .bgra8Unorm,
        width: width,
        height: height,
        mipmapped: false,
    )
    descriptor.usage = [.shaderWrite, .shaderRead]
    descriptor.storageMode = .shared
    let texture = try XCTUnwrap(link.metalDevice.makeTexture(descriptor: descriptor))
    return try renderGradientIntoTexture(view: view, texture: texture)
}

@MainActor
func renderGradientIntoTexture(view: MulticolorGradientView, texture: any MTLTexture) throws -> RenderedFrame {
    let link = try XCTUnwrap(view.metalLink)
    let width = texture.width
    let height = texture.height
    let bytesPerRow = width * 4
    let byteCount = bytesPerRow * height
    let readbackBuffer = try XCTUnwrap(link.metalDevice.makeBuffer(length: byteCount, options: .storageModeShared))

    let commandBuffer = try XCTUnwrap(link.commandQueue.makeCommandBuffer())
    XCTAssertTrue(view.encodeRender(into: texture, commandBuffer: commandBuffer))

    let blit = try XCTUnwrap(commandBuffer.makeBlitCommandEncoder())
    blit.copy(
        from: texture,
        sourceSlice: 0,
        sourceLevel: 0,
        sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
        sourceSize: MTLSize(width: width, height: height, depth: 1),
        to: readbackBuffer,
        destinationOffset: 0,
        destinationBytesPerRow: bytesPerRow,
        destinationBytesPerImage: byteCount,
    )
    blit.endEncoding()

    commandBuffer.commit()
    commandBuffer.waitUntilCompleted()
    XCTAssertEqual(
        commandBuffer.status, .completed, "Metal command buffer failed: \(String(describing: commandBuffer.error))")

    let pointer = readbackBuffer.contents().bindMemory(to: UInt8.self, capacity: byteCount)
    let bytes = Array(UnsafeBufferPointer(start: pointer, count: byteCount))
    return RenderedFrame(width: width, height: height, bgraBytes: bytes)
}

final class MetalVisualRenderingTests: XCTestCase {
    private static let renderSize = 256

    // MARK: - Tests

    @MainActor
    func testFourCornerPrimaryGradientMatchesExpectedQuadrants() throws {
        _ = try requireMetalDevice()

        let corners = makeFourCornerParameters(bias: 0.01, power: 4, noise: 0)
        let view = MulticolorGradientView()
        view.parameters = corners

        let frame = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(frame, named: "01_corners_rgby")
        assertFourCornerRGBY(frame)
    }

    @MainActor
    func testRealCAMetalLayerDrawableReadbackMatchesOffscreenOutput() throws {
        _ = try requireMetalDevice()

        let corners = makeFourCornerParameters(bias: 0.01, power: 4, noise: 0)
        let view = MulticolorGradientView()
        view.parameters = corners
        let reference = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)

        let host = try makeTestWindow(size: CGSize(width: Self.renderSize, height: Self.renderSize))
        view.frame = CGRect(x: 0, y: 0, width: Self.renderSize, height: Self.renderSize)
        host.container.addSubview(view)
        layoutViewHierarchy(host.container, view)

        let link = try XCTUnwrap(view.metalLink)
        let drawable = try XCTUnwrap(link.metalLayer.nextDrawable())
        let drawableFrame = try renderIntoTexture(view: view, texture: drawable.texture)
        try dumpVisual(drawableFrame, named: "02_drawable_rgby")
        assertFourCornerRGBY(drawableFrame)
        XCTAssertLessThan(reference.meanAbsoluteDiff(to: drawableFrame), 0.01)
    }

    @MainActor
    func testBuiltInPresetsRenderDistinctVividMulticolorGradients() throws {
        _ = try requireMetalDevice()

        let targets: [(ColorfulPreset, String)] = [
            (.aurora, "03_preset_aurora"),
            (.sunset, "04_preset_sunset"),
            (.neon, "05_preset_neon"),
            (.winter, "06_preset_winter"),
        ]

        var frames: [(ColorfulPreset, RenderedFrame)] = []
        for (preset, filename) in targets {
            let director = SpeckleAnimationRoundedRectangleDirector(inset: 0.12, cornerRadius: 0.2)
            let view = AnimatedMulticolorGradientView(animationDirector: director)
            view.setColors(preset, animated: false, repeats: false)
            view.bias = 0.01
            view.noise = 0
            view.updateRenderParameters(deltaTime: 0)

            let frame = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
            try dumpVisual(frame, named: filename)
            assertVibrantOpaqueGradient(frame, label: preset.rawValue)
            frames.append((preset, frame))
        }

        for i in 0..<frames.count {
            for j in (i + 1)..<frames.count {
                let diff = frames[i].1.meanAbsoluteDiff(to: frames[j].1)
                XCTAssertGreaterThan(
                    diff,
                    0.12,
                    "Expected presets \(frames[i].0) and \(frames[j].0) to be visually distinct (diff=\(diff))",
                )
            }
        }
    }

    @MainActor
    func testBiasControlsGradientSpreadAndContrast() throws {
        _ = try requireMetalDevice()

        let view = MulticolorGradientView()
        view.parameters = makeFourCornerParameters(bias: 0.0001, power: 4, noise: 0)
        let lowBias = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(lowBias, named: "07_bias_low")

        view.parameters = makeFourCornerParameters(bias: 0.25, power: 4, noise: 0)
        let highBias = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(highBias, named: "08_bias_high")

        let lowStats = lowBias.stats()
        let highStats = highBias.stats()
        XCTAssertGreaterThan(
            lowStats.rgbStdDev,
            highStats.rgbStdDev * 1.3,
            "Low bias (\(lowStats.rgbStdDev)) should have sharper contrast than high bias (\(highStats.rgbStdDev))",
        )
        XCTAssertGreaterThan(lowBias.meanAbsoluteDiff(to: highBias), 0.05)
    }

    @MainActor
    func testNoiseIncreasesHighFrequencyPixelVariance() throws {
        _ = try requireMetalDevice()

        let view = MulticolorGradientView()
        view.parameters = makeFourCornerParameters(bias: 0.005, power: 4, noise: 0)
        let clean = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(clean, named: "09_noise_zero")

        view.parameters = makeFourCornerParameters(bias: 0.005, power: 4, noise: 40)
        let noisy = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(noisy, named: "10_noise_high")

        let cleanEnergy = clean.highFrequencyGradientEnergy()
        let noisyEnergy = noisy.highFrequencyGradientEnergy()
        XCTAssertGreaterThan(
            noisyEnergy,
            cleanEnergy * 2.0,
            "Expected noise=40 energy (\(noisyEnergy)) to exceed 2x noise=0 energy (\(cleanEnergy))",
        )
        XCTAssertGreaterThan(clean.meanAbsoluteDiff(to: noisy), 0.01)
    }

    @MainActor
    func testAnimationAdvancesRenderedPixelsOverTime() throws {
        _ = try requireMetalDevice()

        // Deterministic rounded-rectangle director for crisp visual comparison.
        let rectDirector = SpeckleAnimationRoundedRectangleDirector(
            inset: 0.1,
            cornerRadius: 0.2,
            direction: .clockwise,
            movementRate: 0.6,
            positionResponseRate: 3.0,
        )
        let rectView = AnimatedMulticolorGradientView(animationDirector: rectDirector)
        rectView.setColors(.neon, animated: false, repeats: false)
        rectView.speed = 2.0
        rectView.updateRenderParameters(deltaTime: 0)
        let t0 = try renderOffscreen(view: rectView, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(t0, named: "11_anim_t0")

        for _ in 0..<16 {
            rectView.updateRenderParameters(deltaTime: 0.05)
        }
        let t1 = try renderOffscreen(view: rectView, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(t1, named: "12_anim_t1")

        XCTAssertGreaterThan(t0.rmsDiff(to: t1), 0.05, "Expected animated frames t0 and t1 to differ visibly")
        XCTAssertGreaterThan(t0.meanAbsoluteDiff(to: t1), 0.03)

        // Default random director also drives observable pixel evolution.
        let randomView = AnimatedMulticolorGradientView()
        randomView.setColors(.watermelon, animated: false, repeats: false)
        randomView.speed = 3.0
        randomView.updateRenderParameters(deltaTime: 0)
        let r0 = try renderOffscreen(view: randomView, width: 128, height: 128)
        for _ in 0..<24 {
            randomView.updateRenderParameters(deltaTime: 0.05)
        }
        let r1 = try renderOffscreen(view: randomView, width: 128, height: 128)
        XCTAssertGreaterThan(r0.rmsDiff(to: r1), 0.005, "Expected random director animation to move pixels")
    }

    @MainActor
    func testHiddenMountWithSpeedZeroRendersValidFirstFrameAfterUnhide() throws {
        _ = try requireMetalDevice()

        let host = try makeTestWindow(size: CGSize(width: Self.renderSize, height: Self.renderSize))
        let parent = PlatformView(frame: host.container.bounds)
        parent.isHidden = true
        host.container.addSubview(parent)

        let director = SpeckleAnimationRoundedRectangleDirector(inset: 0.12, cornerRadius: 0.2)
        let view = AnimatedMulticolorGradientView(animationDirector: director)
        view.setColors(.aurora, animated: false, repeats: false)
        view.speed = 0
        view.frame = CGRect(x: 0, y: 0, width: Self.renderSize, height: Self.renderSize)
        parent.addSubview(view)

        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        CATransaction.flush()

        let link = try XCTUnwrap(view.metalLink)
        XCTAssertEqual(view.lastRenderExecution, 0)
        XCTAssertTrue(view.renderInputWasModified)
        XCTAssertTrue(view.parameters.points.isEmpty)

        // Ticks while hidden must NOT render.
        link.onSynchronizationUpdate?()
        XCTAssertEqual(view.lastRenderExecution, 0)
        XCTAssertTrue(view.renderInputWasModified)

        // Unhide parent: first tick must render the full .aurora gradient despite speed == 0.
        parent.isHidden = false
        layoutViewHierarchy(host.container, view)
        XCTAssertTrue(view.qualifiedForUpdate)
        XCTAssertTrue(view.shouldRenderNextFrameWithinSynchornization())

        link.onSynchronizationUpdate?()
        let firstRenderTimestamp = view.lastRenderExecution
        XCTAssertGreaterThan(firstRenderTimestamp, 0)
        XCTAssertFalse(view.renderInputWasModified)
        XCTAssertEqual(view.parameters.points.count, 4)

        let revealedFrame = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(revealedFrame, named: "13_hidden_to_visible_speed0")
        assertVibrantOpaqueGradient(revealedFrame, label: "hidden_to_visible_speed0")

        // Subsequent tick with speed == 0 and clean state must not trigger redundant GPU work.
        link.onSynchronizationUpdate?()
        XCTAssertEqual(view.lastRenderExecution, firstRenderTimestamp)
    }

    @MainActor
    func testAncestorHiddenFreezesOutputAndUpdatesImmediatelyOnUnhide() throws {
        _ = try requireMetalDevice()

        let host = try makeTestWindow(size: CGSize(width: Self.renderSize, height: Self.renderSize))
        let grandparent = PlatformView(frame: host.container.bounds)
        let parent = PlatformView(frame: host.container.bounds)
        grandparent.addSubview(parent)
        host.container.addSubview(grandparent)

        let director = SpeckleAnimationRoundedRectangleDirector(inset: 0.12, cornerRadius: 0.2)
        let view = AnimatedMulticolorGradientView(animationDirector: director)
        view.setColors(.ocean, animated: false, repeats: false)
        view.speed = 0
        view.frame = CGRect(x: 0, y: 0, width: Self.renderSize, height: Self.renderSize)
        parent.addSubview(view)
        layoutViewHierarchy(host.container, view)

        let link = try XCTUnwrap(view.metalLink)
        link.onSynchronizationUpdate?()
        let renderedBeforeHide = view.lastRenderExecution
        XCTAssertGreaterThan(renderedBeforeHide, 0)

        let frameBefore = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(frameBefore, named: "14_ancestor_before_hide")
        assertVibrantOpaqueGradient(frameBefore, label: "ancestor_before_hide")

        // Hide grandparent, switch palette to sunset, simulate multiple ticks: output must stay frozen.
        grandparent.isHidden = true
        view.setColors(.sunset, animated: false, repeats: false)
        for _ in 0..<5 {
            link.onSynchronizationUpdate?()
        }
        XCTAssertEqual(view.lastRenderExecution, renderedBeforeHide)
        XCTAssertTrue(view.renderInputWasModified)

        let frameWhileHidden = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        XCTAssertEqual(frameBefore.meanAbsoluteDiff(to: frameWhileHidden), 0, accuracy: 1e-9)

        // Unhide grandparent: next tick renders the queued sunset palette immediately.
        grandparent.isHidden = false
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        link.onSynchronizationUpdate?()
        XCTAssertGreaterThan(view.lastRenderExecution, renderedBeforeHide)
        XCTAssertFalse(view.renderInputWasModified)

        let frameAfter = try renderOffscreen(view: view, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(frameAfter, named: "15_ancestor_after_unhide")
        assertVibrantOpaqueGradient(frameAfter, label: "ancestor_after_unhide")
        XCTAssertGreaterThan(frameBefore.meanAbsoluteDiff(to: frameAfter), 0.20)
    }

    @MainActor
    func testRenderScalePremultipliedAlphaEmptyAndOverEightStops() throws {
        _ = try requireMetalDevice()

        // 1. renderScale adjusts actual Metal drawable resolution (256x256 vs 32x32).
        let view = MulticolorGradientView()
        view.parameters = makeFourCornerParameters(bias: 0.01, power: 4, noise: 0)
        let link = try XCTUnwrap(view.metalLink)
        link.updateDrawableSize(withBounds: CGRect(x: 0, y: 0, width: Self.renderSize, height: Self.renderSize))

        view.renderScale = 1.0
        XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 256, height: 256))

        view.renderScale = 0.125
        XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 32, height: 32))
        let lowScaleFrame = try renderOffscreen(
            view: view,
            width: Int(link.metalLayer.drawableSize.width),
            height: Int(link.metalLayer.drawableSize.height),
        )
        try dumpVisual(lowScaleFrame, named: "16_render_scale_low")
        assertVibrantOpaqueGradient(lowScaleFrame, label: "render_scale_low")

        // 2. Premultiplied translucent alpha (.colorful preset uses alpha == 0.5).
        let alphaDirector = SpeckleAnimationRoundedRectangleDirector(inset: 0.12, cornerRadius: 0.2)
        let alphaView = AnimatedMulticolorGradientView(animationDirector: alphaDirector)
        alphaView.setColors(.colorful, animated: false, repeats: false)
        alphaView.updateRenderParameters(deltaTime: 0)
        let alphaFrame = try renderOffscreen(view: alphaView, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(alphaFrame, named: "17_alpha_colorful")
        let alphaStats = alphaFrame.stats()
        XCTAssertEqual(alphaStats.meanA, 0.5, accuracy: 0.05)
        XCTAssertLessThanOrEqual(alphaFrame.maxPremultipliedAlphaExcess(), 1)

        // 3. Empty color stops render transparent black cleanly with zero NaN/crash.
        view.parameters = .init(points: [])
        let emptyFrame = try renderOffscreen(view: view, width: 32, height: 32)
        let emptyStats = emptyFrame.stats()
        XCTAssertEqual(emptyStats.meanA, 0, accuracy: 1e-6)
        XCTAssertEqual(emptyStats.maxChannel, 0, accuracy: 1e-6)

        // 4. More than 8 color stops safely truncate to Uniforms.COLOR_SLOT without trapping.
        let tenStops = (0..<10).map { idx in
            let ratio = Double(idx) / 9.0
            let color = ColorVector(
                ColorElement(red: CGFloat(ratio), green: CGFloat(1 - ratio), blue: 0.6, alpha: 1.0),
                usingSpace: .lab,
            )
            return MulticolorGradientView.Parameters.ColorStop(
                color: color,
                position: .init(x: ratio, y: idx.isMultiple(of: 2) ? 0.2 : 0.8),
            )
        }
        view.parameters = .init(points: tenStops, bias: 0.01, power: 4, noise: 0)
        let truncatedFrame = try renderOffscreen(view: view, width: 64, height: 64)
        assertVibrantOpaqueGradient(truncatedFrame, label: "truncated_10_stops")
    }

    @MainActor
    func testSwiftUIColorfulViewHostedRenderOutput() throws {
        _ = try requireMetalDevice()

        let director = SpeckleAnimationRoundedRectangleDirector(inset: 0.1, cornerRadius: 0.22)
        let swiftUIView = ColorfulView(
            color: .sunrise,
            speed: .constant(0),
            bias: .constant(0.008),
            noise: .constant(0),
            animationDirector: director,
            repeats: false,
        )

        #if canImport(UIKit)
            let host = try makeTestWindow(size: CGSize(width: Self.renderSize, height: Self.renderSize))
            let window = host.window
            let hosting = UIHostingController(rootView: swiftUIView)
            window.rootViewController = hosting
            hosting.view.frame = window.bounds
            layoutViewHierarchy(window, hosting.view)
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            CATransaction.flush()
            let metalView = try XCTUnwrap(findDescendant(ofType: AnimatedMulticolorGradientView.self, in: hosting.view))
        #elseif canImport(AppKit)
            let host = try makeTestWindow(size: CGSize(width: Self.renderSize, height: Self.renderSize))
            let hosting = NSHostingView(rootView: swiftUIView)
            hosting.frame = host.container.bounds
            host.container.addSubview(hosting)
            layoutViewHierarchy(host.container, hosting)
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
            CATransaction.flush()
            let metalView = try XCTUnwrap(findDescendant(ofType: AnimatedMulticolorGradientView.self, in: hosting))
        #endif

        if metalView.lastRenderExecution == 0 {
            metalView.metalLink?.onSynchronizationUpdate?()
        }
        XCTAssertGreaterThan(metalView.lastRenderExecution, 0)
        XCTAssertEqual(metalView.parameters.points.count, 4)

        let frame = try renderOffscreen(view: metalView, width: Self.renderSize, height: Self.renderSize)
        try dumpVisual(frame, named: "18_swiftui_sunrise")
        assertVibrantOpaqueGradient(frame, label: "swiftui_sunrise")
    }

    // MARK: - Helpers

    private func makeFourCornerParameters(bias: Double, power: Double, noise: Double)
        -> MulticolorGradientView.Parameters
    {
        .init(
            points: [
                .init(
                    color: ColorVector(ColorElement(red: 1, green: 0, blue: 0, alpha: 1), usingSpace: .lab),
                    position: .init(x: 0, y: 0),
                ),
                .init(
                    color: ColorVector(ColorElement(red: 0, green: 1, blue: 0, alpha: 1), usingSpace: .lab),
                    position: .init(x: 1, y: 0),
                ),
                .init(
                    color: ColorVector(ColorElement(red: 0, green: 0, blue: 1, alpha: 1), usingSpace: .lab),
                    position: .init(x: 0, y: 1),
                ),
                .init(
                    color: ColorVector(ColorElement(red: 1, green: 1, blue: 0, alpha: 1), usingSpace: .lab),
                    position: .init(x: 1, y: 1),
                ),
            ],
            bias: bias,
            power: power,
            noise: noise,
        )
    }

    @MainActor
    private func renderOffscreen(view: MulticolorGradientView, width: Int, height: Int) throws -> RenderedFrame {
        try renderGradientOffscreen(view: view, width: width, height: height)
    }

    @MainActor
    private func renderIntoTexture(view: MulticolorGradientView, texture: any MTLTexture) throws -> RenderedFrame {
        try renderGradientIntoTexture(view: view, texture: texture)
    }

    private func assertFourCornerRGBY(
        _ frame: RenderedFrame,
        file: StaticString = #filePath,
        line: UInt = #line,
    ) {
        let patch = max(frame.width / 10, 4)
        let topLeft = frame.stats(xRange: 0..<patch, yRange: 0..<patch)
        let topRight = frame.stats(xRange: (frame.width - patch)..<frame.width, yRange: 0..<patch)
        let bottomLeft = frame.stats(xRange: 0..<patch, yRange: (frame.height - patch)..<frame.height)
        let bottomRight = frame.stats(
            xRange: (frame.width - patch)..<frame.width,
            yRange: (frame.height - patch)..<frame.height,
        )

        // Top-left: Red
        XCTAssertGreaterThan(topLeft.meanR, 0.80, "TL red=\(topLeft.meanR)", file: file, line: line)
        XCTAssertLessThan(topLeft.meanG, 0.25, "TL green=\(topLeft.meanG)", file: file, line: line)
        XCTAssertLessThan(topLeft.meanB, 0.25, "TL blue=\(topLeft.meanB)", file: file, line: line)

        // Top-right: Green
        XCTAssertLessThan(topRight.meanR, 0.25, "TR red=\(topRight.meanR)", file: file, line: line)
        XCTAssertGreaterThan(topRight.meanG, 0.80, "TR green=\(topRight.meanG)", file: file, line: line)
        XCTAssertLessThan(topRight.meanB, 0.25, "TR blue=\(topRight.meanB)", file: file, line: line)

        // Bottom-left: Blue
        XCTAssertLessThan(bottomLeft.meanR, 0.25, "BL red=\(bottomLeft.meanR)", file: file, line: line)
        XCTAssertLessThan(bottomLeft.meanG, 0.25, "BL green=\(bottomLeft.meanG)", file: file, line: line)
        XCTAssertGreaterThan(bottomLeft.meanB, 0.80, "BL blue=\(bottomLeft.meanB)", file: file, line: line)

        // Bottom-right: Yellow
        XCTAssertGreaterThan(bottomRight.meanR, 0.80, "BR red=\(bottomRight.meanR)", file: file, line: line)
        XCTAssertGreaterThan(bottomRight.meanG, 0.80, "BR green=\(bottomRight.meanG)", file: file, line: line)
        XCTAssertLessThan(bottomRight.meanB, 0.25, "BR blue=\(bottomRight.meanB)", file: file, line: line)

        assertVibrantOpaqueGradient(frame, label: "corners_rgby", file: file, line: line)
    }

    private func assertVibrantOpaqueGradient(
        _ frame: RenderedFrame,
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line,
    ) {
        let stats = frame.stats()
        XCTAssertGreaterThan(
            stats.meanA, 0.98, "\(label): expected opaque output, got alpha=\(stats.meanA)", file: file, line: line)
        XCTAssertGreaterThan(stats.meanLuminance, 0.05, "\(label): unexpectedly all-black", file: file, line: line)
        XCTAssertLessThan(stats.meanLuminance, 0.95, "\(label): unexpectedly all-white", file: file, line: line)
        XCTAssertGreaterThan(stats.maxChannel, 0.25, "\(label): dynamic range too dark", file: file, line: line)
        XCTAssertLessThan(stats.minChannel, 0.85, "\(label): dynamic range too bright", file: file, line: line)
        XCTAssertGreaterThan(
            stats.rgbStdDev, 0.04, "\(label): degenerated to flat/monochrome (std=\(stats.rgbStdDev))", file: file,
            line: line)
    }

    @MainActor
    private func dumpVisual(_ frame: RenderedFrame, named name: String) throws {
        let env = ProcessInfo.processInfo.environment
        let dumpDir = env["COLORFULX_VISUAL_DUMP_DIR"]
        let shouldAttach = env["COLORFULX_VISUAL_ATTACH"] == "1"
        guard dumpDir != nil || shouldAttach else { return }

        let pngData = try frame.encodePNG()

        if let dumpDir, !dumpDir.isEmpty {
            let directoryURL = URL(fileURLWithPath: dumpDir, isDirectory: true)
            try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let fileURL = directoryURL.appendingPathComponent("\(name).png")
            try? pngData.write(to: fileURL, options: .atomic)
        }

        if shouldAttach {
            let attachment = XCTAttachment(data: pngData, uniformTypeIdentifier: UTType.png.identifier)
            attachment.name = "\(name).png"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
