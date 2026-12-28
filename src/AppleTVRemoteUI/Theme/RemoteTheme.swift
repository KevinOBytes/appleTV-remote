import SwiftUI

/// Semantic design tokens matching `docs/DESIGN.md` and `docs/BRAND.md`.
public enum RemoteTheme {
    // Dimensions
    public static let standardWidth: CGFloat = 320
    public static let standardHeight: CGFloat = 660
    public static let deckWidth: CGFloat = 660
    public static let miniWidth: CGFloat = 236
    public static let miniHeight: CGFloat = 340
    public static let clickpadSize: CGFloat = 184
    public static let selectWellSize: CGFloat = 68
    public static let primaryButtonSize: CGFloat = 52

    // Colors (adaptive dark-first aesthetic with high contrast light mode parity)
    public static let chassisDark = Color(red: 0.067, green: 0.075, blue: 0.094)       // #111318
    public static let surfaceDark = Color(red: 0.118, green: 0.133, blue: 0.169)       // #1E222B
    public static let surfacePressedDark = Color(red: 0.165, green: 0.188, blue: 0.239) // #2A303D
    public static let clickpadCenterDark = Color(red: 0.082, green: 0.094, blue: 0.125) // #151820

    public static let chassisLight = Color(red: 0.949, green: 0.957, blue: 0.969)      // #F2F4F7
    public static let surfaceLight = Color.white                                       // #FFFFFF
    public static let primaryInkLight = Color(red: 0.067, green: 0.094, blue: 0.153)   // #111827
    public static let primaryInkDark = Color(red: 0.961, green: 0.969, blue: 0.980)    // #F5F7FA

    public static let accentIceDark = Color(red: 0.220, green: 0.741, blue: 0.973)     // #38BDF8
    public static let accentIceLight = Color(red: 0.008, green: 0.518, blue: 0.780)    // #0284C7
    public static let statusConnected = Color(red: 0.204, green: 0.827, blue: 0.600)   // #34D399
    public static let statusPairing = Color(red: 0.984, green: 0.749, blue: 0.141)     // #FBBF24
    public static let statusOffline = Color(red: 0.973, green: 0.443, blue: 0.443)     // #F87171

    // Motion
    public static let buttonPressSpring = Animation.spring(response: 0.16, dampingFraction: 0.72)
    public static let drawerSpring = Animation.spring(response: 0.28, dampingFraction: 0.86)
}
