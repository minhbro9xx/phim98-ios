import SwiftUI

/// Mau sac va phong chu giong ban web (style.css).
enum C {
    static let bg = Color(hex: 0x0B0B10)
    static let surface = Color(hex: 0x15151D)
    static let surface2 = Color(hex: 0x1E1E29)
    static let line = Color(hex: 0x2A2A38)
    static let text = Color(hex: 0xF3F2F7)
    static let muted = Color(hex: 0x9B99AB)
    static let accent = Color(hex: 0xFF4D6D)
    static let accent2 = Color(hex: 0xFF8A3D)
    static let gold = Color(hex: 0xF5C451)
    static let ok = Color(hex: 0x37D39A)
    static let grad = LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let gradH = LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing)
    static let goldGrad = LinearGradient(colors: [Color(hex: 0xFFE29A), gold, Color(hex: 0xE0A526)], startPoint: .topLeading, endPoint: .bottomTrailing)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

extension Font {
    /// Be Vietnam Pro (dong goi trong app).
    static func bv(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .medium: name = "BeVietnamPro-Medium"
        case .semibold: name = "BeVietnamPro-SemiBold"
        case .bold: name = "BeVietnamPro-Bold"
        case .heavy, .black: name = "BeVietnamPro-ExtraBold"
        default: name = "BeVietnamPro-Regular"
        }
        return .custom(name, size: size)
    }
}

let CR = "◈"
