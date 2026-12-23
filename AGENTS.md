# ColorfulX

## Domain Invariants
- Metal shader `Uniforms` in `Sources/ColorfulX/MetalProgram.metal` (`int32_t point_count`, `float bias/power/noise`, `float2 points[8]`, `float4 colors[8]`) and Swift `Uniforms` in `Sources/ColorfulX/MulticolorGradientView.swift` share a fixed 208-byte ABI; keep field order, alignment, and `COLOR_SLOT == 8` matched.
- `MetalProgram.metal` ships precompiled; `MetalResourceCache` compiles the source at runtime only when the build system copied it instead. Never hold the cache-wide lock while building a Metal resource.
- All speckle colors are stored and interpolated in `.lab` space via `ColorVector`; guard debug invariants with `assert()` and fatal constructor invariants with `precondition()`.
- UIKit lacks ancestor hide/unhide callbacks, so `UIMetalView` keeps `DisplayLink` subscribed on ancestor hides and skips ticks via `qualifiedForUpdate`; AppKit pauses `DisplayLink` directly.
- Animation directors are `@MainActor open class` subclasses of `SpeckleAnimationDirector` and must mark `view.renderInputWasModified = true` when visual state changes.

## Verification
- `./Scripts/lint.sh`
- `swift test` (set `COLORFULX_VISUAL_DUMP_DIR=<dir>` to dump Metal PNG frames)
- `./Scripts/test.build.sh`
