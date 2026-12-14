public struct ColorVector: Codable, Equatable, Hashable, Sendable {
    public var v: SIMD4<Double>
    public var space: Space

    public var opacity: Double { v.w }

    public enum Space: String, Codable, Equatable, Hashable, CaseIterable, Sendable {
        case rgb
        case lch
        case lab
        case xyz
    }

    public init(v: SIMD4<Double> = .init(0, 0, 0, 0), space: Space = .rgb) {
        self.v = v
        self.space = space
    }

    public func color(in space: Space) -> Self {
        ColorConversion.convert(self, to: space)
    }
}

public extension ColorVector {
    var rgbo: (r: Double, g: Double, b: Double, o: Double) { components(in: .rgb) }
    var rgba: (r: Double, g: Double, b: Double, a: Double) { components(in: .rgb) }
    var rgb: (r: Double, g: Double, b: Double) { channels(in: .rgb) }

    var labo: (l: Double, a: Double, b: Double, o: Double) { components(in: .lab) }
    var lab: (l: Double, a: Double, b: Double) { channels(in: .lab) }

    var lcho: (l: Double, c: Double, h: Double, o: Double) { components(in: .lch) }
    var lcha: (l: Double, c: Double, h: Double, a: Double) { components(in: .lch) }
    var lch: (l: Double, c: Double, h: Double) { channels(in: .lch) }

    var xyzo: (x: Double, y: Double, z: Double, o: Double) { components(in: .xyz) }
    var xyza: (x: Double, y: Double, z: Double, a: Double) { components(in: .xyz) }
    var xyz: (x: Double, y: Double, z: Double) { channels(in: .xyz) }

    private func components(in space: Space) -> (Double, Double, Double, Double) {
        let vector = color(in: space).v
        return (vector.x, vector.y, vector.z, vector.w)
    }

    private func channels(in space: Space) -> (Double, Double, Double) {
        let vector = color(in: space).v
        return (vector.x, vector.y, vector.z)
    }
}
