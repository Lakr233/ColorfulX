import Foundation

#if canImport(UIKit)
    import UIKit
    public typealias ColorElement = UIColor
#elseif canImport(AppKit)
    import AppKit
    #if canImport(CoreImage)
        import CoreImage
    #endif
    public typealias ColorElement = NSColor
#endif

public typealias ColorSpace = ColorVector.Space

public extension ColorVector {
    init(_ color: ColorElement, usingSpace space: Space = .rgb) {
        guard let rgba = extractRGBA(from: color) else {
            assertionFailure("Failed to normalize color components: \(color)")
            self.init(space: space)
            return
        }
        let rgb = ColorVector(
            v: rgba.clamped(lowerBound: .zero, upperBound: .one) * SIMD4<Double>(255, 255, 255, 1),
            space: .rgb
        )
        self = space == .rgb ? rgb : rgb.color(in: space)
    }
}

private func extractRGBA(from color: ColorElement) -> SIMD4<Double>? {
    #if canImport(UIKit)
        return extractRGBA(from: color.cgColor)
    #else
        if let rgba = extractRGBA(from: color.cgColor) { return rgba }
        for space in [NSColorSpace.extendedSRGB, .sRGB, .deviceRGB, .genericRGB] {
            if let rgba = color.usingColorSpace(space).flatMap({ extractRGBA(from: $0.cgColor) }) { return rgba }
        }
        #if canImport(CoreImage)
            return CIColor(color: color).map {
                SIMD4(Double($0.red), Double($0.green), Double($0.blue), Double($0.alpha))
            }
        #else
            return nil
        #endif
    #endif
}

private func extractRGBA(from cgColor: CGColor) -> SIMD4<Double>? {
    guard let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    let normalized = cgColor.converted(to: srgbSpace, intent: .defaultIntent, options: nil) ?? cgColor
    guard let c = normalized.components else { return nil }
    switch c.count {
    case 4...: return SIMD4(Double(c[0]), Double(c[1]), Double(c[2]), Double(c[3]))
    case 3: return SIMD4(Double(c[0]), Double(c[1]), Double(c[2]), Double(normalized.alpha))
    case 2: return SIMD4(Double(c[0]), Double(c[0]), Double(c[0]), Double(c[1]))
    case 1: return SIMD4(Double(c[0]), Double(c[0]), Double(c[0]), Double(normalized.alpha))
    default: return nil
    }
}
