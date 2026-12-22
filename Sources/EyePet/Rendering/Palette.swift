import AppKit
import SwiftUI

enum Palette {
    static let body = Color(red: 0.85, green: 0.47, blue: 0.34)
    static let bodyDark = Color(red: 0.70, green: 0.36, blue: 0.25)
    static let cheek = Color(red: 1.0, green: 0.62, blue: 0.62)
    static let ink = Color(white: 0.15)
}

func parseHexRGB(_ hex: String) -> (r: Double, g: Double, b: Double) {
    let trimmed = hex.drop { $0 == "#" || $0.isWhitespace }
    let value = UInt32(trimmed, radix: 16) ?? 0
    return (
        Double((value >> 16) & 0xFF) / 255,
        Double((value >> 8) & 0xFF) / 255,
        Double(value & 0xFF) / 255
    )
}

extension CGColor {
    static func hex(_ hex: String, brightness: Double = 1) -> CGColor {
        let rgb = parseHexRGB(hex)
        return CGColor(srgbRed: rgb.r * brightness, green: rgb.g * brightness, blue: rgb.b * brightness, alpha: 1)
    }
}

extension Color {
    /// "#RRGGBB". brightness를 1보다 작게 주면 그만큼 어둡게.
    init(hex: String, brightness: Double = 1) {
        let rgb = parseHexRGB(hex)
        self.init(red: rgb.r * brightness, green: rgb.g * brightness, blue: rgb.b * brightness)
    }

    var hex: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }
}
