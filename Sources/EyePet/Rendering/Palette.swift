import SwiftUI

enum Palette {
    static let body = Color(red: 0.85, green: 0.47, blue: 0.34)
    static let bodyDark = Color(red: 0.70, green: 0.36, blue: 0.25)
    static let cheek = Color(red: 1.0, green: 0.62, blue: 0.62)
    static let ink = Color(white: 0.15)
}

extension Color {
    /// "#RRGGBB". brightness를 1보다 작게 주면 그만큼 어둡게.
    init(hex: String, brightness: Double = 1) {
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(red: Double((value >> 16) & 0xFF) / 255 * brightness,
                  green: Double((value >> 8) & 0xFF) / 255 * brightness,
                  blue: Double(value & 0xFF) / 255 * brightness)
    }

    /// "#RRGGBB" (sRGB)
    var hex: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X", Int((c.redComponent * 255).rounded()),
                      Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }
}
