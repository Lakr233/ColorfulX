//
//  ContractAndInvariantTests.swift
//  ColorfulX
//

import Foundation
import Metal
import QuartzCore
import SwiftUI
import XCTest
import simd

@testable import ColorfulX

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

// MARK: - Contract Verification Helpers

private struct ContractPalette: ColorfulColors {
    var colors: [ColorElement] {
        [
            make(255, 64, 32),
            make(32, 192, 255, 192),
        ]
    }
}

#if canImport(UIKit)
    @MainActor
    private final class ContractMetalViewSubclass: UIMetalView {
        override var frame: CGRect { didSet {} }
        override var bounds: CGRect { didSet {} }
        override var center: CGPoint { didSet {} }
        override var isHidden: Bool { didSet {} }
        override var alpha: CGFloat { didSet {} }
        override func didMoveToWindow() { super.didMoveToWindow() }
        override func didMoveToSuperview() { super.didMoveToSuperview() }
        override func layoutSubviews() { super.layoutSubviews() }
    }
#elseif canImport(AppKit)
    @MainActor
    private final class ContractMetalViewSubclass: NSMetalView {
        override var frame: NSRect { didSet {} }
        override var isHidden: Bool { didSet {} }
        override var alphaValue: CGFloat { didSet {} }
        override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize) }
        override func viewDidHide() { super.viewDidHide() }
        override func viewDidUnhide() { super.viewDidUnhide() }
        override func viewDidMoveToSuperview() { super.viewDidMoveToSuperview() }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow() }
        override func layout() { super.layout() }
    }
#endif

@MainActor
private final class ContractMulticolorGradientViewSubclass: MulticolorGradientView {}

@MainActor
private final class ContractAnimatedGradientViewSubclass: AnimatedMulticolorGradientView {
    #if canImport(UIKit)
        override func didMoveToWindow() { super.didMoveToWindow() }
    #elseif canImport(AppKit)
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow() }
    #endif
}

@MainActor
private final class ContractDirectorSubclass: SpeckleAnimationDirector {
    private(set) var initializedIndices: [Int] = []
    private(set) var updatedIndices: [Int] = []

    override func attach(to view: AnimatedMulticolorGradientView) {
        super.attach(to: view)
    }

    override func detach() {
        super.detach()
    }

    override func initialize() {
        super.initialize()
    }

    override func update(deltaTime: Double) {
        super.update(deltaTime: deltaTime)
    }

    override func initializeSpeckle(_ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int) {
        initializedIndices.append(index)
        super.initializeSpeckle(&speckle, index: index)
    }

    override func updateSpeckle(_ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int, deltaTime: Double)
    {
        updatedIndices.append(index)
        advanceColorTransition(for: &speckle, deltaTime: deltaTime)
        super.updateSpeckle(&speckle, index: index, deltaTime: deltaTime)
    }
}

@MainActor
private final class ContractRandomDirectorSubclass: SpeckleAnimationRandomDirector {
    override func initializeSpeckle(_ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int) {
        super.initializeSpeckle(&speckle, index: index)
    }

    override func updateSpeckle(_ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int, deltaTime: Double)
    {
        super.updateSpeckle(&speckle, index: index, deltaTime: deltaTime)
    }
}

@MainActor
private final class ContractRoundedRectangleDirectorSubclass: SpeckleAnimationRoundedRectangleDirector {
    override func attach(to view: AnimatedMulticolorGradientView) {
        super.attach(to: view)
    }

    override func detach() {
        super.detach()
    }

    override func initialize() {
        super.initialize()
    }

    override func update(deltaTime: Double) {
        super.update(deltaTime: deltaTime)
    }

    override func initializeSpeckle(_ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int) {
        super.initializeSpeckle(&speckle, index: index)
    }

    override func updateSpeckle(_ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int, deltaTime: Double)
    {
        super.updateSpeckle(&speckle, index: index, deltaTime: deltaTime)
    }
}

private func assertConformsToSwiftUIView<T: View>(_: T) {}

#if canImport(UIKit)
    private func assertConformsToPlatformRepresentable<T: UIViewRepresentable>(_: T) {}
#elseif canImport(AppKit)
    private func assertConformsToPlatformRepresentable<T: NSViewRepresentable>(_: T) {}
#endif

private func assertConformsToSendable<T: Sendable>(_: T) {}
private func assertConformsToHashable<T: Hashable>(_: T) {}

// MARK: - Contract & Invariant Tests

final class ContractAndInvariantTests: XCTestCase {
    // MARK: - 1. Public API Surface Contract

    @MainActor
    func testPublicAPISurfaceContract() throws {
        // Typealiases: ColorSpace, ColorElement, MetalView
        let labSpace: ColorSpace = .lab
        let rgbSpace: ColorSpace = .rgb
        XCTAssertEqual(labSpace, ColorVector.Space.lab)
        XCTAssertEqual(rgbSpace, ColorVector.Space.rgb)

        #if canImport(UIKit)
            let elementType: UIColor.Type = ColorElement.self
            let metalViewType: UIMetalView.Type = MetalView.self
            XCTAssertTrue(elementType == UIColor.self)
            XCTAssertTrue(metalViewType == UIMetalView.self)
        #elseif canImport(AppKit)
            let elementType: NSColor.Type = ColorElement.self
            let metalViewType: NSMetalView.Type = MetalView.self
            XCTAssertTrue(elementType == NSColor.self)
            XCTAssertTrue(metalViewType == NSMetalView.self)
        #endif

        // Protocol: ColorfulColors + default make(_:_:_:_:) with default & explicit alpha
        let palette = ContractPalette()
        let existentialPalette: any ColorfulColors = palette
        XCTAssertEqual(palette.colors.count, 2)
        XCTAssertEqual(existentialPalette.colors.count, 2)
        let defaultAlphaElement = palette.make(100, 150, 200)
        let customAlphaElement = existentialPalette.make(100, 150, 200, 128)
        XCTAssertEqual(ColorVector(defaultAlphaElement, usingSpace: .rgb).v.w, 1.0, accuracy: 0.01)
        XCTAssertEqual(ColorVector(customAlphaElement, usingSpace: .rgb).v.w, 128.0 / 255.0, accuracy: 0.01)

        // External extension: ColorVector.init(_:usingSpace:)
        let rgbVector = ColorVector(defaultAlphaElement)
        let labVector = ColorVector(customAlphaElement, usingSpace: .lab)
        XCTAssertEqual(rgbVector.space, .rgb)
        XCTAssertEqual(labVector.space, .lab)

        // Enum: ColorfulPreset (all 19 cases, RawRepresentable, CaseIterable, Hashable, Sendable, ColorfulColors)
        let expectedPresets: [ColorfulPreset] = [
            .sunrise, .sunset, .love, .ocean, .barbie, .starry, .jelly, .lavandula, .watermelon,
            .dandelion, .lemon, .spring, .summer, .autumn, .winter, .neon, .aurora,
            .appleIntelligence, .colorful,
        ]
        XCTAssertEqual(ColorfulPreset.allCases, expectedPresets)
        XCTAssertEqual(Set(ColorfulPreset.allCases).count, expectedPresets.count)
        assertConformsToSendable(ColorfulPreset.aurora)
        assertConformsToHashable(ColorfulPreset.aurora)
        for preset in ColorfulPreset.allCases {
            XCTAssertEqual(ColorfulPreset(rawValue: preset.rawValue), preset)
            XCTAssertFalse(preset.hint.isEmpty)
            XCTAssertFalse(preset.colors.isEmpty)
        }
        XCTAssertEqual(ColorfulPreset.appleIntelligence.hint, "AI")
        XCTAssertEqual(ColorfulPreset.aurora.hint, "Aurora")

        // Structs: CoordinateVec2D, ColorStop, Parameters
        let coordA = MulticolorGradientView.Parameters.ColorStop.CoordinateVec2D(x: 0.2, y: 0.3)
        let coordB = MulticolorGradientView.Parameters.ColorStop.CoordinateVec2D(x: 0.8, y: 0.7)
        let coordMid = coordA.lerp(to: coordB, percent: 0.5)
        XCTAssertEqual(coordA.x, 0.2)
        XCTAssertEqual(coordA.y, 0.3)
        XCTAssertEqual(coordMid.x, 0.5, accuracy: 1e-12)
        XCTAssertEqual(coordMid.y, 0.5, accuracy: 1e-12)
        assertConformsToSendable(coordA)

        let stop = MulticolorGradientView.Parameters.ColorStop(color: labVector, position: coordA)
        XCTAssertEqual(stop.color, labVector)
        XCTAssertEqual(stop.position, coordA)
        assertConformsToSendable(stop)

        let defaultParameters = MulticolorGradientView.Parameters()
        XCTAssertTrue(defaultParameters.points.isEmpty)
        XCTAssertEqual(defaultParameters.bias, 0.01)
        XCTAssertEqual(defaultParameters.power, 4)
        XCTAssertEqual(defaultParameters.noise, 0)

        var customParameters = MulticolorGradientView.Parameters(
            points: [stop],
            bias: 0.02,
            power: 3.5,
            noise: 1.5
        )
        customParameters.bias = 0.03
        customParameters.power = 2.5
        customParameters.noise = 2.0
        customParameters.points = [stop]
        XCTAssertNotEqual(defaultParameters, customParameters)
        assertConformsToSendable(customParameters)

        // Struct: AnimatedMulticolorGradientView.Speckle
        let defaultSpeckle = AnimatedMulticolorGradientView.Speckle()
        XCTAssertFalse(defaultSpeckle.enabled)
        XCTAssertTrue(defaultSpeckle.isTransitionCompleted)
        XCTAssertEqual(defaultSpeckle.color.space, .lab)

        var customSpeckle = AnimatedMulticolorGradientView.Speckle(
            enabled: true,
            targetColor: labVector,
            previousColor: .init(space: .lab),
            transitionProgress: 0.5,
            position: .init()
        )
        XCTAssertFalse(customSpeckle.isTransitionCompleted)
        customSpeckle.enabled = false
        customSpeckle.targetColor = labVector
        customSpeckle.previousColor = labVector
        _ = customSpeckle.transitionProgress
        _ = customSpeckle.position
        XCTAssertEqual(customSpeckle.color.space, .lab)

        // Open classes: UIMetalView / NSMetalView, MulticolorGradientView
        let metalViewSub = ContractMetalViewSubclass()
        metalViewSub.isHidden = false
        let metalViewBaseCheck: MetalView = metalViewSub
        XCTAssertTrue(metalViewBaseCheck === metalViewSub)
        let staticView = MulticolorGradientView()
        let staticViewSub = ContractMulticolorGradientViewSubclass()
        let staticAsMetalView: MetalView = staticView
        XCTAssertTrue(staticAsMetalView === staticView)
        staticView.parameters = customParameters
        staticView.renderScale = 0.5
        XCTAssertEqual(staticView.parameters, customParameters)
        if staticView.metalLink != nil {
            XCTAssertEqual(staticView.renderScale, 0.5, accuracy: 1e-9)
        }
        staticViewSub.parameters = defaultParameters
        XCTAssertEqual(staticViewSub.parameters, defaultParameters)

        // Open classes: SpeckleAnimationDirector, SpeckleAnimationRandomDirector, SpeckleAnimationRoundedRectangleDirector + Direction
        let baseDirector = SpeckleAnimationDirector()
        let customDirector = ContractDirectorSubclass()
        let randomDirector = SpeckleAnimationRandomDirector()
        let randomDirectorSub = ContractRandomDirectorSubclass()
        let roundedDefaultDirector = SpeckleAnimationRoundedRectangleDirector()
        let roundedCustomDirector = SpeckleAnimationRoundedRectangleDirector(
            inset: 0.15,
            cornerRadius: 0.2,
            direction: .counterClockwise,
            movementRate: 0.3,
            positionResponseRate: 0.6
        )
        let roundedDirectorSub = ContractRoundedRectangleDirectorSubclass()

        let clockwise: SpeckleAnimationRoundedRectangleDirector.Direction = .clockwise
        let counterClockwise: SpeckleAnimationRoundedRectangleDirector.Direction = .counterClockwise
        XCTAssertNotEqual(clockwise, counterClockwise)
        assertConformsToHashable(clockwise)
        assertConformsToSendable(clockwise)

        roundedCustomDirector.direction = .clockwise
        roundedCustomDirector.inset = 0.12
        roundedCustomDirector.cornerRadius = 0.16
        roundedCustomDirector.movementRate = 0.4
        roundedCustomDirector.positionResponseRate = 0.7
        XCTAssertEqual(roundedCustomDirector.direction, .clockwise)
        XCTAssertEqual(roundedCustomDirector.inset, 0.12, accuracy: 1e-9)
        XCTAssertEqual(roundedCustomDirector.cornerRadius, 0.16, accuracy: 1e-9)
        XCTAssertEqual(roundedCustomDirector.movementRate, 0.4, accuracy: 1e-9)
        XCTAssertEqual(roundedCustomDirector.positionResponseRate, 0.7, accuracy: 1e-9)

        #if os(macOS) && DEBUG
            roundedCustomDirector.debugPointRadius = 6.0
            roundedCustomDirector.debugPointColor = NSColor.systemGreen.cgColor
            roundedCustomDirector.debugPathColor = NSColor.systemPurple.cgColor
            roundedCustomDirector.debugPathLineWidth = 1.5
            roundedCustomDirector.debugVisualizationEnabled = true
            roundedCustomDirector.debugVisualizationEnabled = false
            XCTAssertEqual(roundedCustomDirector.debugPointRadius, 6.0)
            XCTAssertEqual(roundedCustomDirector.debugPathLineWidth, 1.5)
        #endif

        // Open class: AnimatedMulticolorGradientView + both initializers + all 4 setColors overloads
        let defaultAnimatedView = AnimatedMulticolorGradientView()
        let directedAnimatedView = AnimatedMulticolorGradientView(animationDirector: customDirector)
        let subclassAnimatedView = ContractAnimatedGradientViewSubclass(animationDirector: roundedDirectorSub)
        XCTAssertTrue(directedAnimatedView.animationDirector === customDirector)
        XCTAssertTrue(customDirector.view === directedAnimatedView)
        XCTAssertEqual(customDirector.initializedIndices.count, Uniforms.COLOR_SLOT)

        directedAnimatedView.speed = 1.25
        directedAnimatedView.bias = 0.02
        directedAnimatedView.noise = 3.0
        directedAnimatedView.transitionSpeed = 2.0
        directedAnimatedView.frameLimit = 60
        directedAnimatedView.renderInputWasModified = true
        _ = directedAnimatedView.lastRenderParametersUpdate
        _ = directedAnimatedView.lastRenderExecution
        _ = directedAnimatedView.speckles
        _ = directedAnimatedView.shouldRenderNextFrameWithinSynchornization()
        customDirector.update(deltaTime: 0.016)
        customDirector.updateColorStops()
        XCTAssertEqual(customDirector.updatedIndices.count, Uniforms.COLOR_SLOT)

        // All 4 AnimatedMulticolorGradientView.setColors overloads
        directedAnimatedView.setColors([labVector], animated: false, repeats: false)
        XCTAssertEqual(directedAnimatedView.speckles.filter(\.enabled).count, 1)

        directedAnimatedView.setColors(ColorfulPreset.aurora, animated: false, repeats: true)
        XCTAssertEqual(directedAnimatedView.speckles.filter(\.enabled).count, Uniforms.COLOR_SLOT)

        directedAnimatedView.setColors(existentialPalette, animated: false, repeats: false)
        XCTAssertEqual(directedAnimatedView.speckles.filter(\.enabled).count, 2)

        directedAnimatedView.setColors([defaultAlphaElement, customAlphaElement], animated: true, repeats: true)
        XCTAssertEqual(directedAnimatedView.speckles.filter(\.enabled).count, Uniforms.COLOR_SLOT)

        // Default arguments on setColors
        defaultAnimatedView.setColors(.ocean)
        XCTAssertEqual(defaultAnimatedView.speckles.filter(\.enabled).count, Uniforms.COLOR_SLOT)
        _ = subclassAnimatedView.speckles
        _ = baseDirector.view
        _ = randomDirector.view
        _ = randomDirectorSub.view
        _ = roundedDefaultDirector.view

        // SwiftUI wrappers: MulticolorGradient & MulticolorGradientViewRepresentable
        let staticSwiftUIFromBinding = MulticolorGradient(parameters: .constant(customParameters))
        let staticSwiftUIFromValue = MulticolorGradient(parameters: customParameters)
        assertConformsToSwiftUIView(staticSwiftUIFromBinding)
        assertConformsToSwiftUIView(staticSwiftUIFromValue)
        _ = staticSwiftUIFromBinding.body
        _ = staticSwiftUIFromValue.body

        let staticRepresentable = MulticolorGradientViewRepresentable(parameters: .constant(customParameters))
        assertConformsToPlatformRepresentable(staticRepresentable)
        staticRepresentable.updatePropertyToView(staticViewSub)
        XCTAssertEqual(staticViewSub.parameters, customParameters)

        // SwiftUI wrapper: AnimatedMulticolorGradientViewRepresentable
        let animatedRepresentableDefault = AnimatedMulticolorGradientViewRepresentable(color: .constant([labVector]))
        let animatedRepresentableFull = AnimatedMulticolorGradientViewRepresentable(
            color: .constant([labVector]),
            speed: .constant(1.5),
            bias: .constant(0.02),
            noise: .constant(2.0),
            transitionSpeed: .constant(3.25),
            frameLimit: .constant(30),
            renderScale: .constant(0.75),
            animationDirector: SpeckleAnimationRoundedRectangleDirector(),
            repeats: false
        )
        assertConformsToPlatformRepresentable(animatedRepresentableDefault)
        assertConformsToPlatformRepresentable(animatedRepresentableFull)
        animatedRepresentableFull.updatePropertyToView(defaultAnimatedView, initialSetup: true)
        XCTAssertEqual(defaultAnimatedView.speed, 1.5)
        XCTAssertEqual(defaultAnimatedView.bias, 0.02)
        XCTAssertEqual(defaultAnimatedView.noise, 2.0)
        XCTAssertEqual(defaultAnimatedView.transitionSpeed, 3.25)
        XCTAssertEqual(defaultAnimatedView.frameLimit, 30)

        // SwiftUI wrapper: ALL 5 ColorfulView.init overloads (both default-arg and full-arg forms)
        let colorfulViewDefaults: [ColorfulView] = [
            ColorfulView(color: Binding<[Color]>.constant([.red, .blue])),
            ColorfulView(color: [Color.red, Color.green]),
            ColorfulView(color: Binding<ColorfulPreset>.constant(.ocean)),
            ColorfulView(color: ColorfulPreset.sunrise),
            ColorfulView(color: existentialPalette),
        ]
        let colorfulViewFull: [ColorfulView] = [
            ColorfulView(
                color: Binding<[Color]>.constant([.red, .blue]),
                speed: .constant(1.0),
                bias: .constant(0.01),
                noise: .constant(0),
                transitionSpeed: .constant(5),
                frameLimit: .constant(0),
                renderScale: .constant(1.0),
                animationDirector: SpeckleAnimationRandomDirector(),
                repeats: true
            ),
            ColorfulView(
                color: [Color.red, Color.green, Color.blue],
                speed: .constant(1.0),
                bias: .constant(0.01),
                noise: .constant(0),
                transitionSpeed: .constant(5),
                frameLimit: .constant(0),
                renderScale: .constant(1.0),
                animationDirector: SpeckleAnimationRandomDirector(),
                repeats: false
            ),
            ColorfulView(
                color: Binding<ColorfulPreset>.constant(.aurora),
                speed: .constant(1.0),
                bias: .constant(0.01),
                noise: .constant(0),
                transitionSpeed: .constant(5),
                frameLimit: .constant(0),
                renderScale: .constant(1.0),
                animationDirector: SpeckleAnimationRoundedRectangleDirector(),
                repeats: true
            ),
            ColorfulView(
                color: ColorfulPreset.sunset,
                speed: .constant(1.0),
                bias: .constant(0.01),
                noise: .constant(0),
                transitionSpeed: .constant(5),
                frameLimit: .constant(0),
                renderScale: .constant(1.0),
                animationDirector: SpeckleAnimationRandomDirector(),
                repeats: true
            ),
            ColorfulView(
                color: existentialPalette,
                speed: .constant(1.0),
                bias: .constant(0.01),
                noise: .constant(0),
                transitionSpeed: .constant(5),
                frameLimit: .constant(0),
                renderScale: .constant(1.0),
                animationDirector: SpeckleAnimationRandomDirector(),
                repeats: true
            ),
        ]
        for view in colorfulViewDefaults + colorfulViewFull {
            assertConformsToSwiftUIView(view)
            _ = view.body
        }

        // External extension: MTLDevice.createColorfulLibrary()
        let device = try requireMetalDevice()
        let library: any MTLLibrary = try device.createColorfulLibrary()
        XCTAssertNotNil(library.makeFunction(name: "blend_colors"))
    }

    @MainActor
    func testPrewarmBuildsThePipelineViewsUse() async throws {
        let device = try requireMetalDevice()
        await MulticolorGradientView.prewarm()
        let pipeline = try XCTUnwrap(
            MetalResourceCache.shared.computePipelineState(for: device, functionName: "blend_colors"))
        XCTAssertTrue(MulticolorGradientView().computePipelineState === pipeline)
        XCTAssertTrue(AnimatedMulticolorGradientView().computePipelineState === pipeline)
    }

    // MARK: - 2. Metal Uniforms ABI Layout

    func testUniformsMatchesMetalABIMemoryLayout() {
        XCTAssertEqual(MemoryLayout<Uniforms>.size, 208)
        XCTAssertEqual(MemoryLayout<Uniforms>.stride, 208)
        XCTAssertEqual(MemoryLayout<Uniforms>.alignment, 16)
        XCTAssertEqual(MemoryLayout<simd_int1>.size, 4)
        XCTAssertEqual(MemoryLayout<simd_float1>.size, 4)
        XCTAssertEqual(MemoryLayout<simd_float2>.stride, 8)
        XCTAssertEqual(MemoryLayout<simd_float4>.stride, 16)

        XCTAssertEqual(MemoryLayout<Uniforms>.offset(of: \Uniforms.pointCount), 0)
        XCTAssertEqual(MemoryLayout<Uniforms>.offset(of: \Uniforms.bias), 4)
        XCTAssertEqual(MemoryLayout<Uniforms>.offset(of: \Uniforms.power), 8)
        XCTAssertEqual(MemoryLayout<Uniforms>.offset(of: \Uniforms.noise), 12)
        XCTAssertEqual(MemoryLayout<Uniforms>.offset(of: \Uniforms.points), 16)
        XCTAssertEqual(MemoryLayout<Uniforms>.offset(of: \Uniforms.colors), 80)

        let stopCounts = [0, 3, 8, 10]
        for stopCount in stopCounts {
            let stops: [MulticolorGradientView.Parameters.ColorStop] = (0..<stopCount).map { idx in
                let fraction = Double(idx + 1) / Double(max(stopCount, 1))
                // Mix RGB and LAB inputs so Uniforms packing verifies LAB normalization too.
                let color: ColorVector =
                    idx.isMultiple(of: 2)
                    ? ColorVector(
                        v: SIMD4<Double>(
                            255 * fraction, 128 * (1 - fraction), 64 + 120 * fraction, 0.25 + 0.75 * fraction),
                        space: .rgb)
                    : ColorVector(
                        v: SIMD4<Double>(
                            20 + 60 * fraction, -30 + 60 * fraction, 40 - 80 * fraction, 0.5 + 0.5 * fraction),
                        space: .lab)
                return MulticolorGradientView.Parameters.ColorStop(
                    color: color,
                    position: .init(x: 0.05 + 0.09 * Double(idx), y: 0.95 - 0.08 * Double(idx))
                )
            }

            let parameters = MulticolorGradientView.Parameters(
                points: stops,
                bias: 0.0125 + Double(stopCount) * 0.001,
                power: 3.25 + Double(stopCount) * 0.1,
                noise: 1.5 + Double(stopCount) * 0.25
            )
            let expectedCount = min(stopCount, Uniforms.COLOR_SLOT)
            var uniforms = Uniforms(parameters: parameters)

            withUnsafeBytes(of: &uniforms) { raw in
                XCTAssertEqual(raw.count, 208)
                XCTAssertEqual(raw.load(fromByteOffset: 0, as: simd_int1.self), simd_int1(expectedCount))
                XCTAssertEqual(
                    raw.load(fromByteOffset: 4, as: simd_float1.self), simd_float1(parameters.bias), accuracy: 1e-6)
                XCTAssertEqual(
                    raw.load(fromByteOffset: 8, as: simd_float1.self), simd_float1(parameters.power), accuracy: 1e-6)
                XCTAssertEqual(
                    raw.load(fromByteOffset: 12, as: simd_float1.self), simd_float1(parameters.noise), accuracy: 1e-6)

                for slot in 0..<Uniforms.COLOR_SLOT {
                    let pointOffset = 16 + slot * MemoryLayout<simd_float2>.stride
                    let colorOffset = 80 + slot * MemoryLayout<simd_float4>.stride
                    let packedPoint = raw.load(fromByteOffset: pointOffset, as: simd_float2.self)
                    let packedColor = raw.load(fromByteOffset: colorOffset, as: simd_float4.self)

                    if slot < expectedCount {
                        let stop = stops[slot]
                        let expectedPoint = simd_float2(Float(stop.position.x), Float(stop.position.y))
                        let expectedLab = simd_float4(stop.color.color(in: .lab).v)
                        XCTAssertEqual(
                            packedPoint.x, expectedPoint.x, accuracy: 1e-6, "stopCount=\(stopCount) slot=\(slot)")
                        XCTAssertEqual(
                            packedPoint.y, expectedPoint.y, accuracy: 1e-6, "stopCount=\(stopCount) slot=\(slot)")
                        XCTAssertEqual(
                            packedColor.x, expectedLab.x, accuracy: 1e-5, "stopCount=\(stopCount) slot=\(slot)")
                        XCTAssertEqual(
                            packedColor.y, expectedLab.y, accuracy: 1e-5, "stopCount=\(stopCount) slot=\(slot)")
                        XCTAssertEqual(
                            packedColor.z, expectedLab.z, accuracy: 1e-5, "stopCount=\(stopCount) slot=\(slot)")
                        XCTAssertEqual(
                            packedColor.w, expectedLab.w, accuracy: 1e-5, "stopCount=\(stopCount) slot=\(slot)")
                    } else {
                        XCTAssertEqual(
                            packedPoint, .zero,
                            "Expected zero point for unused slot \(slot) when stopCount=\(stopCount)")
                        XCTAssertEqual(
                            packedColor, .zero,
                            "Expected zero color for unused slot \(slot) when stopCount=\(stopCount)")
                        for byteIndex in pointOffset..<(pointOffset + MemoryLayout<simd_float2>.size) {
                            XCTAssertEqual(raw[byteIndex], 0, "Expected zero byte at offset \(byteIndex)")
                        }
                        for byteIndex in colorOffset..<(colorOffset + MemoryLayout<simd_float4>.size) {
                            XCTAssertEqual(raw[byteIndex], 0, "Expected zero byte at offset \(byteIndex)")
                        }
                    }
                }
            }
        }
    }

    // MARK: - 3. Shader / Swift Constant Parity

    func testCompiledShaderMatchesSwiftUniforms() throws {
        guard #available(macOS 13.0, iOS 16.0, tvOS 16.0, *) else { throw XCTSkip("Requires MTLBinding reflection") }
        let device = try requireMetalDevice()
        let kernel = try XCTUnwrap(device.createColorfulLibrary().makeFunction(name: "blend_colors"))
        var reflection: MTLComputePipelineReflection?
        _ = try device.makeComputePipelineState(
            function: kernel, options: [.bindingInfo, .bufferTypeInfo], reflection: &reflection)
        let bindings = try XCTUnwrap(reflection).bindings

        let texture = try XCTUnwrap(bindings.first { $0.type == .texture } as? any MTLTextureBinding)
        XCTAssertEqual(texture.index, 4)
        XCTAssertEqual(texture.access, .writeOnly)

        let buffer = try XCTUnwrap(bindings.first { $0.type == .buffer } as? any MTLBufferBinding)
        XCTAssertEqual(buffer.index, 0)
        XCTAssertEqual(buffer.bufferDataSize, MemoryLayout<Uniforms>.size)

        let uniforms = try XCTUnwrap(buffer.bufferStructType)
        let offsets: [(name: String, offset: Int?)] = [
            ("point_count", MemoryLayout<Uniforms>.offset(of: \.pointCount)),
            ("bias", MemoryLayout<Uniforms>.offset(of: \.bias)),
            ("power", MemoryLayout<Uniforms>.offset(of: \.power)),
            ("noise", MemoryLayout<Uniforms>.offset(of: \.noise)),
            ("points", MemoryLayout<Uniforms>.offset(of: \.points)),
            ("colors", MemoryLayout<Uniforms>.offset(of: \.colors)),
        ]
        XCTAssertEqual(uniforms.members.map(\.name), offsets.map(\.name))
        for (name, offset) in offsets {
            XCTAssertEqual(uniforms.memberByName(name)?.offset, offset, "\(name) offset")
        }
        for name in ["points", "colors"] {
            let array = try XCTUnwrap(uniforms.memberByName(name)?.arrayType())
            XCTAssertEqual(array.arrayLength, Uniforms.COLOR_SLOT, "\(name) length")
        }
    }

    // MARK: - 4. Analytical Rounded-Rectangle Path Geometric Invariants

    @MainActor
    func testRoundedRectangleAnalyticalPathInvariants() {
        // 4a. Sharp rectangle exact corner alignment (cornerRadius == 0, inset == 0.1)
        let sharpDirector = SpeckleAnimationRoundedRectangleDirector(inset: 0.1, cornerRadius: 0.0)
        let expectedCorners: [(Double, Double, Double)] = [
            (0.0, 0.1, 0.1),
            (0.25, 0.9, 0.1),
            (0.5, 0.9, 0.9),
            (0.75, 0.1, 0.9),
            (1.0, 0.1, 0.1),
        ]
        for (progress, expectedX, expectedY) in expectedCorners {
            let pt = sharpDirector.samplePoint(at: progress)
            XCTAssertEqual(pt.x, expectedX, accuracy: 1e-9, "progress=\(progress)")
            XCTAssertEqual(pt.y, expectedY, accuracy: 1e-9, "progress=\(progress)")
        }

        // 4b. Circle limit (inset == 0.1, cornerRadius == 0.4 -> half == 0.4)
        let circleDirector = SpeckleAnimationRoundedRectangleDirector(inset: 0.1, cornerRadius: 0.4)
        let circleSamples = 200
        for idx in 0..<circleSamples {
            let t = Double(idx) / Double(circleSamples)
            let pt = circleDirector.samplePoint(at: t)
            let radius = hypot(pt.x - 0.5, pt.y - 0.5)
            XCTAssertEqual(radius, 0.4, accuracy: 1e-9, "circle radius mismatch at t=\(t)")
        }

        // 4c. Constant arc-length speed & C0 continuity across 400 uniform samples
        let roundedDirector = SpeckleAnimationRoundedRectangleDirector(inset: 0.1, cornerRadius: 0.18)
        let sampleCount = 400
        let points = (0..<sampleCount).map { roundedDirector.samplePoint(at: Double($0) / Double(sampleCount)) }

        let half = 0.4
        let cornerRadius = 0.18
        let expectedPerimeter = 4 * (2 * (half - cornerRadius) + 0.5 * .pi * cornerRadius)
        let expectedStep = expectedPerimeter / Double(sampleCount)

        var minChord = Double.greatestFiniteMagnitude
        var maxChord = 0.0
        for idx in 0..<sampleCount {
            let curr = points[idx]
            let next = points[(idx + 1) % sampleCount]
            XCTAssertGreaterThanOrEqual(curr.x, 0.1 - 1e-9)
            XCTAssertLessThanOrEqual(curr.x, 0.9 + 1e-9)
            XCTAssertGreaterThanOrEqual(curr.y, 0.1 - 1e-9)
            XCTAssertLessThanOrEqual(curr.y, 0.9 + 1e-9)

            let chord = hypot(next.x - curr.x, next.y - curr.y)
            minChord = min(minChord, chord)
            maxChord = max(maxChord, chord)
            XCTAssertEqual(chord, expectedStep, accuracy: expectedStep * 0.005, "Non-uniform step at index \(idx)")
        }
        XCTAssertLessThan(maxChord / minChord, 1.01, "Arc-length parameterization should have near-constant speed")

        // Explicit seam continuity check across t = 0.999 -> 0.0
        let seamPrev = roundedDirector.samplePoint(at: 0.999)
        let seamOrigin = roundedDirector.samplePoint(at: 0.0)
        let seamChord = hypot(seamOrigin.x - seamPrev.x, seamOrigin.y - seamPrev.y)
        XCTAssertEqual(seamChord, expectedPerimeter * 0.001, accuracy: 1e-4)

        // 4d. 90-degree clockwise rotational symmetry around (0.5, 0.5)
        for idx in 0..<40 {
            let t = Double(idx) / 40.0
            let p = roundedDirector.samplePoint(at: t)
            let pQuarter = roundedDirector.samplePoint(at: t + 0.25)
            let expectedX = 0.5 - (p.y - 0.5)
            let expectedY = 0.5 + (p.x - 0.5)
            XCTAssertEqual(pQuarter.x, expectedX, accuracy: 1e-9, "90-deg symmetry x mismatch at t=\(t)")
            XCTAssertEqual(pQuarter.y, expectedY, accuracy: 1e-9, "90-deg symmetry y mismatch at t=\(t)")
        }

        // 4e. Wrap-around & edge safety
        let negQuarter = roundedDirector.samplePoint(at: -0.25)
        let threeQuarters = roundedDirector.samplePoint(at: 0.75)
        XCTAssertEqual(negQuarter.x, threeQuarters.x, accuracy: 1e-9)
        XCTAssertEqual(negQuarter.y, threeQuarters.y, accuracy: 1e-9)

        let overOne = roundedDirector.samplePoint(at: 1.25)
        let quarter = roundedDirector.samplePoint(at: 0.25)
        XCTAssertEqual(overOne.x, quarter.x, accuracy: 1e-9)
        XCTAssertEqual(overOne.y, quarter.y, accuracy: 1e-9)

        let tinyNeg = roundedDirector.samplePoint(at: -1e-17)
        XCTAssertTrue(tinyNeg.x.isFinite && tinyNeg.y.isFinite)
        XCTAssertGreaterThanOrEqual(tinyNeg.x, 0.1 - 1e-9)
        XCTAssertLessThanOrEqual(tinyNeg.x, 0.9 + 1e-9)
        XCTAssertGreaterThanOrEqual(tinyNeg.y, 0.1 - 1e-9)
        XCTAssertLessThanOrEqual(tinyNeg.y, 0.9 + 1e-9)
        XCTAssertEqual(tinyNeg.x, seamOrigin.x, accuracy: 1e-9)
        XCTAssertEqual(tinyNeg.y, seamOrigin.y, accuracy: 1e-9)

        for nonFinite in [Double.nan, .infinity, -.infinity] {
            let pt = roundedDirector.samplePoint(at: nonFinite)
            XCTAssertTrue(
                pt.x.isFinite && pt.y.isFinite, "Non-finite progress \(nonFinite) must yield finite coordinates")
        }

        // Negative inset extends cleanly outside [0, 1]
        let expandedDirector = SpeckleAnimationRoundedRectangleDirector(inset: -0.25, cornerRadius: 0.0)
        let expandedCorners: [(Double, Double, Double)] = [
            (0.0, -0.25, -0.25),
            (0.25, 1.25, -0.25),
            (0.5, 1.25, 1.25),
            (0.75, -0.25, 1.25),
        ]
        for (progress, expectedX, expectedY) in expandedCorners {
            let pt = expandedDirector.samplePoint(at: progress)
            XCTAssertEqual(pt.x, expectedX, accuracy: 1e-9, "expanded progress=\(progress)")
            XCTAssertEqual(pt.y, expectedY, accuracy: 1e-9, "expanded progress=\(progress)")
        }

        // Collapsed insets (0.5 and 1.0) return exact center (0.5, 0.5)
        for collapsedInset in [0.5, 1.0] {
            let collapsedDirector = SpeckleAnimationRoundedRectangleDirector(inset: collapsedInset, cornerRadius: 0.18)
            for t in [0.0, 0.13, 0.25, 0.5, 0.75, 0.99] {
                let pt = collapsedDirector.samplePoint(at: t)
                XCTAssertEqual(pt.x, 0.5, accuracy: 1e-12, "inset=\(collapsedInset) t=\(t)")
                XCTAssertEqual(pt.y, 0.5, accuracy: 1e-12, "inset=\(collapsedInset) t=\(t)")
            }
        }
    }

    // MARK: - 5. Memory Management & deinit Cleanup Invariants

    @MainActor
    func testViewsDirectorsAndMetalLinkDeallocateWithoutCycles() throws {
        let hasMetalDevice = MTLCreateSystemDefaultDevice() != nil

        // 5a. MulticolorGradientView + its MetalLink
        weak var weakStaticView: MulticolorGradientView?
        weak var weakStaticMetalLink: MetalLink?
        autoreleasepool {
            let view = MulticolorGradientView()
            view.parameters = .init(
                points: [.init(color: .init(space: .lab), position: .init(x: 0.5, y: 0.5))]
            )
            weakStaticView = view
            weakStaticMetalLink = view.metalLink
            withExtendedLifetime(view) {
                XCTAssertNotNil(weakStaticView)
                if hasMetalDevice {
                    XCTAssertNotNil(weakStaticMetalLink)
                }
            }
        }
        drainMainRunLoop()
        XCTAssertNil(weakStaticView, "MulticolorGradientView leaked")
        XCTAssertNil(weakStaticMetalLink, "MulticolorGradientView.metalLink leaked")

        // 5b. AnimatedMulticolorGradientView + SpeckleAnimationRoundedRectangleDirector (both owned & externally retained)
        weak var weakRoundedView: AnimatedMulticolorGradientView?
        weak var weakRoundedDirector: SpeckleAnimationRoundedRectangleDirector?
        weak var weakRoundedLink: MetalLink?
        autoreleasepool {
            let director = SpeckleAnimationRoundedRectangleDirector()
            let view = AnimatedMulticolorGradientView(animationDirector: director)
            view.setColors(.aurora, animated: false)
            view.updateRenderParameters(deltaTime: 0.016)
            weakRoundedView = view
            weakRoundedDirector = director
            weakRoundedLink = view.metalLink
            withExtendedLifetime(view) {
                XCTAssertTrue(director.view === view)
                if hasMetalDevice {
                    XCTAssertNotNil(weakRoundedLink)
                }
            }
        }
        drainMainRunLoop()
        XCTAssertNil(weakRoundedView, "AnimatedMulticolorGradientView (rounded) leaked")
        XCTAssertNil(weakRoundedDirector, "SpeckleAnimationRoundedRectangleDirector leaked")
        XCTAssertNil(weakRoundedLink, "AnimatedMulticolorGradientView (rounded) metalLink leaked")

        let retainedRoundedDirector = SpeckleAnimationRoundedRectangleDirector()
        weak var weakDetachedRoundedView: AnimatedMulticolorGradientView?
        autoreleasepool {
            let view = AnimatedMulticolorGradientView(animationDirector: retainedRoundedDirector)
            view.setColors(.neon, animated: false)
            #if os(macOS) && DEBUG
                view.frame = NSRect(x: 0, y: 0, width: 80, height: 80)
                retainedRoundedDirector.debugVisualizationEnabled = true
            #endif
            view.updateRenderParameters(deltaTime: 0.016)
            weakDetachedRoundedView = view
            withExtendedLifetime(view) {
                XCTAssertTrue(retainedRoundedDirector.view === view)
            }
        }
        drainMainRunLoop()
        XCTAssertNil(weakDetachedRoundedView, "AnimatedMulticolorGradientView with retained rounded director leaked")
        XCTAssertNil(retainedRoundedDirector.view, "Rounded director must detach in view deinit")

        // 5c. AnimatedMulticolorGradientView + SpeckleAnimationRandomDirector (both owned & externally retained)
        weak var weakRandomView: AnimatedMulticolorGradientView?
        weak var weakRandomDirector: SpeckleAnimationRandomDirector?
        weak var weakRandomLink: MetalLink?
        autoreleasepool {
            let director = SpeckleAnimationRandomDirector()
            let view = AnimatedMulticolorGradientView(animationDirector: director)
            view.setColors(.sunset, animated: false)
            view.updateRenderParameters(deltaTime: 0.016)
            weakRandomView = view
            weakRandomDirector = director
            weakRandomLink = view.metalLink
            withExtendedLifetime(view) {
                XCTAssertTrue(director.view === view)
                if hasMetalDevice {
                    XCTAssertNotNil(weakRandomLink)
                }
            }
        }
        drainMainRunLoop()
        XCTAssertNil(weakRandomView, "AnimatedMulticolorGradientView (random) leaked")
        XCTAssertNil(weakRandomDirector, "SpeckleAnimationRandomDirector leaked")
        XCTAssertNil(weakRandomLink, "AnimatedMulticolorGradientView (random) metalLink leaked")

        let retainedRandomDirector = SpeckleAnimationRandomDirector()
        weak var weakDetachedRandomView: AnimatedMulticolorGradientView?
        autoreleasepool {
            let view = AnimatedMulticolorGradientView(animationDirector: retainedRandomDirector)
            view.setColors(.ocean, animated: false)
            view.updateRenderParameters(deltaTime: 0.016)
            weakDetachedRandomView = view
            withExtendedLifetime(view) {
                XCTAssertTrue(retainedRandomDirector.view === view)
            }
        }
        drainMainRunLoop()
        XCTAssertNil(weakDetachedRandomView, "AnimatedMulticolorGradientView with retained random director leaked")
        XCTAssertNil(retainedRandomDirector.view, "Random director must detach in view deinit")

        // 5d. Standalone MetalLink
        if hasMetalDevice {
            weak var weakStandaloneMetalLink: MetalLink?
            try autoreleasepool {
                let link = try MetalLink()
                link.updateDrawableSize(withBounds: CGRect(x: 0, y: 0, width: 64, height: 64))
                link.onSynchronizationUpdate = {}
                link.displayLink.isPaused = true
                weakStandaloneMetalLink = link
                withExtendedLifetime(link) {
                    XCTAssertNotNil(weakStandaloneMetalLink)
                }
            }
            drainMainRunLoop()
            XCTAssertNil(weakStandaloneMetalLink, "Standalone MetalLink leaked")
        }
    }

    // MARK: - 6. LAB Color Space & previousColor Invariants

    @MainActor
    func testSpeckleColorSpaceInvariants() {
        // 6a. Speckle defaults
        let defaultSpeckle = AnimatedMulticolorGradientView.Speckle()
        XCTAssertFalse(defaultSpeckle.enabled)
        XCTAssertEqual(defaultSpeckle.targetColor.space, .lab)
        XCTAssertEqual(defaultSpeckle.previousColor.space, .lab)
        XCTAssertEqual(defaultSpeckle.targetColor, ColorVector(space: .lab))
        XCTAssertEqual(defaultSpeckle.previousColor, ColorVector(space: .lab))
        assertFinite(defaultSpeckle.targetColor.v, context: "default targetColor")
        assertFinite(defaultSpeckle.previousColor.v, context: "default previousColor")
        XCTAssertEqual(defaultSpeckle.transitionProgress.context.currentPos, 1.0, accuracy: 1e-9)
        XCTAssertEqual(defaultSpeckle.transitionProgress.context.targetPos, 1.0, accuracy: 1e-9)
        XCTAssertTrue(defaultSpeckle.isTransitionCompleted)
        XCTAssertEqual(defaultSpeckle.color.space, .lab)
        XCTAssertEqual(defaultSpeckle.color, defaultSpeckle.targetColor)

        // 6b. Direct Speckle color interpolation across clamped & interior progress values
        let labStart = ColorVector(v: SIMD4<Double>(20, -25, 10, 0.25), space: .lab)
        let labEnd = ColorVector(v: SIMD4<Double>(80, 35, -30, 0.75), space: .lab)
        for progress in [-0.25, 0.0, 0.25, 0.5, 0.75, 1.0, 1.25] {
            let speckle = AnimatedMulticolorGradientView.Speckle(
                enabled: true,
                targetColor: labEnd,
                previousColor: labStart,
                transitionProgress: progress
            )
            XCTAssertEqual(speckle.isTransitionCompleted, progress >= 1.0)
            XCTAssertEqual(speckle.color.space, .lab)
            assertFinite(speckle.color.v, context: "speckle.color progress=\(progress)")
            if progress <= 0 {
                XCTAssertEqual(speckle.color, labStart)
            } else if progress >= 1 {
                XCTAssertEqual(speckle.color, labEnd)
            } else if progress == 0.5 {
                XCTAssertEqual(speckle.color.v.x, 50, accuracy: 1e-9)
                XCTAssertEqual(speckle.color.v.y, 5, accuracy: 1e-9)
                XCTAssertEqual(speckle.color.v.z, -10, accuracy: 1e-9)
                XCTAssertEqual(speckle.color.v.w, 0.5, accuracy: 1e-9)
            }
        }

        // 6c. setColors conversion from RGB, extended, wide-gamut, and grayscale ColorElement into .lab
        let view = AnimatedMulticolorGradientView()
        let mixedElements: [ColorElement] = [
            ColorElement(red: 0.9, green: 0.2, blue: 0.1, alpha: 1.0),
            ColorElement(red: 1.8, green: -0.4, blue: 0.6, alpha: 1.4),
            ColorElement(white: 0.5, alpha: 0.75),
            ColorElement(white: 0.0, alpha: 0.0),
            ColorElement(white: 1.0, alpha: 1.0),
            ColorElement(displayP3Red: 1.0, green: 0.1, blue: 0.2, alpha: 0.9),
        ]
        view.setColors(mixedElements, animated: false, repeats: false)
        XCTAssertEqual(view.speckles.filter(\.enabled).count, mixedElements.count)

        for (idx, speckle) in view.speckles.enumerated() {
            XCTAssertEqual(speckle.targetColor.space, .lab)
            XCTAssertEqual(speckle.previousColor.space, .lab)
            XCTAssertEqual(speckle.color.space, .lab)
            assertFinite(speckle.targetColor.v, context: "mixed targetColor[\(idx)]")
            assertFinite(speckle.previousColor.v, context: "mixed previousColor[\(idx)]")
            assertFinite(speckle.color.v, context: "mixed color[\(idx)]")
            if idx < mixedElements.count {
                let expectedLab = ColorVector(mixedElements[idx], usingSpace: .lab)
                XCTAssertEqual(speckle.targetColor, expectedLab)
                XCTAssertEqual(speckle.previousColor, expectedLab)
                XCTAssertGreaterThanOrEqual(speckle.targetColor.v.w, 0)
                XCTAssertLessThanOrEqual(speckle.targetColor.v.w, 1)
                XCTAssertTrue(speckle.isTransitionCompleted)
            }
        }

        // Non-LAB ColorVector inputs are also normalized into .lab
        let rgbPalette = [
            ColorVector(v: SIMD4<Double>(255, 0, 0, 1), space: .rgb),
            ColorVector(v: SIMD4<Double>(0, 0, 255, 0.8), space: .rgb),
        ]
        view.setColors(rgbPalette, animated: false, repeats: false)
        let paletteAColors = view.speckles.prefix(2).map(\.color)
        for (idx, expectedSource) in rgbPalette.enumerated() {
            let speckle = view.speckles[idx]
            XCTAssertEqual(speckle.targetColor.space, .lab)
            XCTAssertEqual(speckle.previousColor.space, .lab)
            XCTAssertEqual(speckle.targetColor, expectedSource.color(in: .lab))
            XCTAssertEqual(speckle.previousColor, speckle.targetColor)
        }

        // 6d. Animated transition preserves previousColor and interpolates strictly in .lab
        let paletteB = [
            ColorVector(v: SIMD4<Double>(0, 220, 40, 1), space: .rgb),
            ColorVector(v: SIMD4<Double>(255, 220, 0, 0.5), space: .rgb),
        ]
        view.transitionSpeed = 2.0
        view.setColors(paletteB, animated: true, repeats: false)
        for idx in 0..<2 {
            let speckle = view.speckles[idx]
            XCTAssertEqual(speckle.previousColor, paletteAColors[idx])
            XCTAssertEqual(speckle.previousColor.space, .lab)
            XCTAssertEqual(speckle.targetColor.space, .lab)
            XCTAssertEqual(speckle.transitionProgress.context.currentPos, 0, accuracy: 1e-9)
            XCTAssertFalse(speckle.isTransitionCompleted)
            XCTAssertEqual(speckle.color, paletteAColors[idx])
        }

        for _ in 0..<5 {
            view.updateRenderParameters(deltaTime: 0.05)
        }
        let midFlightColors = view.speckles.prefix(2).map(\.color)
        for idx in 0..<2 {
            let speckle = view.speckles[idx]
            let progress = speckle.transitionProgress.context.currentPos
            XCTAssertGreaterThan(progress, 0)
            XCTAssertLessThan(progress, 1)
            XCTAssertEqual(speckle.color.space, .lab)
            assertFinite(speckle.color.v, context: "mid-flight speckle[\(idx)]")
            XCTAssertEqual(speckle.color, speckle.previousColor.lerp(to: speckle.targetColor, percent: progress))
        }
        XCTAssertEqual(view.parameters.points.count, 2)
        for stop in view.parameters.points {
            XCTAssertEqual(stop.color.space, .lab)
            assertFinite(stop.color.v, context: "parameter stop during transition")
        }

        // 6e. Mid-flight retargeting snapshots live interpolated color into previousColor
        let paletteC = [
            ColorVector(v: SIMD4<Double>(180, 40, 220, 0.9), space: .rgb),
            ColorVector(v: SIMD4<Double>(20, 180, 200, 0.7), space: .rgb),
        ]
        view.setColors(paletteC, animated: true, repeats: false)
        for idx in 0..<2 {
            let speckle = view.speckles[idx]
            XCTAssertEqual(speckle.previousColor, midFlightColors[idx])
            XCTAssertEqual(speckle.previousColor.space, .lab)
            XCTAssertEqual(speckle.targetColor.space, .lab)
            XCTAssertEqual(speckle.transitionProgress.context.currentPos, 0, accuracy: 1e-9)
        }

        // Re-applying identical targets does not reset transition progress or previousColor
        view.updateRenderParameters(deltaTime: 0.1)
        let savedProgress = view.speckles.prefix(2).map { $0.transitionProgress.context.currentPos }
        let savedPrevious = view.speckles.prefix(2).map(\.previousColor)
        view.setColors(paletteC, animated: true, repeats: false)
        for idx in 0..<2 {
            XCTAssertEqual(
                view.speckles[idx].transitionProgress.context.currentPos, savedProgress[idx], accuracy: 1e-12)
            XCTAssertEqual(view.speckles[idx].previousColor, savedPrevious[idx])
        }

        // Empty palette falls back to zero LAB color
        view.setColors([ColorVector](), animated: false, repeats: false)
        XCTAssertEqual(view.speckles.filter(\.enabled).count, 1)
        XCTAssertEqual(view.speckles[0].targetColor.space, .lab)
        XCTAssertEqual(view.speckles[0].previousColor.space, .lab)
        XCTAssertEqual(view.speckles[0].targetColor.v, .zero)
    }

    // MARK: - Helpers

    @MainActor
    private func drainMainRunLoop() {
        for _ in 0..<4 {
            autoreleasepool {
                CATransaction.flush()
                RunLoop.main.run(until: Date().addingTimeInterval(0.02))
            }
        }
    }

    private func assertFinite(
        _ vector: SIMD4<Double>,
        context: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertTrue(vector.x.isFinite, "\(context).x is not finite", file: file, line: line)
        XCTAssertTrue(vector.y.isFinite, "\(context).y is not finite", file: file, line: line)
        XCTAssertTrue(vector.z.isFinite, "\(context).z is not finite", file: file, line: line)
        XCTAssertTrue(vector.w.isFinite, "\(context).w is not finite", file: file, line: line)
    }
}
