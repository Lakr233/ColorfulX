import MetalKit
import SpringInterpolation

private let defaultSpring = SpringInterpolation2D(
    SpringInterpolation.Configuration(
        angularFrequency: 1.5, dampingRatio: 0.2, threshold: 0.0001, stopWhenHitTarget: true)
)

open class AnimatedMulticolorGradientView: MulticolorGradientView {
    public private(set) var lastRenderParametersUpdate: Double = 0
    public private(set) var lastRenderExecution: Double = 0
    public var renderInputWasModified: Bool = false { didSet { lastRenderParametersUpdate = obtainCurrentTimestamp() } }
    public private(set) var speckles: [Speckle] { didSet { renderInputWasModified = true } }
    public let animationDirector: SpeckleAnimationDirector
    public var speed: Double = 1.0 { didSet { renderInputWasModified = true } }
    public var bias: Double = 0.01 { didSet { renderInputWasModified = true } }
    public var noise: Double = 0 { didSet { renderInputWasModified = true } }
    public var transitionSpeed: Double = 1 { didSet { renderInputWasModified = true } }
    public var frameLimit: Int = 0 { didSet { renderInputWasModified = true } }

    public init(animationDirector: SpeckleAnimationDirector = SpeckleAnimationRandomDirector()) {
        self.animationDirector = animationDirector
        speckles = .init(repeating: .init(position: defaultSpring), count: Uniforms.COLOR_SLOT)
        super.init()
        self.animationDirector.attach(to: self)
        initializeRenderParameters()
    }

    override public convenience init() { self.init(animationDirector: SpeckleAnimationRandomDirector()) }
    deinit { MainActor.assumeIsolated { animationDirector.detach() } }

    @inline(__always) func obtainCurrentTimestamp() -> Double { CACurrentMediaTime() }
    @inline(__always) func isColorTransitionCompleted() -> Bool {
        speckles.filter(\.enabled).allSatisfy(\.isTransitionCompleted)
    }
    @inline(__always) func frameLimiterShouldScheduleNextFrame() -> Bool {
        frameLimit <= 0 || obtainCurrentTimestamp() - lastRenderExecution >= 0.5 / Double(frameLimit)
    }
    @inline(__always) private func deltaTimeForRenderParametersUpdate() -> Double {
        min(obtainCurrentTimestamp() - lastRenderParametersUpdate, 1.0 / Double(frameLimit < 1 ? 60 : frameLimit))
    }
    @inline(__always) public func shouldRenderNextFrameWithinSynchornization() -> Bool {
        frameLimiterShouldScheduleNextFrame() && (!isColorTransitionCompleted() || speed > 0 || renderInputWasModified)
    }

    #if canImport(UIKit)
        override open func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self] in
                guard let self else { return }
                layoutIfNeeded()
                guard qualifiedForUpdate else { return }
                updateRenderParameters(deltaTime: 0)
                renderIfNeeded()
            }
            CATransaction.commit()
        }
    #elseif canImport(AppKit)
        override open func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            layoutSubtreeIfNeeded()
            guard qualifiedForUpdate else { return }
            updateRenderParameters(deltaTime: deltaTimeForRenderParametersUpdate())
            renderIfNeeded()
        }
    #endif

    override func render() {
        super.render()
        lastRenderExecution = obtainCurrentTimestamp()
    }

    override func vsync() {
        guard shouldRenderNextFrameWithinSynchornization() else { return }
        updateRenderParameters(deltaTime: deltaTimeForRenderParametersUpdate())
        super.vsync()
    }

    func initializeRenderParameters() { animationDirector.initialize() }

    func updateRenderParameters(deltaTime: Double) {
        defer { renderInputWasModified = false }
        animationDirector.update(deltaTime: deltaTime)
    }

    func alteringSpeckles(_ callback: (inout [Speckle]) -> Void) { callback(&speckles) }

    func alteringSpeckleByIteratingValues(_ callback: (inout Speckle) -> Void) {
        alteringSpeckleByIteratingValues { speckle, _ in callback(&speckle) }
    }

    func alteringSpeckleByIteratingValues(_ callback: (inout Speckle, _ idx: Int) -> Void) {
        var updated = speckles
        for idx in updated.indices { callback(&updated[idx], idx) }
        speckles = updated
    }
}
