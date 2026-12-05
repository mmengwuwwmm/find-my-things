import SwiftUI

enum Theme {
    public static let bgSerene = Color(hex: "#f8f9fa") // Alias for old code
    public static let surfaceSerene = Color(hex: "#ffffff") // Alias for old code
    public static let lightGrey = Color(hex: "#c1c6d7") // Alias for old code
    public static let warmGrey = Color(hex: "#414754") // Alias for old code
    public static let textMain = Color(hex: "#191c1d") // Alias for old code
    public static let textSoft = Color(hex: "#414754") // Alias for old code
    public static let mutedLavender = Color(hex: "#00666d") // Alias for old code
    public static let lavenderTint = Color(hex: "#f3f4f5") // Alias for old code
    
    static let primary = Color(hex: "#00666d")
    static let primaryContainer = Color(hex: "#008189")
    static let secondary = Color(hex: "#405e96")
    static let background = Color(hex: "#f8f9fa")
    static let surface = Color(hex: "#f8f9fa")
    static let surfaceBright = Color(hex: "#f8f9fa")
    static let surfaceContainerLow = Color(hex: "#f3f4f5")
    static let surfaceContainerLowest = Color(hex: "#ffffff")
    static let surfaceContainerHighest = Color(hex: "#e1e3e4")
    static let surfaceTint = Color(hex: "#006970")
    
    static let onSurface = Color(hex: "#191c1d")
    static let onSurfaceVariant = Color(hex: "#414754")
    static let outlineVariant = Color(hex: "#c1c6d7")
    
    static let signatureGradient = LinearGradient(
        colors: [primary, primaryContainer],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

struct CardShadowModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.shadow(color: Theme.onSurface.opacity(0.06), radius: 32, x: 0, y: 12)
    }
}

extension View {
    func cardShadow() -> some View {
        self.modifier(CardShadowModifier())
    }
}

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (1, 1, 1, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue:  Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
