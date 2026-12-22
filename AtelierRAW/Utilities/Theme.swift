import SwiftUI

enum Theme {
    // Lightroom / Photoshop pro dark studio palette
    static let background = Color(red: 0.055, green: 0.055, blue: 0.065)       // #0E0E11
    static let panel = Color(red: 0.094, green: 0.094, blue: 0.110)            // #18181C
    static let surface = Color(red: 0.137, green: 0.137, blue: 0.161)          // #232329
    static let surfaceElevated = Color(red: 0.180, green: 0.180, blue: 0.212)  // #2E2E36
    static let divider = Color.white.opacity(0.08)

    static let textPrimary = Color(red: 0.94, green: 0.94, blue: 0.96)
    static let textSecondary = Color(red: 0.62, green: 0.62, blue: 0.68)
    static let textMuted = Color(red: 0.44, green: 0.44, blue: 0.50)

    static let accent = Color(red: 0.231, green: 0.510, blue: 0.965)           // #3B82F6 pro blue
    static let rawAmber = Color(red: 0.961, green: 0.620, blue: 0.043)         // #F59E0B RAW badge
    static let aiPurple = Color(red: 0.659, green: 0.333, blue: 0.969)         // #A855F7 AI tools
    static let success = Color(red: 0.133, green: 0.773, blue: 0.369)          // #22C55E
    static let danger = Color(red: 0.937, green: 0.267, blue: 0.267)           // #EF4444
}
