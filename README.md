# ColorfulX

ColorfulX is a Metal-backed gradient renderer for Apple platforms. It combines LAB color interpolation, spring-based animation, and a configurable compute pipeline to produce vivid multicolor backgrounds from SwiftUI, UIKit, and AppKit.

![Screenshot](./Example/Screenshot.png)

## Highlights

- Metal compute shaders render up to eight color stops with LAB interpolation for smooth transitions.
- `AnimatedMulticolorGradientView` drives time-based updates with frame limiting, noise, bias, and transition controls.
- `ColorfulView` exposes the renderer to SwiftUI using familiar bindings, while `MulticolorGradient` covers static gradients.
- Built-in presets (`ColorfulPreset`) and the `ColorfulColors` protocol make it easy to capture repeatable palettes.
- Example apps (`Example/ColorfulApp` and `Example/AuroraGlow`) showcase live controls for presets, animation speed, bias, noise, transition speed, frame limiting, and render scaling.

## Requirements

- Swift 6.2 or later (`// swift-tools-version: 6.2` in `Package.swift`).
- iOS 15+, macOS 12+, macCatalyst 15+, tvOS 15+, visionOS 1+ (see `Package.swift`).
- A device or simulator with Metal support.
- Xcode's Metal Toolchain, which compiles the shader at build time. If the build reports it missing, run `xcodebuild -downloadComponent MetalToolchain`.

## Installation (Swift Package Manager)

Add ColorfulX to your package dependencies:

```swift
.package(url: "https://github.com/Lakr233/ColorfulX.git", from: "7.1.0")
```

Add `ColorfulX` to any target that needs the library:

```swift
.target(
    name: "MyApp",
    dependencies: ["ColorfulX"]
)
```

Xcode users can also add the package through **File → Add Packages…** and paste the repository URL.

## Example App

- Open `Example/ColorfulApp.xcodeproj` or the workspace `Example/Workspace.xcworkspace`.
- Run the **ColorfulApp** scheme on your preferred device or simulator.
- Use the control panel to tweak preset selection, speed, bias, noise, transition speed, frame limit, and render scale. The chessboard overlay (`ChessboardView`) helps visualise transparency on visionOS/macOS.

## SwiftUI Usage

### Just One Line

You do `import ColorfulX` and then `ColorfulView(color: .aurora)`. Done.

### Animated Gradient

```swift
import ColorfulX
import SwiftUI

struct AnimatedGradientDemo: View {
    @State private var preset: ColorfulPreset = .aurora
    @State private var speed: Double = 1.0
    @State private var bias: Double = 0.01
    @State private var noise: Double = 8.0
    @State private var transition: Double = 3.5
    @State private var frameLimit: Int = 60
    @State private var renderScale: Double = 1.0

    var body: some View {
        ColorfulView(
            color: $preset,
            speed: $speed,
            bias: $bias,
            noise: $noise,
            transitionSpeed: $transition,
            frameLimit: $frameLimit,
            renderScale: $renderScale
        )
        .ignoresSafeArea()
    }
}
```

`ColorfulView` accepts bindings or constant values for `[Color]` and `ColorfulPreset`, as well as any custom type conforming to `ColorfulColors`. The `animationDirector` parameter allows customizing animation behavior (e.g., using `SpeckleAnimationRoundedRectangleDirector` for path-based movement). Internally the view converts data to `ColorVector` instances and feeds `AnimatedMulticolorGradientViewRepresentable`.

### Static Gradient

_Generally, we recommend using `ColorfulView` with `speed` set to `0` for that._

For non-animated backgrounds use `MulticolorGradient` (SwiftUI wrapper for `MulticolorGradientView`):

```swift
import ColorfulX
import SwiftUI

struct StaticGradientDemo: View {
    private let parameters = MulticolorGradientView.Parameters(
        points: [
            .init(
                color: ColorVector(ColorElement.systemPink, usingSpace: .lab),
                position: .init(x: 0.0, y: 0.0)
            ),
            .init(
                color: ColorVector(ColorElement.systemBlue, usingSpace: .lab),
                position: .init(x: 1.0, y: 1.0)
            )
        ],
        bias: 0.01,
        power: 4,
        noise: 0
    )

    var body: some View {
        MulticolorGradient(parameters: parameters)
            .ignoresSafeArea()
    }
}
```

The underlying shader supports up to eight color stops (`Uniforms.COLOR_SLOT`, `8`). For static gradients (`MulticolorGradient` / `MulticolorGradientView`), any additional color stops are truncated at eight without repeating stops; repeating fewer colors to fill all eight slots (`repeats`) applies to animated views (`AnimatedMulticolorGradientView` / `ColorfulView`).

## UIKit & AppKit Usage

### Animated Gradients

```swift
import ColorfulX

let animatedView = AnimatedMulticolorGradientView()
animatedView.setColors(ColorfulPreset.aurora)
animatedView.speed = 1.2
animatedView.bias = 0.01
animatedView.noise = 12
animatedView.transitionSpeed = 4.0
animatedView.frameLimit = 60
animatedView.renderScale = 1.0
```

`setColors` accepts `ColorfulPreset`, any `ColorfulColors` value, `[ColorVector]`, or `[ColorElement]` (`UIColor` / `NSColor`). Pass `animated: false` to swap palettes instantly or `repeats: false` to avoid repeating colors when providing fewer than eight stops.

### Static Gradients

```swift
import ColorfulX

let staticView = MulticolorGradientView()
staticView.parameters = .init(
    points: [
        .init(color: ColorVector(ColorElement.systemOrange, usingSpace: .lab), position: .init(x: 0.0, y: 0.0)),
        .init(color: ColorVector(ColorElement.systemTeal, usingSpace: .lab), position: .init(x: 1.0, y: 0.5)),
        .init(color: ColorVector(ColorElement.systemPurple, usingSpace: .lab), position: .init(x: 0.2, y: 1.0))
    ],
    bias: 0.015,
    power: 4,
    noise: 0
)
```

`MulticolorGradientView` schedules rendering on the next display refresh when `parameters` change and respects `renderScale` for performance tuning.

## Prewarming

The first gradient view in a process builds a Metal compute pipeline on the main thread. To have it ready before a view appears, prewarm it at launch:

```swift
Task { await MulticolorGradientView.prewarm() }
```

All gradient views share the result, including `ColorfulView`. A view created before prewarming finishes waits only for the remaining work.

## Presets and Custom Palettes

- Built-in palettes live in `Sources/ColorfulX/ColorfulPreset.swift`. `ColorfulPreset` conforms to `ColorfulColors`, exposes a human-readable `hint`, and provides up to eight `ColorElement` stops that are interpolated in LAB color space.
- Create custom palettes by conforming to `ColorfulColors`:

```swift
enum MarketingTheme: ColorfulColors {
    case hero

    var colors: [ColorElement] {
        [
            make(227, 108, 155),
            make(134, 90, 214),
            make(73, 204, 236),
            make(35, 219, 167)
        ]
    }
}
```

- Use the same enum with SwiftUI (`ColorfulView(color: MarketingTheme.hero)`) or UIKit/AppKit (`animatedView.setColors(MarketingTheme.hero)`).

## Parameter Reference & Performance Notes

| Parameter         | Applies To                                   | Description                                                                                                                 |
| ----------------- | -------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------- |
| `speed`           | Animated views                               | Scales how quickly speckles traverse the canvas (driven by `AnimatedMulticolorGradientView` via its `animationDirector`).   |
| `bias`            | Animated & static                            | Controls gradient spread (passed to shader bias). Lower values harden the gradient shape; typical range `0.00001 ... 0.01`. |
| `power`           | Static (`MulticolorGradientView.Parameters`) | Shapes falloff curve; default is `4`.                                                                                       |
| `noise`           | Animated & static                            | Adds procedural noise in the shader to reduce banding (computed per pixel regardless of magnitude).                         |
| `transitionSpeed` | Animated views                               | Determines how fast colors interpolate when palettes change.                                                                |
| `frameLimit`      | Animated views                               | Caps rendering frequency without altering vsync scheduling. Use 0 for unlimited.                                            |
| `renderScale`     | Animated & static                            | Adjusts Metal drawable scale; lowering improves performance at the cost of resolution.                                      |
| `repeats`         | Animated views (init / `setColors`)          | Fills unused color slots by repeating colors; disable when the number of stops is stable.                                   |

Tips:

- Use lower `frameLimit` or `renderScale` on battery-constrained devices.
- Keep the number of colors ≤ 8 to avoid truncation.
- Set `speed` to `0` for a frozen animated view, or rely on `MulticolorGradient` for static scenes.

## Troubleshooting

- **No animation appearance** – verify `speed > 0` and that the view is visible in a window with non-zero bounds and alpha; `MetalView` pauses updates while detached, hidden, or zero-sized.
- **Palette updates snap instantly** – pass `animated: true` (default) when calling `setColors`; in SwiftUI, `ColorfulView` disables transition animation when `transitionSpeed <= 0`.
- **Visible aliasing** – increase `renderScale` toward `1.0` or higher when using heavy noise.
- **Fewer than expected colors** – ensure `repeats` is `true` or provide at least as many colors as needed (max eight).

## Contributing

Bug reports and pull requests are welcome on GitHub issues. When contributing:

1. Fork the repository and create a feature branch.
2. Update or add tests and SwiftUI/Example demos if behaviour changes.
3. Run `./Scripts/lint.sh`, `swift test`, and `./Scripts/test.build.sh` to verify formatting, lint rules, unit tests, and multi-platform builds.
4. Run the Example app to verify visual regressions.
5. Submit a pull request with a clear summary of the change.

## License

ColorfulX is released under the MIT License. See [LICENSE](LICENSE).

## Sponsor

[LookInside](https://lookinside-app.com/) helps you inspect a running iOS or macOS app UI from your Mac.
