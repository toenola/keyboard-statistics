import SwiftUI

enum Palette: Int, CaseIterable {
    case berry = 355, indigo = 262, teal = 172

    var name: String {
        switch self {
        case .berry: "莓红"
        case .indigo: "靛蓝"
        case .teal: "青绿"
        }
    }

    // OKLCH → OKLab → linear sRGB. SwiftUI applies the transfer function.
    func color(_ lightness: Double, _ chroma: Double) -> Color {
        let angle = Double(rawValue) * .pi / 180
        let a = chroma * cos(angle), b = chroma * sin(angle)
        let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
        return Color(.sRGBLinear,
                     red:   4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                     green: -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                     blue: -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
    }
}

struct Theme {
    let dark: Bool
    let palette: Palette
    var window: Color { dark ? Color(hex: 0x1b1c1e) : .white }
    var ink: Color { Color(hex: dark ? 0xeeeff0 : 0x1b1c1e) }
    var secondary: Color { Color(hex: dark ? 0xa0a3a8 : 0x63666b) }
    var line: Color { Color(hex: dark ? 0x2e3033 : 0xe8e9eb) }
    var control: Color { Color(hex: dark ? 0x2a2c2f : 0xf0f1f2) }
    var selected: Color { dark ? Color(hex: 0x46494d) : .white }
    var mark: Color { dark ? palette.color(0.70, 0.15) : palette.color(0.56, 0.17) }
    var soft: Color { dark ? palette.color(0.38, 0.06) : palette.color(0.88, 0.055) }

    func heat(_ t: Double) -> (fill: Color, text: Color) {
        if dark {
            let l = 0.285 + t * 0.505
            return (palette.color(l, 0.012 + t * 0.135), l > 0.60 ? Color(hex: 0x111214) : ink)
        }
        let l = 0.962 - t * 0.482
        return (palette.color(l, 0.006 + pow(t, 0.8) * 0.175), l > 0.66 ? ink : .white)
    }
}

extension Color {
    init(hex: Int) {
        self.init(.sRGB, red: Double(hex >> 16) / 255,
                  green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}
