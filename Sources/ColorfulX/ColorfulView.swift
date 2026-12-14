import SwiftUI

/// A SwiftUI wrapper around ``AnimatedMulticolorGradientView``.
public struct ColorfulView: View {
    @Binding var color: [Color]
    @Binding var speed: Double
    @Binding var bias: Double
    @Binding var noise: Double
    @Binding var transitionSpeed: Double
    @Binding var frameLimit: Int
    @Binding var renderScale: Double

    let animationDirector: SpeckleAnimationDirector
    let repeats: Bool

    /// Initializes the animated gradient view with SwiftUI color bindings and animation controls.
    public init(
        color: Binding<[Color]>,
        speed: Binding<Double> = .constant(1.0), bias: Binding<Double> = .constant(0.01),
        noise: Binding<Double> = .constant(0), transitionSpeed: Binding<Double> = .constant(5),
        frameLimit: Binding<Int> = .constant(0), renderScale: Binding<Double> = .constant(1.0),
        animationDirector: SpeckleAnimationDirector = SpeckleAnimationRandomDirector(), repeats: Bool = true
    ) {
        _color = color
        _speed = speed
        _bias = bias
        _noise = noise
        _transitionSpeed = transitionSpeed
        _frameLimit = frameLimit
        _renderScale = renderScale
        self.animationDirector = animationDirector
        self.repeats = repeats
    }

    public var body: some View {
        AnimatedMulticolorGradientViewRepresentable(
            color: .init(get: { color.map { ColorVector(ColorElement($0)) } }, set: { _ in }),
            speed: $speed, bias: $bias, noise: $noise, transitionSpeed: $transitionSpeed,
            frameLimit: $frameLimit, renderScale: $renderScale,
            animationDirector: animationDirector, repeats: repeats
        )
        .contentShape(Rectangle())
    }

    private static func readOnlyBinding(_ getter: @escaping @MainActor () -> [Color]) -> Binding<[Color]> {
        Binding(get: { getter() }, set: { _ in assertionFailure() })
    }
}

public extension ColorfulView {
    init(
        color: [Color],
        speed: Binding<Double> = .constant(1.0), bias: Binding<Double> = .constant(0.01),
        noise: Binding<Double> = .constant(0), transitionSpeed: Binding<Double> = .constant(5),
        frameLimit: Binding<Int> = .constant(0), renderScale: Binding<Double> = .constant(1.0),
        animationDirector: SpeckleAnimationDirector = SpeckleAnimationRandomDirector(), repeats: Bool = true
    ) {
        self.init(
            color: Self.readOnlyBinding { color },
            speed: speed, bias: bias, noise: noise, transitionSpeed: transitionSpeed,
            frameLimit: frameLimit, renderScale: renderScale,
            animationDirector: animationDirector, repeats: repeats
        )
    }

    init(
        color: Binding<ColorfulPreset>,
        speed: Binding<Double> = .constant(1.0), bias: Binding<Double> = .constant(0.01),
        noise: Binding<Double> = .constant(0), transitionSpeed: Binding<Double> = .constant(5),
        frameLimit: Binding<Int> = .constant(0), renderScale: Binding<Double> = .constant(1.0),
        animationDirector: SpeckleAnimationDirector = SpeckleAnimationRandomDirector(), repeats: Bool = true
    ) {
        self.init(
            color: Self.readOnlyBinding { color.wrappedValue.colors.map { Color($0) } },
            speed: speed, bias: bias, noise: noise, transitionSpeed: transitionSpeed,
            frameLimit: frameLimit, renderScale: renderScale,
            animationDirector: animationDirector, repeats: repeats
        )
    }

    init(
        color: ColorfulPreset,
        speed: Binding<Double> = .constant(1.0), bias: Binding<Double> = .constant(0.01),
        noise: Binding<Double> = .constant(0), transitionSpeed: Binding<Double> = .constant(5),
        frameLimit: Binding<Int> = .constant(0), renderScale: Binding<Double> = .constant(1.0),
        animationDirector: SpeckleAnimationDirector = SpeckleAnimationRandomDirector(), repeats: Bool = true
    ) {
        self.init(
            color: .constant(color),
            speed: speed, bias: bias, noise: noise, transitionSpeed: transitionSpeed,
            frameLimit: frameLimit, renderScale: renderScale,
            animationDirector: animationDirector, repeats: repeats
        )
    }

    init(
        color: ColorfulColors,
        speed: Binding<Double> = .constant(1.0), bias: Binding<Double> = .constant(0.01),
        noise: Binding<Double> = .constant(0), transitionSpeed: Binding<Double> = .constant(5),
        frameLimit: Binding<Int> = .constant(0), renderScale: Binding<Double> = .constant(1.0),
        animationDirector: SpeckleAnimationDirector = SpeckleAnimationRandomDirector(), repeats: Bool = true
    ) {
        self.init(
            color: Self.readOnlyBinding { color.colors.map { Color($0) } },
            speed: speed, bias: bias, noise: noise, transitionSpeed: transitionSpeed,
            frameLimit: frameLimit, renderScale: renderScale,
            animationDirector: animationDirector, repeats: repeats
        )
    }
}
