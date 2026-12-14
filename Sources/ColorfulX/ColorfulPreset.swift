import Foundation

public enum ColorfulPreset: String, CaseIterable, Sendable, ColorfulColors {
    case sunrise, sunset, love, ocean, barbie, starry, jelly, lavandula, watermelon
    case dandelion, lemon, spring, summer, autumn, winter, neon, aurora
    case appleIntelligence, colorful

    public var hint: String { self == .appleIntelligence ? "AI" : rawValue.capitalized }

    public var colors: [ColorElement] {
        if self == .colorful {
            return [
                ColorElement(red: 0.9586862922, green: 0.660125792, blue: 0.8447988033, alpha: 0.5),
                ColorElement(red: 0.8714533448, green: 0.723166883, blue: 0.9342088699, alpha: 0.5),
                ColorElement(red: 0.7458761334, green: 0.7851135731, blue: 0.9899476171, alpha: 0.5),
                ColorElement(red: 0.4398113191, green: 0.8953480721, blue: 0.9796616435, alpha: 0.5),
                ColorElement(red: 0.3484552801, green: 0.933657825, blue: 0.9058339596, alpha: 0.5),
                ColorElement(red: 0.5567936897, green: 0.9780793786, blue: 0.6893508434, alpha: 0.5),
            ]
        }

        let stops: [(Int, Int, Int)] =
            switch self {
            case .sunrise: [(186, 143, 181), (231, 157, 175), (248, 181, 169), (254, 227, 169)]
            case .sunset: [(233, 129, 28), (244, 172, 86), (169, 31, 43), (208, 63, 29)]
            case .love: [(254, 116, 97), (243, 8, 32), (250, 193, 208), (193, 123, 126)]
            case .ocean: [(224, 244, 233), (128, 193, 184), (14, 179, 171), (3, 144, 150)]
            case .barbie: [(254, 143, 229), (255, 126, 179), (254, 144, 195), (230, 96, 160)]
            case .starry: [(244, 245, 168), (108, 137, 198), (44, 59, 108), (22, 30, 45)]
            case .jelly: [(54, 151, 174), (19, 49, 75), (178, 133, 193), (237, 210, 233)]
            case .lavandula: [(164, 149, 211), (190, 138, 198), (67, 15, 129), (168, 144, 181)]
            case .watermelon: [(203, 18, 25), (255, 103, 112), (233, 167, 80), (162, 183, 4)]
            case .dandelion: [(227, 213, 186), (240, 242, 230), (181, 230, 220), (104, 154, 141)]
            case .lemon: [(233, 227, 140), (207, 217, 187), (212, 231, 238), (127, 186, 216)]
            case .spring: [(254, 109, 170), (254, 169, 199), (252, 250, 246), (99, 147, 164)]
            case .summer: [(65, 71, 42), (232, 222, 106), (105, 129, 70), (79, 100, 52)]
            case .autumn: [(251, 176, 57), (239, 122, 51), (231, 82, 44), (189, 60, 43)]
            case .winter: [(190, 212, 240), (129, 152, 205), (196, 181, 215), (243, 243, 243)]
            case .neon: [(22, 4, 74), (240, 54, 248), (79, 216, 248), (74, 0, 217)]
            case .aurora: [(0, 209, 172), (0, 150, 150), (4, 76, 112), (23, 38, 69)]
            case .appleIntelligence:
                [
                    (239, 176, 76), (233, 128, 86), (234, 75, 107), (230, 97, 165),
                    (223, 138, 233), (192, 160, 245), (100, 181, 245), (126, 201, 238),
                ]
            case .colorful: []
            }

        let elements = stops.map { make($0.0, $0.1, $0.2) }
        return self == .appleIntelligence ? elements.map { $0.withAlphaComponent(.random(in: 0.75...1.0)) } : elements
    }
}
