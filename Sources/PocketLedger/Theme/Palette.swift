import AppKit
import SwiftUI

/// Colour tokens. Every colour in the app comes from here.
///
/// The look is a pocket notebook: warm paper, dark ink, and a bookbinding green
/// as the single accent. Money-in and money-out are an ocean blue and a rust
/// orange, a pair chosen to stay distinguishable with colour-vision deficiencies;
/// direction is always repeated with a sign, an icon or a label as well.
enum Palette {
    // Surfaces
    static let canvas = dynamic(light: 0xF5F2EA, dark: 0x151816)
    static let surface = dynamic(light: 0xFFFDF8, dark: 0x1E2220)
    static let surfaceSunken = dynamic(light: 0xEEEAE0, dark: 0x191C1A)
    static let surfaceHover = dynamic(light: 0xF7F3EA, dark: 0x242926)
    static let hairline = dynamic(light: 0xE3DED2, dark: 0x2D322F)

    // Ink
    static let ink = dynamic(light: 0x1D211F, dark: 0xECE9E1)
    static let inkSecondary = dynamic(light: 0x5C635E, dark: 0xA6ABA3)
    static let inkTertiary = dynamic(light: 0x7F857E, dark: 0x7D847D)

    // Brand
    static let accent = dynamic(light: 0x1F5945, dark: 0x7CC4A4)
    static let accentSoft = dynamic(light: 0xE2ECE5, dark: 0x22332C)
    /// Text and icons placed on an `accent` fill.
    static let onAccent = dynamic(light: 0xFBF8F1, dark: 0x10201A)

    // Money direction. The "mark" variants fill chart bars and icon badges;
    // the "text" variants are darker/lighter steps that pass text contrast.
    static let moneyIn = dynamic(light: 0x0E7FA8, dark: 0x2C9CC8)
    static let moneyInText = dynamic(light: 0x0A6788, dark: 0x5DB8DE)
    static let moneyInSoft = dynamic(light: 0xE0EEF3, dark: 0x1B2D35)
    static let moneyOut = dynamic(light: 0xC8612A, dark: 0xD7763C)
    static let moneyOutSoft = dynamic(light: 0xF6E6DC, dark: 0x352419)

    // Lending and borrowing
    static let owedToYou = accent
    static let owedToYouSoft = accentSoft
    static let youOwe = dynamic(light: 0x8C6210, dark: 0xD4A447)
    static let youOweSoft = dynamic(light: 0xF3EAD6, dark: 0x332A17)

    // Status: only for things that need attention, always with an icon and words.
    static let attention = dynamic(light: 0xB23A2E, dark: 0xE5735F)
    static let attentionSoft = dynamic(light: 0xF6E0DC, dark: 0x3A201C)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light)
        })
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
