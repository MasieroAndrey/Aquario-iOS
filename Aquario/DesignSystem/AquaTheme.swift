import SwiftUI

enum AquaTheme {
    static let accent = adaptive(0x1C5C69, 0xB9DFE6)
    static let tint = adaptive(0xEAF3F5, 0x263D46)
    static let background = adaptive(0xF5F4F0, 0x152126)
    static let surface = adaptive(0xFFFEFB, 0x213139)
    static let border = adaptive(0xDEDCD5, 0x41535A)
    static let ink = adaptive(0x223139, 0xEFF5F6)
    static let muted = adaptive(0x5B6870, 0xBECBD0)
    static let warning = adaptive(0x8A4328, 0xFFC09F)
    static let warmTint = adaptive(0xFAF0E3, 0x422F27)

    static let actionInk = adaptive(0xFFFFFF, 0x142C35)
    static let cardShadow = adaptive(0x182531, 0x000000).opacity(0.07)

    static let primaryFill = adaptive(0xDCECF1, 0xB9DFE6)
    static let primaryInk = adaptive(0x173741, 0x173741)

    static let onPhoto = adaptive(0xF4FAFC, 0xF4FAFC)
    static let onPhotoMuted = adaptive(0xCDDFE8, 0xCDDFE8)
    static let onPhotoWarning = adaptive(0xFFC4A1, 0xFFC4A1)

    static let rowRadius: CGFloat = 10
    static let controlRadius: CGFloat = 14
    static let cardRadius: CGFloat = 20
    static let coverRadius: CGFloat = 20

    static func title(_ style: Font.TextStyle) -> Font {
        switch style {
        case .largeTitle, .title: .system(style, design: .serif, weight: .semibold)
        default: .system(style, design: .default, weight: .semibold)
        }
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}
