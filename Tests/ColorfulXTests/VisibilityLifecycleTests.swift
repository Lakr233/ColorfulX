//
//  VisibilityLifecycleTests.swift
//  ColorfulX
//

import SwiftUI
import XCTest

@testable import ColorfulX

#if canImport(UIKit)
    import UIKit

    typealias PlatformView = UIView
    typealias PlatformWindow = UIWindow
#elseif canImport(AppKit)
    import AppKit

    typealias PlatformView = NSView
    typealias PlatformWindow = NSWindow
#endif

@MainActor
struct TestWindowHost {
    let window: PlatformWindow
    let container: PlatformView
}

@MainActor
func makeTestWindow(size: CGSize) throws -> TestWindowHost {
    #if targetEnvironment(macCatalyst)
        // Bare SwiftPM `xctest` on Mac Catalyst runs without a host UIApplication/NSApplication,
        // so instantiating UIWindow throws NSInternalInconsistencyException in UIKitMacHelper.
        let selector = NSSelectorFromString("sharedApplication")
        let hasHostApplication =
            UIApplication.responds(to: selector)
            && UIApplication.perform(selector)?.takeUnretainedValue() != nil
        try XCTSkipUnless(
            hasHostApplication,
            "UIWindow requires an active Mac Catalyst host application (unavailable in bare SwiftPM xctest)",
        )
    #endif
    #if canImport(UIKit)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.isHidden = false
        let container = UIView(frame: window.bounds)
        window.addSubview(container)
        return TestWindowHost(window: window, container: container)
    #elseif canImport(AppKit)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled],
            backing: .buffered,
            defer: false,
        )
        let container = window.contentView ?? NSView(frame: NSRect(origin: .zero, size: size))
        window.contentView = container
        return TestWindowHost(window: window, container: container)
    #endif
}

@MainActor
func layoutViewHierarchy(_ root: PlatformView, _ child: PlatformView? = nil) {
    #if canImport(UIKit)
        root.setNeedsLayout()
        root.layoutIfNeeded()
        child?.setNeedsLayout()
        child?.layoutIfNeeded()
    #elseif canImport(AppKit)
        root.needsLayout = true
        root.layoutSubtreeIfNeeded()
        child?.needsLayout = true
        child?.layoutSubtreeIfNeeded()
    #endif
}

@MainActor
func findDescendant<T: PlatformView>(ofType _: T.Type, in root: PlatformView) -> T? {
    if let match = root as? T {
        return match
    }
    for subview in root.subviews {
        if let found = findDescendant(ofType: T.self, in: subview) {
            return found
        }
    }
    return nil
}

@MainActor
private final class RecordingMetalView: MetalView {
    private(set) var vsyncCount = 0

    override func vsync() {
        super.vsync()
        vsyncCount += 1
    }

    func simulateVsync() {
        metalLink?.onSynchronizationUpdate?()
    }
}

private enum SwiftUITestPalette: ColorfulColors {
    case sample

    var colors: [ColorElement] {
        [make(12, 180, 190), make(240, 120, 90), make(110, 70, 220)]
    }
}

final class VisibilityLifecycleTests: XCTestCase {
    #if !canImport(UIKit) && canImport(AppKit)
        @MainActor
        func testAppKitFullVisibilityAndReparentingLifecycle() throws {
            _ = try requireMetalDevice()
            let host = try makeTestWindow(size: CGSize(width: 240, height: 240))
            let contentView = host.container

            let grandparent = NSView(frame: contentView.bounds)
            let parent = NSView(frame: contentView.bounds)
            let hiddenBucket = NSView(frame: contentView.bounds)
            hiddenBucket.isHidden = true
            let visibleBucket = NSView(frame: contentView.bounds)
            contentView.addSubview(hiddenBucket)
            contentView.addSubview(visibleBucket)

            let view = RecordingMetalView()
            let link = try XCTUnwrap(view.metalLink)

            // Detached & zero-sized starts unqualified and paused.
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 0)

            // Mounted with zero frame remains unqualified and paused.
            parent.addSubview(view)
            grandparent.addSubview(parent)
            contentView.addSubview(grandparent)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            // Non-zero frame activates qualification & DisplayLink.
            view.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Single-level parent hide pauses DisplayLink and skips vsync.
            parent.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Multi-level hide: unhiding only grandparent keeps paused.
            grandparent.isHidden = true
            grandparent.isHidden = false
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            // Unhide parent: resumes immediately.
            parent.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 2)

            // Reparent parent from hidden grandparent to visible contentView.
            grandparent.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            contentView.addSubview(parent)
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 3)

            // Reparent view directly into a hidden container, then back into a visible container.
            hiddenBucket.addSubview(view)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 3)

            visibleBucket.addSubview(view)
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 4)

            // Local isHidden, alphaValue, setFrameSize transitions.
            view.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)

            view.setFrameSize(.zero)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.setFrameSize(NSSize(width: 80, height: 80))
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)

            view.alphaValue = 0
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.alphaValue = 0.5
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)

            // Detach from window, then re-attach.
            view.removeFromSuperview()
            XCTAssertNil(view.window)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            visibleBucket.addSubview(view)
            XCTAssertNotNil(view.window)
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 5)
        }

        @MainActor
        func testAppKitAnimatedViewDefersInitialRenderWhileHiddenAndRendersOnUnhide() throws {
            _ = try requireMetalDevice()
            let host = try makeTestWindow(size: CGSize(width: 200, height: 200))
            let parent = NSView(frame: host.container.bounds)
            parent.isHidden = true
            host.container.addSubview(parent)

            let view = AnimatedMulticolorGradientView()
            view.setColors(.aurora, animated: false)
            view.speed = 0
            view.frame = NSRect(x: 0, y: 0, width: 120, height: 120)
            parent.addSubview(view)

            let link = try XCTUnwrap(view.metalLink)
            XCTAssertEqual(view.lastRenderExecution, 0)
            XCTAssertTrue(view.renderInputWasModified)
            XCTAssertTrue(link.displayLink.isPaused)

            // Simulated tick while still hidden must skip rendering and preserve dirty state.
            link.onSynchronizationUpdate?()
            XCTAssertEqual(view.lastRenderExecution, 0)
            XCTAssertTrue(view.renderInputWasModified)

            // Unhide: DisplayLink resumes and first tick executes initial render even with speed == 0.
            parent.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            XCTAssertTrue(view.shouldRenderNextFrameWithinSynchornization())

            layoutViewHierarchy(host.container, view)
            link.onSynchronizationUpdate?()
            XCTAssertGreaterThan(view.lastRenderExecution, 0)
            XCTAssertFalse(view.renderInputWasModified)
            XCTAssertEqual(view.parameters.points.count, Uniforms.COLOR_SLOT)
            XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 120, height: 120))
        }
    #endif

    #if canImport(UIKit)
        @MainActor
        func testUIKitFullVisibilityReparentingAndTransformLifecycle() throws {
            _ = try requireMetalDevice()
            let host = try makeTestWindow(size: CGSize(width: 240, height: 240))
            let window = host.window
            let contentView = host.container

            let grandparent = UIView(frame: contentView.bounds)
            let parent = UIView(frame: contentView.bounds)
            let hiddenBucket = UIView(frame: contentView.bounds)
            hiddenBucket.isHidden = true
            let visibleBucket = UIView(frame: contentView.bounds)
            contentView.addSubview(hiddenBucket)
            contentView.addSubview(visibleBucket)

            let view = RecordingMetalView()
            let link = try XCTUnwrap(view.metalLink)

            // Detached & zero bounds starts locally unqualified and paused.
            XCTAssertFalse(view.isLocallyQualifiedForUpdate)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            // Attached with zero bounds remains locally unqualified and paused.
            parent.addSubview(view)
            grandparent.addSubview(parent)
            contentView.addSubview(grandparent)
            XCTAssertFalse(view.isLocallyQualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            // Non-zero bounds qualifies and resumes DisplayLink.
            view.bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
            XCTAssertTrue(view.isLocallyQualifiedForUpdate)
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Immediate parent hidden: DisplayLink stays subscribed, vsync skipped.
            parent.isHidden = true
            XCTAssertTrue(view.isLocallyQualifiedForUpdate)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Multi-level hide: unhiding only grandparent still skips vsync.
            grandparent.isHidden = true
            grandparent.isHidden = false
            XCTAssertFalse(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Unhide parent: resumes immediately on next tick.
            parent.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 2)

            // Direct layer.isHidden mutation on ancestor is also caught.
            grandparent.layer.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 2)
            grandparent.layer.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)

            // Hidden UIWindow pauses updates without losing DisplayLink subscription.
            window.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 2)
            window.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)

            // Cross-container reparenting: visible -> hidden -> visible.
            hiddenBucket.addSubview(view)
            XCTAssertTrue(view.isLocallyQualifiedForUpdate)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 2)

            visibleBucket.addSubview(view)
            XCTAssertTrue(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 3)

            // Intermediate parent reparenting out of hidden grandparent.
            parent.addSubview(view)
            grandparent.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            visibleBucket.addSubview(parent)
            XCTAssertTrue(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 4)

            // Zero-scale transforms (both axes and single axis) skip vsync without stranding DisplayLink.
            for collapsed in [
                CGAffineTransform(scaleX: 0, y: 0),
                CGAffineTransform(scaleX: 0, y: 1),
                CGAffineTransform(scaleX: 1, y: 0),
            ] {
                view.transform = collapsed
                XCTAssertTrue(view.isLocallyQualifiedForUpdate)
                XCTAssertFalse(view.qualifiedForUpdate)
                XCTAssertFalse(link.displayLink.isPaused)
                view.simulateVsync()
                XCTAssertEqual(view.vsyncCount, 4)
            }

            view.transform = .identity
            XCTAssertTrue(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 5)

            // Local isHidden, alpha, zero bounds pause and resume DisplayLink.
            view.isHidden = true
            XCTAssertFalse(view.isLocallyQualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.isHidden = false
            XCTAssertFalse(link.displayLink.isPaused)

            view.alpha = 0
            XCTAssertFalse(view.isLocallyQualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.alpha = 0.8
            XCTAssertFalse(link.displayLink.isPaused)

            view.bounds = .zero
            XCTAssertFalse(view.isLocallyQualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.bounds = CGRect(x: 0, y: 0, width: 90, height: 90)
            XCTAssertFalse(link.displayLink.isPaused)

            // Detach and re-attach to window.
            view.removeFromSuperview()
            XCTAssertNil(view.window)
            XCTAssertFalse(view.isLocallyQualifiedForUpdate)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            visibleBucket.addSubview(view)
            XCTAssertNotNil(view.window)
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 6)
        }

        @MainActor
        func testUIKitAnimatedViewDefersInitialRenderWhileHiddenAndRendersOnUnhide() throws {
            _ = try requireMetalDevice()
            let host = try makeTestWindow(size: CGSize(width: 200, height: 200))
            let parent = UIView(frame: host.container.bounds)
            parent.isHidden = true
            host.container.addSubview(parent)

            let view = AnimatedMulticolorGradientView()
            view.setColors(.sunset, animated: false)
            view.speed = 0
            view.frame = CGRect(x: 0, y: 0, width: 120, height: 120)
            parent.addSubview(view)

            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            CATransaction.flush()

            let link = try XCTUnwrap(view.metalLink)
            XCTAssertEqual(view.lastRenderExecution, 0)
            XCTAssertTrue(view.renderInputWasModified)
            XCTAssertFalse(link.displayLink.isPaused)

            // Simulated tick while hidden skips rendering and preserves dirty flag.
            link.onSynchronizationUpdate?()
            XCTAssertEqual(view.lastRenderExecution, 0)
            XCTAssertTrue(view.renderInputWasModified)

            // Unhide: becomes qualified immediately and renders on first tick even with speed == 0.
            parent.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertTrue(view.shouldRenderNextFrameWithinSynchornization())

            layoutViewHierarchy(host.container, view)
            link.onSynchronizationUpdate?()
            XCTAssertGreaterThan(view.lastRenderExecution, 0)
            XCTAssertFalse(view.renderInputWasModified)
            XCTAssertEqual(view.parameters.points.count, Uniforms.COLOR_SLOT)
            XCTAssertEqual(link.metalLayer.drawableSize, CGSize(width: 120, height: 120))
        }
    #endif

    // MARK: - SwiftUI Hosting (ColorfulView & MulticolorGradient)

    @MainActor
    func testSwiftUIColorfulViewInitializersHostingHideRevealAndUpdates() throws {
        _ = try requireMetalDevice()

        // Verify all public ColorfulView & MulticolorGradient initializers construct cleanly.
        let bindingColorsView = ColorfulView(color: .constant([.red, .blue]))
        let staticColorsView = ColorfulView(color: [.green, .yellow])
        let bindingPresetView = ColorfulView(color: .constant(.aurora))
        let staticPresetView = ColorfulView(color: .sunset)
        let protocolPaletteView = ColorfulView(color: SwiftUITestPalette.sample)
        let staticGradient = MulticolorGradient(
            parameters: .init(
                points: [
                    .init(color: ColorVector(ColorElement.red, usingSpace: .lab), position: .init(x: 0, y: 0)),
                    .init(color: ColorVector(ColorElement.blue, usingSpace: .lab), position: .init(x: 1, y: 1)),
                ],
            ))
        _ = (
            bindingColorsView, staticColorsView, bindingPresetView, staticPresetView, protocolPaletteView,
            staticGradient
        )

        // Mount ColorfulView inside a hidden host container, then reveal and update properties.
        let initialView = ColorfulView(
            color: .aurora,
            speed: .constant(0),
            bias: .constant(0.01),
            noise: .constant(0),
            transitionSpeed: .constant(0),
            frameLimit: .constant(60),
            renderScale: .constant(0.5),
        )
        let updatedView = ColorfulView(
            color: .neon,
            speed: .constant(1.5),
            bias: .constant(0.03),
            noise: .constant(12),
            transitionSpeed: .constant(4),
            frameLimit: .constant(30),
            renderScale: .constant(1.0),
        )

        #if canImport(UIKit)
            let host = try makeTestWindow(size: CGSize(width: 160, height: 160))
            let window = host.window
            let wrapper = UIView(frame: host.container.bounds)
            wrapper.isHidden = true
            host.container.addSubview(wrapper)

            let hosting = UIHostingController(rootView: initialView)
            hosting.view.frame = wrapper.bounds
            wrapper.addSubview(hosting.view)
            layoutViewHierarchy(window, hosting.view)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            let metalView = try XCTUnwrap(findDescendant(ofType: AnimatedMulticolorGradientView.self, in: hosting.view))
            XCTAssertFalse(metalView.qualifiedForUpdate)
            XCTAssertEqual(metalView.speed, 0)
            XCTAssertEqual(metalView.bias, 0.01)
            XCTAssertEqual(metalView.frameLimit, 60)
            XCTAssertEqual(metalView.renderScale, 0.5)

            wrapper.isHidden = false
            layoutViewHierarchy(window, hosting.view)
            XCTAssertTrue(metalView.qualifiedForUpdate)

            hosting.rootView = updatedView
            layoutViewHierarchy(window, hosting.view)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            XCTAssertEqual(metalView.speed, 1.5)
            XCTAssertEqual(metalView.bias, 0.03)
            XCTAssertEqual(metalView.noise, 12)
            XCTAssertEqual(metalView.transitionSpeed, 4)
            XCTAssertEqual(metalView.frameLimit, 30)
            XCTAssertEqual(metalView.renderScale, 1.0)
        #elseif canImport(AppKit)
            let host = try makeTestWindow(size: CGSize(width: 160, height: 160))
            let wrapper = NSView(frame: host.container.bounds)
            wrapper.isHidden = true
            host.container.addSubview(wrapper)

            let hosting = NSHostingView(rootView: initialView)
            hosting.frame = wrapper.bounds
            wrapper.addSubview(hosting)
            layoutViewHierarchy(host.container, hosting)

            let metalView = try XCTUnwrap(findDescendant(ofType: AnimatedMulticolorGradientView.self, in: hosting))
            XCTAssertFalse(metalView.qualifiedForUpdate)
            XCTAssertTrue(try XCTUnwrap(metalView.metalLink).displayLink.isPaused)
            XCTAssertEqual(metalView.speed, 0)
            XCTAssertEqual(metalView.bias, 0.01)
            XCTAssertEqual(metalView.frameLimit, 60)
            XCTAssertEqual(metalView.renderScale, 0.5)

            wrapper.isHidden = false
            layoutViewHierarchy(host.container, hosting)
            XCTAssertTrue(metalView.qualifiedForUpdate)
            XCTAssertFalse(try XCTUnwrap(metalView.metalLink).displayLink.isPaused)

            hosting.rootView = updatedView
            layoutViewHierarchy(host.container, hosting)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            XCTAssertEqual(metalView.speed, 1.5)
            XCTAssertEqual(metalView.bias, 0.03)
            XCTAssertEqual(metalView.noise, 12)
            XCTAssertEqual(metalView.transitionSpeed, 4)
            XCTAssertEqual(metalView.frameLimit, 30)
            XCTAssertEqual(metalView.renderScale, 1.0)
        #endif
    }

    @MainActor
    func testSwiftUIMulticolorGradientHostedUpdatesParameters() throws {
        _ = try requireMetalDevice()

        let paramsA = MulticolorGradientView.Parameters(
            points: [
                .init(color: ColorVector(ColorElement.red, usingSpace: .lab), position: .init(x: 0, y: 0)),
                .init(color: ColorVector(ColorElement.blue, usingSpace: .lab), position: .init(x: 1, y: 1)),
            ],
            bias: 0.01,
            power: 4,
            noise: 0,
        )
        let paramsB = MulticolorGradientView.Parameters(
            points: [
                .init(color: ColorVector(ColorElement.green, usingSpace: .lab), position: .init(x: 0.2, y: 0.3)),
                .init(color: ColorVector(ColorElement.yellow, usingSpace: .lab), position: .init(x: 0.8, y: 0.7)),
            ],
            bias: 0.05,
            power: 2.5,
            noise: 10,
        )

        #if canImport(UIKit)
            let host = try makeTestWindow(size: CGSize(width: 120, height: 120))
            let window = host.window
            let hosting = UIHostingController(rootView: MulticolorGradient(parameters: paramsA))
            window.rootViewController = hosting
            hosting.view.frame = window.bounds
            layoutViewHierarchy(window, hosting.view)

            let metalView = try XCTUnwrap(findDescendant(ofType: MulticolorGradientView.self, in: hosting.view))
            XCTAssertEqual(metalView.parameters, paramsA)

            hosting.rootView = MulticolorGradient(parameters: paramsB)
            layoutViewHierarchy(window, hosting.view)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            XCTAssertEqual(metalView.parameters, paramsB)
        #elseif canImport(AppKit)
            let host = try makeTestWindow(size: CGSize(width: 120, height: 120))
            let hosting = NSHostingView(rootView: MulticolorGradient(parameters: paramsA))
            hosting.frame = host.container.bounds
            host.container.addSubview(hosting)
            layoutViewHierarchy(host.container, hosting)

            let metalView = try XCTUnwrap(findDescendant(ofType: MulticolorGradientView.self, in: hosting))
            XCTAssertEqual(metalView.parameters, paramsA)

            hosting.rootView = MulticolorGradient(parameters: paramsB)
            layoutViewHierarchy(host.container, hosting)
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            XCTAssertEqual(metalView.parameters, paramsB)
        #endif
    }

    #if os(macOS) && DEBUG
        @MainActor
        func testRoundedRectangleDirectorDebugOverlayToggle() {
            let director = SpeckleAnimationRoundedRectangleDirector()
            let view = AnimatedMulticolorGradientView(animationDirector: director)
            view.setColors(.aurora, animated: false, repeats: false)
            view.frame = NSRect(x: 0, y: 0, width: 120, height: 120)

            let initialSublayerCount = view.layer?.sublayers?.count ?? 0
            director.debugVisualizationEnabled = true
            director.update(deltaTime: 0.05)
            XCTAssertEqual(view.layer?.sublayers?.count, initialSublayerCount + 1)

            director.debugVisualizationEnabled = false
            XCTAssertEqual(view.layer?.sublayers?.count, initialSublayerCount)
        }
    #endif
}
