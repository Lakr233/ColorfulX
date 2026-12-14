import SpringInterpolation

public extension AnimatedMulticolorGradientView {
    struct Speckle {
        public var enabled: Bool
        public var targetColor: ColorVector { didSet { assert(targetColor.space == .lab) } }
        public var previousColor: ColorVector { didSet { assert(previousColor.space == .lab) } }
        public var transitionProgress: SpringInterpolation
        public var position: SpringInterpolation2D
        public var isTransitionCompleted: Bool { transitionProgress.context.currentPos >= 1 }
        public var color: ColorVector {
            previousColor.lerp(to: targetColor, percent: transitionProgress.context.currentPos)
        }

        public init(
            enabled: Bool = false,
            targetColor: ColorVector = .init(space: .lab), previousColor: ColorVector = .init(space: .lab),
            transitionProgress: Double = 1, position: SpringInterpolation2D = .init()
        ) {
            assert(targetColor.space == .lab && previousColor.space == .lab)
            self.enabled = enabled
            self.targetColor = targetColor
            self.previousColor = previousColor
            self.transitionProgress = .init(
                config: .init(angularFrequency: 0.5, dampingRatio: 1.0),
                context: .init(currentPos: transitionProgress, currentVel: 0, targetPos: transitionProgress)
            )
            self.position = position
        }
    }

    func setColors(_ colors: [ColorVector], animated: Bool = true, repeats: Bool = true) {
        let palette = (colors.isEmpty ? [ColorVector(v: .zero, space: .lab)] : colors).map { $0.color(in: .lab) }
        let endingIndex = repeats ? Uniforms.COLOR_SLOT : min(palette.count, Uniforms.COLOR_SLOT)

        alteringSpeckleByIteratingValues { speckle, idx in
            guard idx < endingIndex else {
                speckle.enabled = false
                return
            }
            speckle.enabled = true
            let newColor = palette[idx % palette.count]
            guard speckle.targetColor != newColor else { return }
            speckle.previousColor = animated ? speckle.color : newColor
            speckle.targetColor = newColor
            speckle.transitionProgress.setCurrent(animated ? 0 : 1)
        }
    }

    func setColors(_ preset: ColorfulPreset, animated: Bool = true, repeats: Bool = true) {
        setColors(preset.colors, animated: animated, repeats: repeats)
    }

    func setColors(_ preset: ColorfulColors, animated: Bool = true, repeats: Bool = true) {
        setColors(preset.colors, animated: animated, repeats: repeats)
    }

    func setColors(_ colors: [ColorElement], animated: Bool = true, repeats: Bool = true) {
        setColors(colors.map { ColorVector($0) }, animated: animated, repeats: repeats)
    }
}
