import SwiftUI
import UIKit

extension Color {
    /// Creates a color from a 3- or 6-digit hex string (with or without `#`).
    init(hex: String, fallback: String = "#64748B") {
        let parsed = Self.components(from: hex) ?? Self.components(from: fallback) ?? (0.39, 0.45, 0.55)
        self.init(.sRGB, red: parsed.0, green: parsed.1, blue: parsed.2, opacity: 1)
    }

    /// Converts the color to `#RRGGBB` for storage on the API.
    func hexString() -> String? {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        let color = UIColor(self)
        if color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            return String(
                format: "#%02X%02X%02X",
                Int(round(red * 255)),
                Int(round(green * 255)),
                Int(round(blue * 255))
            )
        }
        var white: CGFloat = 0
        if color.getWhite(&white, alpha: &alpha) {
            let value = Int(round(white * 255))
            return String(format: "#%02X%02X%02X", value, value, value)
        }
        return nil
    }

    private static func components(from value: String) -> (Double, Double, Double)? {
        var hex = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if hex.hasPrefix("#") {
            hex.removeFirst()
        }
        if hex.count == 3 {
            hex = hex.map { "\($0)\($0)" }.joined()
        }
        guard hex.count == 6, let number = Int(hex, radix: 16) else { return nil }
        return (
            Double((number >> 16) & 0xFF) / 255.0,
            Double((number >> 8) & 0xFF) / 255.0,
            Double(number & 0xFF) / 255.0
        )
    }
}
