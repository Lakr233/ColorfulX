import Foundation

public enum ColorConversion {
    public static func initialize() {}

    public static func convert(_ color: ColorVector, to: ColorVector.Space) -> ColorVector {
        switch (color.space, to) {
        case (.rgb, .rgb), (.xyz, .xyz), (.lab, .lab), (.lch, .lch): color
        case (.rgb, .xyz): rgbToXYZ(color)
        case (.xyz, .lab): xyzToLAB(color)
        case (.lab, .lch): labToLCH(color)
        case (.lch, .lab): lchToLAB(color)
        case (.lab, .xyz): labToXYZ(color)
        case (.xyz, .rgb): xyzToRGB(color)
        case (.rgb, .lab): xyzToLAB(rgbToXYZ(color))
        case (.rgb, .lch): labToLCH(xyzToLAB(rgbToXYZ(color)))
        case (.xyz, .lch): labToLCH(xyzToLAB(color))
        case (.lab, .rgb): xyzToRGB(labToXYZ(color))
        case (.lch, .xyz): labToXYZ(lchToLAB(color))
        case (.lch, .rgb): xyzToRGB(labToXYZ(lchToLAB(color)))
        }
    }
}

private extension ColorConversion {
    static func srgbToLinear(_ channel: Double) -> Double {
        let value = channel / 255
        return (value > 0.04045 ? pow((value + 0.055) / 1.055, 2.4) : value / 12.92) * 100
    }

    static func linearToSRGB(_ value: Double) -> Double {
        (value > 0.0031308 ? 1.055 * pow(value, 0.41666667) - 0.055 : 12.92 * value) * 255
    }

    static func xyzToLABChannel(_ value: Double) -> Double {
        value > 0.008856 ? pow(value, 0.333333333) : 7.787 * value + 0.137931034
    }

    static func labToXYZChannel(_ value: Double) -> Double {
        let cubed = pow(value, 3)
        return cubed > 0.008856 ? cubed : (value - 0.137931034) / 7.787
    }

    static func rgbToXYZ(_ vector: ColorVector) -> ColorVector {
        let r = srgbToLinear(vector.v.x)
        let g = srgbToLinear(vector.v.y)
        let b = srgbToLinear(vector.v.z)
        let x = r * 0.4124 + g * 0.3576 + b * 0.1805
        let y = r * 0.2126 + g * 0.7152 + b * 0.0722
        let z = r * 0.0193 + g * 0.1192 + b * 0.9505
        return .init(v: .init(x, y, z, vector.v.w), space: .xyz)
    }

    static func xyzToRGB(_ vector: ColorVector) -> ColorVector {
        let x = vector.v.x / 100
        let y = vector.v.y / 100
        let z = vector.v.z / 100
        let r = linearToSRGB(x * 3.2406 + y * -1.5372 + z * -0.4986)
        let g = linearToSRGB(x * -0.9689 + y * 1.8758 + z * 0.0415)
        let b = linearToSRGB(x * 0.0557 + y * -0.2040 + z * 1.0570)
        return .init(v: .init(r, g, b, vector.v.w), space: .rgb)
    }

    static func xyzToLAB(_ vector: ColorVector) -> ColorVector {
        let x = xyzToLABChannel(vector.v.x / 95.047)
        let y = xyzToLABChannel(vector.v.y / 100.000)
        let z = xyzToLABChannel(vector.v.z / 108.883)
        return .init(v: .init((116.0 * y) - 16.0, 500.0 * (x - y), 200.0 * (y - z), vector.v.w), space: .lab)
    }

    static func labToXYZ(_ vector: ColorVector) -> ColorVector {
        let y = (vector.v.x + 16) / 116
        let x = labToXYZChannel(vector.v.y / 500 + y)
        let z = labToXYZChannel(y - vector.v.z / 200)
        return .init(v: .init(95.047 * x, 100.000 * labToXYZChannel(y), 108.883 * z, vector.v.w), space: .xyz)
    }

    static func labToLCH(_ vector: ColorVector) -> ColorVector {
        let c = sqrt(pow(vector.v.y, 2) + pow(vector.v.z, 2))
        let angle = atan2(vector.v.z, vector.v.y)
        let h = angle > 0 ? (angle / .pi) * 180 : 360 - (abs(angle) / .pi) * 180
        return .init(v: .init(vector.v.x, c, h, vector.v.w), space: .lch)
    }

    static func lchToLAB(_ vector: ColorVector) -> ColorVector {
        let radians = vector.v.z * 0.01745329251
        return .init(
            v: .init(vector.v.x, cos(radians) * vector.v.y, sin(radians) * vector.v.y, vector.v.w), space: .lab)
    }
}
