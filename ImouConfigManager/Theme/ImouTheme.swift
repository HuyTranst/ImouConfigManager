import SwiftUI

enum ImouTheme {
    // Màu chuẩn trích xuất từ Imou Installer colors.xml
    static let searchBgTop = Color(hex: 0xD3DFFE)
    static let c40TextPrimary = Color(hex: 0x2C2C2C)
    static let c41TextSecondary = Color(hex: 0x8F8F8F)
    static let c43White = Color(hex: 0xFFFFFF)
    static let c54Background = Color(hex: 0xF6F6F6)
    static let c30Error = Color(hex: 0xFF4F4F)
    static let c30ErrorBg = Color(hex: 0xFF4F4F).opacity(0.10)
    static let imouOrange = Color(hex: 0xF1822E)
    static let primaryBlue = Color(hex: 0x2D68FF)
    static let successGreen = Color(hex: 0x22C55E)
    static let warningAmber = Color(hex: 0xF59E0B)
    static let dividerColor = Color(hex: 0xECECEC)
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

struct ImouPrimaryButtonStyle: ButtonStyle {
    var isEnabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                RoundedRectangle(cornerRadius: 25)
                    .fill(isEnabled ? ImouTheme.imouOrange : ImouTheme.imouOrange.opacity(0.45))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
