import Foundation

#if os(macOS) && DEBUG
    import AppKit
    import QuartzCore
#endif

open class SpeckleAnimationRoundedRectangleDirector: SpeckleAnimationDirector {
    public enum Direction: Hashable, Sendable {
        case clockwise, counterClockwise
        var sign: Double { self == .clockwise ? 1 : -1 }
    }

    public var direction: Direction { didSet { if direction != oldValue { view?.renderInputWasModified = true } } }
    public var inset: Double {
        didSet {
            assert(inset <= 1, Self.insetRangeMessage)
            inset = min(inset, 1)
            guard inset != oldValue else { return }
            distributionIndices.removeAll()
            needsPositionRefresh = true
            view?.renderInputWasModified = true
        }
    }
    public var cornerRadius: Double {
        didSet {
            cornerRadius = min(max(cornerRadius, 0), 0.5)
            guard cornerRadius != oldValue else { return }
            needsPositionRefresh = true
            view?.renderInputWasModified = true
        }
    }
    public var movementRate: Double {
        didSet {
            movementRate = max(0, movementRate)
            if movementRate != oldValue { view?.renderInputWasModified = true }
        }
    }
    public var positionResponseRate: Double {
        didSet {
            positionResponseRate = max(0, positionResponseRate)
            if positionResponseRate != oldValue { view?.renderInputWasModified = true }
        }
    }

    private var progressState = Array(repeating: 0.0, count: Uniforms.COLOR_SLOT)
    private var needsPositionRefresh = true
    private var distributionIndices: [Int] = []
    private static let insetRangeMessage =
        "Inset must be less than or equal to 1; use negative values to extend outside the unit square."
    nonisolated static let numericEpsilon: Double = 1e-6

    public init(
        inset: Double = 0.1, cornerRadius: Double = 0.18, direction: Direction = .clockwise,
        movementRate: Double = 0.25, positionResponseRate: Double = 0.5
    ) {
        precondition(inset <= 1, Self.insetRangeMessage)
        self.direction = direction
        self.inset = inset
        self.cornerRadius = min(max(cornerRadius, 0), 0.5)
        self.movementRate = max(0, movementRate)
        self.positionResponseRate = max(0, positionResponseRate)
        super.init()
    }

    override open func attach(to view: AnimatedMulticolorGradientView) {
        super.attach(to: view)
        syncDebugOverlay()
    }

    override open func detach() {
        super.detach()
        syncDebugOverlay()
    }

    override open func initialize() {
        distributionIndices.removeAll()
        if let view { refreshDistribution(for: view) }
        super.initialize()
        needsPositionRefresh = false
    }

    override open func update(deltaTime: Double) {
        guard let view else { return }
        refreshDistribution(for: view)
        let delta = deltaTime * view.speed * movementRate * direction.sign
        if abs(delta) > Self.numericEpsilon {
            for index in distributionIndices { progressState[index] = wrap(progressState[index] + delta) }
        }
        super.update(deltaTime: deltaTime)
        needsPositionRefresh = false
        syncDebugOverlay()
    }

    override open func initializeSpeckle(_ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int) {
        guard index < progressState.count else { return }
        let pt = samplePoint(at: progressState[index])
        speckle.position.setCurrent(.init(x: pt.x, y: pt.y))
        speckle.position.setTarget(.init(x: pt.x, y: pt.y))
    }

    override open func updateSpeckle(
        _ speckle: inout AnimatedMulticolorGradientView.Speckle, index: Int, deltaTime: Double
    ) {
        guard let view, index < progressState.count else { return }
        let pt = samplePoint(at: progressState[index])
        if needsPositionRefresh {
            speckle.position.setCurrent(.init(x: pt.x, y: pt.y))
            speckle.position.setTarget(.init(x: pt.x, y: pt.y))
            view.renderInputWasModified = true
            return
        }
        let pos = speckle.position
        let targetChanged =
            max(abs(pos.x.context.targetPos - pt.x), abs(pos.y.context.targetPos - pt.y)) > Self.numericEpsilon
        if targetChanged { speckle.position.setTarget(.init(x: pt.x, y: pt.y)) }
        let moveDelta = deltaTime * view.speed * positionResponseRate
        if moveDelta > 0 { speckle.position.update(withDeltaTime: moveDelta) }
        if targetChanged || moveDelta > 0 { view.renderInputWasModified = true }
    }

    func samplePoint(at progress: Double) -> (x: Double, y: Double) {
        let half = 0.5 - inset
        let r = min(max(cornerRadius, 0), half)
        let straight = max(2 * (half - r), 0)
        let quad = straight + 0.5 * .pi * r
        guard half > Self.numericEpsilon, quad > Self.numericEpsilon else { return (0.5, 0.5) }
        let scaled = wrap(progress) * 4
        let q = Int(scaled) % 4
        let d = (scaled - Double(q)) * quad
        let theta = r > Self.numericEpsilon ? (d - straight) / r : 0
        let (rx, ry) =
            d <= straight || r <= Self.numericEpsilon
            ? (-(half - r) + min(d, straight), -half)
            : ((half - r) + sin(theta) * r, -(half - r) - cos(theta) * r)
        return switch q {
        case 0: (x: 0.5 + rx, y: 0.5 + ry)
        case 1: (x: 0.5 - ry, y: 0.5 + rx)
        case 2: (x: 0.5 - rx, y: 0.5 - ry)
        default: (x: 0.5 + ry, y: 0.5 - rx)
        }
    }

    private func refreshDistribution(for view: AnimatedMulticolorGradientView) {
        progressState.append(contentsOf: repeatElement(0, count: max(0, view.speckles.count - progressState.count)))
        let enabled = view.speckles.indices.filter { view.speckles[$0].enabled }
        let desired = enabled.isEmpty ? Array(view.speckles.indices) : enabled
        guard desired != distributionIndices else { return }
        distributionIndices = desired
        for (offset, index) in desired.enumerated() { progressState[index] = Double(offset) / Double(desired.count) }
        needsPositionRefresh = true
        view.renderInputWasModified = true
    }

    private func wrap(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        let rem = value.truncatingRemainder(dividingBy: 1)
        return rem < 0 ? (rem + 1 >= 1 ? 0 : rem + 1) : rem
    }

    #if os(macOS) && DEBUG
        private var debugOverlay: (path: CAShapeLayer, points: CAShapeLayer)?
        public var debugVisualizationEnabled: Bool = false { didSet { syncDebugOverlay() } }
        public var debugPointRadius: CGFloat = 8.0
        public var debugPointColor: CGColor = NSColor.systemRed.cgColor
        public var debugPathColor: CGColor = NSColor.systemBlue.withAlphaComponent(0.5).cgColor
        public var debugPathLineWidth: CGFloat = 2.0

        private func syncDebugOverlay() {
            guard debugVisualizationEnabled, let view else {
                debugOverlay?.path.removeFromSuperlayer()
                debugOverlay = nil
                return
            }
            if debugOverlay == nil, let hostLayer = view.layer {
                let pathLayer = CAShapeLayer()
                pathLayer.zPosition = 1000
                pathLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
                pathLayer.fillColor = nil
                pathLayer.lineDashPattern = [4, 4]
                let pointsLayer = CAShapeLayer()
                pointsLayer.strokeColor = NSColor.white.cgColor
                pointsLayer.lineWidth = 2.0
                pathLayer.addSublayer(pointsLayer)
                hostLayer.addSublayer(pathLayer)
                debugOverlay = (pathLayer, pointsLayer)
            }
            guard let overlay = debugOverlay else { return }
            withoutActions {
                let bounds = view.bounds
                func toScreen(_ pt: (x: Double, y: Double)) -> CGPoint {
                    CGPoint(x: pt.x * bounds.width, y: (1 - pt.y) * bounds.height)
                }
                overlay.path.frame = bounds
                overlay.path.strokeColor = debugPathColor
                overlay.path.lineWidth = debugPathLineWidth
                overlay.points.fillColor = debugPointColor
                let path = CGMutablePath()
                if 0.5 - inset > Self.numericEpsilon {
                    path.addLines(between: (0..<100).map { toScreen(samplePoint(at: Double($0) / 100)) })
                    path.closeSubpath()
                }
                overlay.path.path = path.isEmpty ? nil : path
                let dots = CGMutablePath()
                for speckle in view.speckles where speckle.enabled {
                    let pt = toScreen(
                        (x: speckle.position.x.context.currentPos, y: speckle.position.y.context.currentPos))
                    dots.addEllipse(
                        in: CGRect(origin: pt, size: .zero).insetBy(dx: -debugPointRadius, dy: -debugPointRadius))
                }
                overlay.points.path = dots
            }
        }
    #else
        private func syncDebugOverlay() {}
    #endif
}
