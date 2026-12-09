//
//  ColorfulXTests.swift
//  ColorfulX
//

@testable import ColorfulX
import Metal
import XCTest

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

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

final class ColorfulXTests: XCTestCase {
    func testMetalResourceCacheReusesResourcesPerDevice() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let cache = MetalResourceCache()

        let queueA = try XCTUnwrap(cache.commandQueue(for: device))
        let queueB = try XCTUnwrap(cache.commandQueue(for: device))
        XCTAssertTrue(queueA === queueB)

        let libraryA = try cache.library(for: device)
        let libraryB = try cache.library(for: device)
        XCTAssertTrue(libraryA === libraryB)

        let missing = try cache.computePipelineState(for: device, functionName: "does_not_exist")
        XCTAssertNil(missing)

        let pipelineA = try XCTUnwrap(cache.computePipelineState(for: device, functionName: "blend_colors"))
        let pipelineB = try XCTUnwrap(cache.computePipelineState(for: device, functionName: "blend_colors"))
        XCTAssertTrue(pipelineA === pipelineB)

        let publicLibraryA = try device.createColorfulLibrary()
        let publicLibraryB = try device.createColorfulLibrary()
        XCTAssertTrue(publicLibraryA === publicLibraryB)
    }

    func testMetalResourceCacheIsThreadSafe() async throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let cache = MetalResourceCache()

        let results = try await withThrowingTaskGroup(
            of: (ObjectIdentifier, ObjectIdentifier, ObjectIdentifier).self,
        ) { group in
            for _ in 0 ..< 16 {
                group.addTask {
                    let queue = try XCTUnwrap(cache.commandQueue(for: device))
                    let library = try cache.library(for: device)
                    let pipeline = try XCTUnwrap(cache.computePipelineState(for: device, functionName: "blend_colors"))
                    return (ObjectIdentifier(queue), ObjectIdentifier(library), ObjectIdentifier(pipeline))
                }
            }
            var collected: [(ObjectIdentifier, ObjectIdentifier, ObjectIdentifier)] = []
            for try await item in group {
                collected.append(item)
            }
            return collected
        }

        let first = try XCTUnwrap(results.first)
        for item in results {
            XCTAssertEqual(item.0, first.0)
            XCTAssertEqual(item.1, first.1)
            XCTAssertEqual(item.2, first.2)
        }
    }

    @MainActor
    func testViewsShareMetalResourcesAndAllowDrawableTimeout() throws {
        try XCTSkipIf(MTLCreateSystemDefaultDevice() == nil, "Metal device unavailable")

        let viewA = MulticolorGradientView()
        let viewB = MulticolorGradientView()

        let linkA = try XCTUnwrap(viewA.metalLink)
        let linkB = try XCTUnwrap(viewB.metalLink)
        XCTAssertTrue(linkA.commandQueue === linkB.commandQueue)
        XCTAssertTrue(linkA.metalLayer.allowsNextDrawableTimeout)
        XCTAssertTrue(linkB.metalLayer.allowsNextDrawableTimeout)

        let pipelineA = try XCTUnwrap(viewA.computePipelineState)
        let pipelineB = try XCTUnwrap(viewB.computePipelineState)
        XCTAssertTrue(pipelineA === pipelineB)
    }

    #if !canImport(UIKit) && canImport(AppKit)
        @MainActor
        func testAppKitAncestorVisibilityPausesAndResumesDisplayLink() throws {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                styleMask: [.titled],
                backing: .buffered,
                defer: false,
            )
            let contentView = try XCTUnwrap(window.contentView)
            let grandparent = NSView(frame: contentView.bounds)
            let parent = NSView(frame: contentView.bounds)
            let view = RecordingMetalView()
            let link = try XCTUnwrap(view.metalLink)

            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            view.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
            parent.addSubview(view)
            grandparent.addSubview(parent)
            contentView.addSubview(grandparent)

            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Hide immediate parent.
            parent.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Hide grandparent too; unhiding only grandparent must stay paused.
            grandparent.isHidden = true
            grandparent.isHidden = false
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            // Unhide parent; rendering and DisplayLink resume.
            parent.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 2)

            // Reparent parent out of a hidden grandparent directly into visible contentView.
            grandparent.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            contentView.addSubview(parent)
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 3)

            // Local size / alpha / hide transitions.
            view.setFrameSize(.zero)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            view.setFrameSize(NSSize(width: 50, height: 50))
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)

            view.alphaValue = 0
            XCTAssertTrue(link.displayLink.isPaused)
            view.alphaValue = 1
            XCTAssertFalse(link.displayLink.isPaused)

            view.removeFromSuperview()
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
        }

        @MainActor
        func testAppKitAnimatedViewSkipsInitialRenderWhileHiddenAndPreservesDirtyFlag() throws {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                styleMask: [.titled],
                backing: .buffered,
                defer: false,
            )
            let contentView = try XCTUnwrap(window.contentView)
            let parent = NSView(frame: contentView.bounds)
            parent.isHidden = true
            contentView.addSubview(parent)

            let view = AnimatedMulticolorGradientView()
            view.speed = 0
            view.frame = NSRect(x: 0, y: 0, width: 100, height: 100)
            parent.addSubview(view)

            XCTAssertEqual(view.lastRenderExecution, 0)
            XCTAssertTrue(view.renderInputWasModified)
            XCTAssertTrue(try XCTUnwrap(view.metalLink).displayLink.isPaused)

            parent.isHidden = false
            XCTAssertFalse(try XCTUnwrap(view.metalLink).displayLink.isPaused)
            XCTAssertTrue(view.shouldRenderNextFrameWithinSynchornization())
        }
    #endif

    #if canImport(UIKit)
        @MainActor
        func testUIKitAncestorVisibilitySkipsVsyncAndResumesOnUnhide() throws {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
            window.isHidden = false
            let grandparent = UIView(frame: window.bounds)
            let parent = UIView(frame: window.bounds)
            let view = RecordingMetalView()
            let link = try XCTUnwrap(view.metalLink)

            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)

            view.bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
            parent.addSubview(view)
            grandparent.addSubview(parent)
            window.addSubview(grandparent)

            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Hide parent: skips vsync immediately without stranding DisplayLink.
            parent.isHidden = true
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Hide grandparent too; unhiding only grandparent keeps vsync skipped.
            grandparent.isHidden = true
            grandparent.isHidden = false
            XCTAssertFalse(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 1)

            // Unhide parent: resumes immediately on the next tick.
            parent.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 2)

            // Zero-scale transform skips vsync without stranding DisplayLink.
            view.transform = CGAffineTransform(scaleX: 0, y: 0)
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertFalse(link.displayLink.isPaused)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 2)

            view.transform = .identity
            XCTAssertTrue(view.qualifiedForUpdate)
            view.simulateVsync()
            XCTAssertEqual(view.vsyncCount, 3)

            // Local hide / alpha / window removal pause and resume DisplayLink.
            view.isHidden = true
            XCTAssertTrue(link.displayLink.isPaused)
            view.isHidden = false
            XCTAssertFalse(link.displayLink.isPaused)

            view.alpha = 0
            XCTAssertTrue(link.displayLink.isPaused)
            view.alpha = 1
            XCTAssertFalse(link.displayLink.isPaused)

            view.removeFromSuperview()
            XCTAssertFalse(view.qualifiedForUpdate)
            XCTAssertTrue(link.displayLink.isPaused)
        }

        @MainActor
        func testUIKitAnimatedViewSkipsInitialRenderWhileHiddenAndPreservesDirtyFlag() {
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
            window.isHidden = false
            let parent = UIView(frame: window.bounds)
            parent.isHidden = true
            window.addSubview(parent)

            let view = AnimatedMulticolorGradientView()
            view.speed = 0
            view.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
            parent.addSubview(view)

            RunLoop.main.run(until: Date().addingTimeInterval(0.05))

            XCTAssertEqual(view.lastRenderExecution, 0)
            XCTAssertTrue(view.renderInputWasModified)

            parent.isHidden = false
            XCTAssertTrue(view.qualifiedForUpdate)
            XCTAssertTrue(view.shouldRenderNextFrameWithinSynchornization())
        }
    #endif
}
