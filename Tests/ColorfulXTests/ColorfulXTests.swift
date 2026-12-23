//
//  ColorfulXTests.swift
//  ColorfulX
//

import Metal
import XCTest

@testable import ColorfulX

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

func requireMetalDevice(file: StaticString = #filePath, line: UInt = #line) throws -> any MTLDevice {
    if let device = MTLCreateSystemDefaultDevice() {
        return device
    }
    if ProcessInfo.processInfo.environment["COLORFULX_REQUIRE_METAL"] == "1" {
        XCTFail("Expected a Metal device when COLORFULX_REQUIRE_METAL=1", file: file, line: line)
    }
    throw XCTSkip("Metal device unavailable in this environment")
}

private enum TestPalette: ColorfulColors {
    case quad

    var colors: [ColorElement] {
        [
            make(255, 40, 40),
            make(40, 220, 80),
            make(40, 110, 255),
            make(255, 220, 40, 128),
        ]
    }
}

@MainActor
private final class RecordingDirector: SpeckleAnimationDirector {
    private(set) var attachCount = 0
    private(set) var detachCount = 0
    private(set) var initializeCount = 0
    private(set) var updateDeltas: [Double] = []

    override func attach(to view: AnimatedMulticolorGradientView) {
        super.attach(to: view)
        attachCount += 1
    }

    override func detach() {
        detachCount += 1
        super.detach()
    }

    override func initialize() {
        initializeCount += 1
        super.initialize()
    }

    override func update(deltaTime: Double) {
        updateDeltas.append(deltaTime)
        super.update(deltaTime: deltaTime)
    }
}

private struct WeakViewBox {
    weak var view: AnimatedMulticolorGradientView?
}

final class ColorfulXTests: XCTestCase {
    // MARK: - MetalResourceCache

    func testMetalResourceCacheReusesResourcesPerDeviceAndRejectsInvalidKernelsCleanly() throws {
        let device = try requireMetalDevice()
        let cache = MetalResourceCache()

        let queueA = try XCTUnwrap(cache.commandQueue(for: device))
        let queueB = try XCTUnwrap(cache.commandQueue(for: device))
        XCTAssertTrue(queueA === queueB)

        let libraryA = try cache.library(for: device)
        let libraryB = try cache.library(for: device)
        XCTAssertTrue(libraryA === libraryB)

        // Unknown / empty kernel names must return nil and never pollute the cache.
        for invalidName in ["does_not_exist", "", "blend_colors_v2", "does_not_exist"] {
            let missing = try cache.computePipelineState(for: device, functionName: invalidName)
            XCTAssertNil(missing, "Expected nil pipeline for invalid kernel '\(invalidName)'")
        }

        // Subsequent valid kernel lookup succeeds and is strictly reused.
        let pipelineA = try XCTUnwrap(cache.computePipelineState(for: device, functionName: "blend_colors"))
        let pipelineB = try XCTUnwrap(cache.computePipelineState(for: device, functionName: "blend_colors"))
        XCTAssertTrue(pipelineA === pipelineB)

        // Another invalid lookup after a valid one must still return nil without corrupting valid cache entries.
        XCTAssertNil(try cache.computePipelineState(for: device, functionName: "still_missing"))
        let pipelineC = try XCTUnwrap(cache.computePipelineState(for: device, functionName: "blend_colors"))
        XCTAssertTrue(pipelineA === pipelineC)

        // Public MTLDevice helper shares the exact same cached library instance.
        let publicLibraryA = try device.createColorfulLibrary()
        let publicLibraryB = try device.createColorfulLibrary()
        XCTAssertTrue(publicLibraryA === publicLibraryB)
        XCTAssertTrue(try publicLibraryA === MetalResourceCache.shared.library(for: device))
    }

    func testMetalResourceCacheHighConcurrencyThreadSafety() async throws {
        let device = try requireMetalDevice()
        let cache = MetalResourceCache()
        let taskCount = 48

        let results = try await withThrowingTaskGroup(
            of: (ObjectIdentifier, ObjectIdentifier, ObjectIdentifier).self,
        ) { group in
            for idx in 0..<taskCount {
                group.addTask {
                    if idx.isMultiple(of: 4) {
                        let invalid = try cache.computePipelineState(for: device, functionName: "missing_\(idx)")
                        XCTAssertNil(invalid)
                    }
                    let queue = try XCTUnwrap(cache.commandQueue(for: device))
                    let library = try cache.library(for: device)
                    let pipeline = try XCTUnwrap(cache.computePipelineState(for: device, functionName: "blend_colors"))
                    return (ObjectIdentifier(queue), ObjectIdentifier(library), ObjectIdentifier(pipeline))
                }
            }

            var collected: [(ObjectIdentifier, ObjectIdentifier, ObjectIdentifier)] = []
            collected.reserveCapacity(taskCount)
            for try await item in group {
                collected.append(item)
            }
            return collected
        }

        XCTAssertEqual(results.count, taskCount)
        let first = try XCTUnwrap(results.first)
        for item in results {
            XCTAssertEqual(item.0, first.0)
            XCTAssertEqual(item.1, first.1)
            XCTAssertEqual(item.2, first.2)
        }
    }

    func testBuildingLibraryDoesNotBlockOtherResources() throws {
        let device = try requireMetalDevice()
        let buildStarted = DispatchSemaphore(value: 0)
        let finishBuild = DispatchSemaphore(value: 0)
        let cache = MetalResourceCache { device in
            buildStarted.signal()
            finishBuild.wait()
            return try MetalResourceCache.loadLibrary(for: device)
        }

        let libraryBuilt = expectation(description: "library built")
        DispatchQueue.global().async {
            XCTAssertNotNil(try? cache.library(for: device))
            libraryBuilt.fulfill()
        }
        XCTAssertEqual(buildStarted.wait(timeout: .now() + 10), .success)

        let queueReturned = expectation(description: "command queue returned while the library is still building")
        DispatchQueue.global().async {
            XCTAssertNotNil(cache.commandQueue(for: device))
            queueReturned.fulfill()
        }
        wait(for: [queueReturned], timeout: 10)
        finishBuild.signal()
        wait(for: [libraryBuilt], timeout: 10)
    }

    func testFailedLibraryBuildIsRetried() throws {
        struct BuildFailure: Error {}
        let device = try requireMetalDevice()
        let failures = DispatchSemaphore(value: 0)
        failures.signal()
        let cache = MetalResourceCache { device in
            if failures.wait(timeout: .now()) == .success { throw BuildFailure() }
            return try MetalResourceCache.loadLibrary(for: device)
        }

        XCTAssertThrowsError(try cache.computePipelineState(for: device, functionName: "blend_colors"))
        XCTAssertNotNil(try cache.computePipelineState(for: device, functionName: "blend_colors"))
    }

    @MainActor
    func testManyAnimatedViewsShareSingleMetalResourcesAndDeallocateCleanly() throws {
        let device = try requireMetalDevice()
        let expectedQueue = try XCTUnwrap(MetalResourceCache.shared.commandQueue(for: device))
        let expectedLibrary = try device.createColorfulLibrary()
        let expectedPipeline = try XCTUnwrap(
            MetalResourceCache.shared.computePipelineState(for: device, functionName: "blend_colors"),
        )

        var weakBoxes: [WeakViewBox] = []
        let viewCount = 24

        try autoreleasepool {
            let host = try makeTestWindow(size: CGSize(width: 240, height: 240))
            var strongViews: [AnimatedMulticolorGradientView] = []
            strongViews.reserveCapacity(viewCount)

            for index in 0..<viewCount {
                let view = AnimatedMulticolorGradientView()
                let preset = ColorfulPreset.allCases[index % ColorfulPreset.allCases.count]
                view.setColors(preset, animated: false)
                view.speed = 0
                view.frame = CGRect(x: 0, y: 0, width: 64, height: 64)
                host.container.addSubview(view)

                let link = try XCTUnwrap(view.metalLink)
                XCTAssertTrue(link.commandQueue === expectedQueue)
                XCTAssertTrue(link.metalLayer.allowsNextDrawableTimeout)
                XCTAssertTrue(try link.metalDevice.createColorfulLibrary() === expectedLibrary)
                XCTAssertTrue(try XCTUnwrap(view.computePipelineState) === expectedPipeline)

                strongViews.append(view)
                weakBoxes.append(WeakViewBox(view: view))
            }

            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            for view in strongViews {
                view.removeFromSuperview()
            }
            strongViews.removeAll()
        }

        // Flush CATransaction completion blocks and pending autoreleased layers.
        for _ in 0..<4 {
            autoreleasepool {
                CATransaction.flush()
                RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            }
        }

        let surviving = weakBoxes.compactMap(\.view).count
        XCTAssertEqual(surviving, 0, "Expected all \(viewCount) destroyed views to deallocate without leaks")
    }

    // MARK: - MetalLink & allowsNextDrawableTimeout

    @MainActor
    func testMetalLinkConfigurationScaleFactorClampingAndDrawableTimeout() throws {
        _ = try requireMetalDevice()
        let link = try MetalLink()

        XCTAssertTrue(link.metalLayer.allowsNextDrawableTimeout)
        XCTAssertEqual(link.metalLayer.pixelFormat, .bgra8Unorm)
        XCTAssertFalse(link.metalLayer.framebufferOnly)
        XCTAssertFalse(link.metalLayer.isOpaque)
        XCTAssertFalse(link.metalLayer.presentsWithTransaction)
        XCTAssertEqual(link.scaleFactor, 1.0)

        link.updateDrawableSize(withBounds: CGRect(x: 0, y: 0, width: 200, height: 100))
        XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 200, height: 100))

        // Identical bounds keep drawableSize intact.
        link.updateDrawableSize(withBounds: CGRect(x: 0, y: 0, width: 200, height: 100))
        XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 200, height: 100))

        // Fractional and high scale factors.
        link.scaleFactor = 0.25
        XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 50, height: 25))

        link.scaleFactor = 2.0
        XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 400, height: 200))

        // Clamping lower bound (<= 1 -> 1).
        for tinyScale in [0.0, -5.0, 0.0001] {
            link.scaleFactor = tinyScale
            XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 1, height: 1), "scale=\(tinyScale)")
        }

        // Clamping upper bound (> 8192 -> 8192).
        link.scaleFactor = 1000.0
        XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 8192, height: 8192))

        // Pause / resume forwarding on DisplayLink.
        link.displayLink.isPaused = true
        XCTAssertTrue(link.displayLink.isPaused)
        link.displayLink.isPaused = false
        XCTAssertFalse(link.displayLink.isPaused)
        link.displayLink.isPaused = true
    }

    @MainActor
    func testRenderWithUnavailableDrawableReturnsEarlyWithoutDeadlockingSemaphore() throws {
        _ = try requireMetalDevice()

        let view = AnimatedMulticolorGradientView()
        view.setColors(.aurora, animated: false)
        view.speed = 0
        view.updateRenderParameters(deltaTime: 0)

        // Detached zero-size layer has drawableSize == .zero so nextDrawable() returns nil.
        let link = try XCTUnwrap(view.metalLink)
        XCTAssertEqual(link.metalLayer.drawableSize, .zero)
        XCTAssertNil(link.metalLayer.nextDrawable())

        // Repeatedly calling render() when drawable is unavailable must release frameInFlight every time.
        for _ in 0..<12 {
            view.render()
        }

        // After mounting with valid size, rendering completes normally on GPU.
        let host = try makeTestWindow(size: CGSize(width: 128, height: 128))
        view.frame = CGRect(x: 0, y: 0, width: 128, height: 128)
        host.container.addSubview(view)
        layoutViewHierarchy(host.container, view)
        XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 128, height: 128))

        let before = view.lastRenderExecution
        view.render()
        XCTAssertGreaterThanOrEqual(view.lastRenderExecution, before)
        XCTAssertGreaterThan(view.lastRenderExecution, 0)

        // Drain the command queue so the completion handler fires, confirming a follow-up render succeeds too.
        let fence = try XCTUnwrap(link.commandQueue.makeCommandBuffer())
        fence.commit()
        fence.waitUntilCompleted()

        let afterFirst = view.lastRenderExecution
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
        view.render()
        XCTAssertGreaterThanOrEqual(view.lastRenderExecution, afterFirst)
    }

    @MainActor
    func testFrameLimiterSchedulingBehavior() throws {
        _ = try requireMetalDevice()
        let view = AnimatedMulticolorGradientView()
        view.setColors(.ocean, animated: false)
        view.speed = 1.0

        // frameLimit <= 0 means unlimited.
        view.frameLimit = 0
        XCTAssertTrue(view.frameLimiterShouldScheduleNextFrame())
        view.frameLimit = -30
        XCTAssertTrue(view.frameLimiterShouldScheduleNextFrame())

        // After a render just occurred, a very low frame limit (1 FPS) skips immediate next frame.
        view.render()
        view.frameLimit = 1
        XCTAssertFalse(view.frameLimiterShouldScheduleNextFrame())
        XCTAssertFalse(view.shouldRenderNextFrameWithinSynchornization())

        // Resetting frameLimit to 0 lifts the throttle immediately.
        view.frameLimit = 0
        XCTAssertTrue(view.frameLimiterShouldScheduleNextFrame())
        XCTAssertTrue(view.shouldRenderNextFrameWithinSynchornization())

        // With speed == 0, completed transitions, and clean dirty flag, shouldRender is false.
        view.speed = 0
        view.updateRenderParameters(deltaTime: 0)
        XCTAssertFalse(view.renderInputWasModified)
        XCTAssertTrue(view.isColorTransitionCompleted())
        XCTAssertFalse(view.shouldRenderNextFrameWithinSynchornization())

        // Changing any visual property marks renderInputWasModified and re-enables single frame render.
        view.bias = 0.02
        XCTAssertTrue(view.renderInputWasModified)
        XCTAssertTrue(view.shouldRenderNextFrameWithinSynchornization())
    }

    // MARK: - Core Models, Presets, Lerpable, ColorVector

    func testAllColorfulPresetsAreValidConvertibleAndDistinct() {
        let presets = ColorfulPreset.allCases
        XCTAssertGreaterThanOrEqual(presets.count, 19)

        var signatures: [(ColorfulPreset, [SIMD3<Double>])] = []

        for preset in presets {
            XCTAssertFalse(preset.hint.isEmpty, "Preset \(preset) has empty hint")
            if preset == .appleIntelligence {
                XCTAssertEqual(preset.hint, "AI")
            } else {
                XCTAssertEqual(preset.hint, preset.rawValue.capitalized)
            }

            let colors = preset.colors
            XCTAssertFalse(colors.isEmpty, "Preset \(preset) has no colors")
            XCTAssertLessThanOrEqual(
                colors.count,
                Uniforms.COLOR_SLOT,
                "Preset \(preset) exceeds \(Uniforms.COLOR_SLOT) shader slots",
            )

            var rgbSignature: [SIMD3<Double>] = []
            for element in colors {
                let rgb = ColorVector(element, usingSpace: .rgb)
                let lab = ColorVector(element, usingSpace: .lab)
                assertFinite(rgb.v, context: "\(preset) rgb")
                assertFinite(lab.v, context: "\(preset) lab")
                XCTAssertGreaterThanOrEqual(rgb.v.x, 0)
                XCTAssertLessThanOrEqual(rgb.v.x, 255)
                XCTAssertGreaterThanOrEqual(rgb.v.y, 0)
                XCTAssertLessThanOrEqual(rgb.v.y, 255)
                XCTAssertGreaterThanOrEqual(rgb.v.z, 0)
                XCTAssertLessThanOrEqual(rgb.v.z, 255)
                XCTAssertGreaterThanOrEqual(rgb.v.w, 0)
                XCTAssertLessThanOrEqual(rgb.v.w, 1)
                rgbSignature.append(SIMD3(rgb.v.x, rgb.v.y, rgb.v.z))
            }
            signatures.append((preset, rgbSignature))
        }

        // Verify every pair of presets has a measurably distinct RGB palette.
        for i in 0..<signatures.count {
            for j in (i + 1)..<signatures.count {
                let (presetA, colorsA) = signatures[i]
                let (presetB, colorsB) = signatures[j]
                if colorsA.count != colorsB.count {
                    continue
                }
                let totalDiff = zip(colorsA, colorsB).reduce(0.0) { acc, pair in
                    let delta = pair.0 - pair.1
                    return acc + abs(delta.x) + abs(delta.y) + abs(delta.z)
                }
                XCTAssertGreaterThan(
                    totalDiff,
                    20.0,
                    "Presets \(presetA) and \(presetB) palettes are unexpectedly identical (diff=\(totalDiff))",
                )
            }
        }
    }

    func testCustomColorfulColorsAndColorVectorNormalization() {
        let colors = TestPalette.quad.colors
        XCTAssertEqual(colors.count, 4)

        let last = ColorVector(colors[3], usingSpace: .rgb)
        XCTAssertEqual(last.v.x, 255, accuracy: 1.5)
        XCTAssertEqual(last.v.y, 220, accuracy: 1.5)
        XCTAssertEqual(last.v.z, 40, accuracy: 1.5)
        XCTAssertEqual(last.v.w, 128.0 / 255.0, accuracy: 0.01)

        // Grayscale color extraction.
        let gray = ColorVector(ColorElement(white: 0.5, alpha: 0.75), usingSpace: .rgb)
        assertFinite(gray.v, context: "grayscale")
        XCTAssertEqual(gray.v.x, gray.v.y, accuracy: 1.5)
        XCTAssertEqual(gray.v.y, gray.v.z, accuracy: 1.5)
        XCTAssertEqual(gray.v.w, 0.75, accuracy: 0.01)

        // Extended / out-of-range components clamp safely into [0, 255] / [0, 1].
        let outOfRange = ColorVector(ColorElement(red: 1.8, green: -0.4, blue: 0.5, alpha: 1.5), usingSpace: .rgb)
        assertFinite(outOfRange.v, context: "outOfRange")
        XCTAssertEqual(outOfRange.v.x, 255, accuracy: 1.0)
        XCTAssertEqual(outOfRange.v.y, 0, accuracy: 1.0)
        XCTAssertEqual(outOfRange.v.w, 1.0, accuracy: 0.01)
    }

    func testLerpableImplementationsAndClamping() {
        XCTAssertEqual(Float(0).lerp(to: 10, percent: 0.25), 2.5, accuracy: 1e-5)
        XCTAssertEqual(Double(10).lerp(to: 20, percent: 0.5), 15.0, accuracy: 1e-9)

        let coordA = MulticolorGradientView.Parameters.ColorStop.CoordinateVec2D(x: 0.1, y: 0.8)
        let coordB = MulticolorGradientView.Parameters.ColorStop.CoordinateVec2D(x: 0.9, y: 0.2)
        let mid = coordA.lerp(to: coordB, percent: 0.5)
        XCTAssertEqual(mid.x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(mid.y, 0.5, accuracy: 1e-9)

        let colorA = ColorVector(v: .init(10, 20, 30, 0.2), space: .lab)
        let colorB = ColorVector(v: .init(90, -20, 70, 1.0), space: .lab)
        XCTAssertEqual(colorA.lerp(to: colorB, percent: -0.5), colorA)
        XCTAssertEqual(colorA.lerp(to: colorB, percent: 0.0), colorA)
        XCTAssertEqual(colorA.lerp(to: colorB, percent: 1.0), colorB)
        XCTAssertEqual(colorA.lerp(to: colorB, percent: 1.5), colorB)

        let midColor = colorA.lerp(to: colorB, percent: 0.5)
        XCTAssertEqual(midColor.v.x, 50, accuracy: 1e-9)
        XCTAssertEqual(midColor.v.y, 0, accuracy: 1e-9)
        XCTAssertEqual(midColor.v.z, 50, accuracy: 1e-9)
        XCTAssertEqual(midColor.v.w, 0.6, accuracy: 1e-9)
    }

    // MARK: - Speckle, setColors & Animation Directors

    @MainActor
    func testSpeckleSetColorsOverloadsRepeatsTruncationAndTransition() {
        let view = AnimatedMulticolorGradientView()

        // Empty array falls back to a single zero LAB color.
        view.setColors([ColorVector](), animated: false, repeats: false)
        XCTAssertEqual(view.speckles.filter(\.enabled).count, 1)
        XCTAssertTrue(view.isColorTransitionCompleted())

        view.setColors([ColorVector](), animated: false, repeats: true)
        XCTAssertEqual(view.speckles.filter(\.enabled).count, Uniforms.COLOR_SLOT)

        // Preset with 4 colors: repeats false -> 4 enabled, repeats true -> 8 enabled.
        view.setColors(ColorfulPreset.aurora, animated: false, repeats: false)
        XCTAssertEqual(view.speckles.filter(\.enabled).count, 4)
        view.setColors(ColorfulPreset.aurora, animated: false, repeats: true)
        XCTAssertEqual(view.speckles.filter(\.enabled).count, Uniforms.COLOR_SLOT)

        // Custom ColorfulColors & [ColorElement] overloads, plus > 8 truncation.
        view.setColors(TestPalette.quad, animated: false, repeats: false)
        XCTAssertEqual(view.speckles.filter(\.enabled).count, 4)

        let twelveColors = (0..<12).map { idx in
            ColorElement(red: CGFloat(idx) / 11.0, green: 0.5, blue: 1.0 - CGFloat(idx) / 11.0, alpha: 1.0)
        }
        view.setColors(twelveColors, animated: false, repeats: false)
        XCTAssertEqual(view.speckles.filter(\.enabled).count, Uniforms.COLOR_SLOT)

        // Animated color transition starts unfinished and progresses cleanly toward target.
        view.transitionSpeed = 10.0
        view.setColors(ColorfulPreset.sunset, animated: true, repeats: true)
        XCTAssertFalse(view.isColorTransitionCompleted())
        XCTAssertTrue(view.shouldRenderNextFrameWithinSynchornization())

        for _ in 0..<60 {
            view.updateRenderParameters(deltaTime: 0.1)
        }
        for speckle in view.speckles where speckle.enabled {
            assertFinite(speckle.color.v, context: "transitioned speckle color")
            XCTAssertGreaterThan(speckle.transitionProgress.context.currentPos, 0.9)
        }
    }

    @MainActor
    func testCustomDirectorLifecycleReceivesAttachInitializeUpdateAndDetach() {
        let director = RecordingDirector()
        autoreleasepool {
            let view = AnimatedMulticolorGradientView(animationDirector: director)
            XCTAssertTrue(director.view === view)
            XCTAssertEqual(director.attachCount, 1)
            XCTAssertEqual(director.initializeCount, 1)

            view.updateRenderParameters(deltaTime: 0.016)
            XCTAssertEqual(director.updateDeltas, [0.016])
        }
        XCTAssertNil(director.view)
        XCTAssertEqual(director.detachCount, 1)
    }

    @MainActor
    func testRoundedRectangleDirectorClampingAndDirectionalMotion() {
        let director = SpeckleAnimationRoundedRectangleDirector(
            inset: 0.15,
            cornerRadius: 2.0,  // clamped to 0.5
            direction: .clockwise,
            movementRate: -5.0,  // clamped to 0
            positionResponseRate: -1.0,  // clamped to 0
        )
        XCTAssertEqual(director.cornerRadius, 0.5, accuracy: 1e-9)
        XCTAssertEqual(director.movementRate, 0, accuracy: 1e-9)
        XCTAssertEqual(director.positionResponseRate, 0, accuracy: 1e-9)

        let view = AnimatedMulticolorGradientView(animationDirector: director)
        view.setColors(.neon, animated: false, repeats: false)
        view.speed = 1.5

        director.movementRate = 0.5
        director.positionResponseRate = 2.0
        director.cornerRadius = 0.0  // sharp rectangle path
        director.update(deltaTime: 0)
        let initialPositions = view.speckles.prefix(4).map {
            SIMD2($0.position.x.context.currentPos, $0.position.y.context.currentPos)
        }

        // Advance clockwise and ensure finite displacement.
        for _ in 0..<10 {
            director.update(deltaTime: 0.05)
        }
        let cwPositions = view.speckles.prefix(4).map {
            SIMD2($0.position.x.context.currentPos, $0.position.y.context.currentPos)
        }
        let cwDisplacement = zip(initialPositions, cwPositions).reduce(0.0) { acc, pair in
            XCTAssertTrue(pair.1.x.isFinite && pair.1.y.isFinite)
            return acc + hypot(pair.1.x - pair.0.x, pair.1.y - pair.0.y)
        }
        XCTAssertGreaterThan(cwDisplacement, 0.05)

        // Exercise degenerate insets (negative outside unit square, 0.5 collapsed center, 1.0 upper bound).
        for inset in [-0.25, 0.0, 0.2, 0.5, 1.0] {
            director.inset = inset
            director.direction = inset == 0.2 ? .counterClockwise : .clockwise
            director.cornerRadius = inset == 0.2 ? 0.18 : 0.0
            director.update(deltaTime: 0.05)
            for speckle in view.speckles where speckle.enabled {
                XCTAssertTrue(speckle.position.x.context.currentPos.isFinite)
                XCTAssertTrue(speckle.position.y.context.currentPos.isFinite)
            }
        }
    }

    @MainActor
    func testParameterBoundaryValuesNeverProduceNaNOrInf() {
        let boundaryDoubles: [Double] = [0, -10, -0.0001, 1e-6, 0.01, 1.0, 50.0, 1000.0]
        let boundaryFrameLimits: [Int] = [-60, 0, 1, 15, 60, 240]

        for director in [
            SpeckleAnimationRandomDirector() as SpeckleAnimationDirector,
            SpeckleAnimationRoundedRectangleDirector(),
        ] {
            let view = AnimatedMulticolorGradientView(animationDirector: director)
            view.setColors(.appleIntelligence, animated: false)

            for (index, value) in boundaryDoubles.enumerated() {
                view.speed = value
                view.bias = value
                view.noise = value
                view.transitionSpeed = value
                view.renderScale = value
                view.frameLimit = boundaryFrameLimits[index % boundaryFrameLimits.count]

                view.updateRenderParameters(deltaTime: 1.0 / 60.0)

                XCTAssertTrue(view.parameters.bias.isFinite)
                XCTAssertTrue(view.parameters.power.isFinite)
                XCTAssertTrue(view.parameters.noise.isFinite)
                for stop in view.parameters.points {
                    assertFinite(stop.color.v, context: "boundary stop color value=\(value)")
                    XCTAssertTrue(stop.position.x.isFinite, "x not finite for value=\(value)")
                    XCTAssertTrue(stop.position.y.isFinite, "y not finite for value=\(value)")
                }
            }
        }
    }

    @MainActor
    func testMulticolorGradientParametersEqualityControlsNeedsRender() {
        let view = MulticolorGradientView()
        XCTAssertFalse(view.needsRender)

        let stop = MulticolorGradientView.Parameters.ColorStop(
            color: ColorVector(ColorElement(red: 1, green: 0, blue: 0, alpha: 1), usingSpace: .lab),
            position: .init(x: 0.25, y: 0.75),
        )
        let params = MulticolorGradientView.Parameters(points: [stop], bias: 0.02, power: 3.5, noise: 4.0)

        view.parameters = params
        XCTAssertTrue(view.needsRender)

        view.renderIfNeeded()
        XCTAssertFalse(view.needsRender)

        // Assigning equal Parameters does not re-dirty needsRender.
        view.parameters = params
        XCTAssertFalse(view.needsRender)

        // Mutating any field dirties needsRender.
        var updated = params
        updated.noise = 8.0
        view.parameters = updated
        XCTAssertTrue(view.needsRender)
    }

    // MARK: - Helpers

    private func assertFinite(
        _ vector: SIMD4<Double>,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line,
    ) {
        XCTAssertTrue(vector.x.isFinite, "\(context).x is not finite", file: file, line: line)
        XCTAssertTrue(vector.y.isFinite, "\(context).y is not finite", file: file, line: line)
        XCTAssertTrue(vector.z.isFinite, "\(context).z is not finite", file: file, line: line)
        XCTAssertTrue(vector.w.isFinite, "\(context).w is not finite", file: file, line: line)
    }
}
