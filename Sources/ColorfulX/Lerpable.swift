protocol Lerpable {
    func lerp(to newValue: Self, percent delta: Double) -> Self
}

extension Lerpable where Self: BinaryFloatingPoint {
    func lerp(to newValue: Self, percent delta: Double) -> Self { self + (newValue - self) * Self(delta) }
}
extension Float: Lerpable {}
extension Double: Lerpable {}

extension ColorVector: Lerpable {
    func lerp(to: ColorVector, percent delta: Double) -> ColorVector {
        assert(space == to.space)
        if delta <= 0 { return self }
        if delta >= 1 { return to }
        return ColorVector(v: v + (to.v - v) * delta, space: space)
    }
}

extension MulticolorGradientView.Parameters.ColorStop.CoordinateVec2D: Lerpable {
    public func lerp(to newValue: Self, percent delta: Double) -> Self {
        .init(x: x.lerp(to: newValue.x, percent: delta), y: y.lerp(to: newValue.y, percent: delta))
    }
}
