import SwiftUI
import CoreText

/// Design tokens taken 1:1 from the design canvas.
enum Theme {
    static let bg = Color(hex: 0x080D17)
    static let text = Color(hex: 0xF3F5FF)
    static let muted = Color(hex: 0x929CB1)
    static let soft = Color(hex: 0xC9D1E3)
    static let tile = Color(hex: 0x111622)
    static let control = Color(hex: 0x161C29)
    static let sheet = Color(hex: 0x0B1019).opacity(0.94)
    static let inkOnLight = Color(hex: 0x0B1730)
    static let switchOn = Color(hex: 0x748ECF)

    /// Screen side margin used everywhere (24pt).
    static let margin: CGFloat = 24
    /// The same on the watch, whose own screen edge already adds a rim of black.
    static let watchMargin: CGFloat = 12
    /// Widest the app column grows; wider screens (iPhone Duo opened) centre it.
    static let maxColumn: CGFloat = 440
    /// The stat row above each hero sits a little further in, as in the design canvas.
    static let statMargin: CGFloat = 32
    /// Floating sheets keep this gap to the screen edges.
    static let sheetInset: CGFloat = 10

    /// Light primary button gradient ("Add water").
    static let primary = LinearGradient(
        stops: [.init(color: Color(hex: 0xE4EDFF), location: 0),
                .init(color: Color(hex: 0xC9DCFF), location: 0.65),
                .init(color: Color(hex: 0xB8CEFF), location: 1)],
        startPoint: UnitPoint(x: 0.35, y: 0), endPoint: UnitPoint(x: 0.65, y: 1))

    /// Faint glass used for secondary round buttons.
    static let glass = LinearGradient(
        colors: [Color(hex: 0xC1D0FF, alpha: 0x16), Color(hex: 0xC1D0FF, alpha: 0x06)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    // MARK: Component colors (values from the design canvas; the lint allows Color(hex:) only here)

    // Controls
    static let primaryGlowNear = Color(hex: 0x8BADFF)
    static let primaryGlowFar = Color(hex: 0xA4BFFF)
    static let glassRim = Color(hex: 0xC5D4FF, alpha: 0x12)
    static let switchOff = Color(hex: 0xA4B6DA, alpha: 0x25)
    static let switchRim = Color(hex: 0xDCE7FF, alpha: 0x22)
    static let switchKnobShade = Color(hex: 0xD8E3FF)
    static let scrim = Color(hex: 0x020409, alpha: 0xA6)
    static let insightsScrim = Color(hex: 0x030713, alpha: 0x66)
    static let sheetGlow = Color(hex: 0x182133, alpha: 0x80)
    static let toast = Color(hex: 0x1C2C46)
    static let undo = Color(hex: 0xA9C4FF)
    static let wheelTrack = Color(hex: 0xC9D8FF, alpha: 0x2B)
    static let wheelDot = Color(hex: 0x293244)

    // Tracks, rings and checks
    static let track = Color(hex: 0xB7CCFF, alpha: 0x14)
    static let ringTrack = Color(hex: 0xB7CCFF, alpha: 0x1C)
    static let chartColumn = Color(hex: 0xB7CCFF, alpha: 0x0F)
    static let emptyDot = Color(hex: 0xB7CCFF, alpha: 0x40)
    static let goalLine = Color(hex: 0xDCE8FF, alpha: 0x40)
    static let selectedDay = Color(hex: 0xDCE8FF, alpha: 0x24)
    static let allRoutines = Color(hex: 0xDCE8FF)
    static let checkFill = Color(hex: 0xEEF4FF)
    static let checkGlow = Color(hex: 0xD5E5FF, alpha: 0x66)
    static let checkGlowSoft = Color(hex: 0xD5E5FF, alpha: 0x55)
    static let checkRing = Color(hex: 0xC3D6FF, alpha: 0x59)
    static let checkRingFaint = Color(hex: 0xC3D6FF, alpha: 0x47)

    // Screens
    static let settingsBloom = Color(hex: 0x14223D, alpha: 0x66)
    /// The one word that removes data ("Erase"), a soft coral like the heart, never alarm red.
    static let destructive = Color(hex: 0xFF8F9C)
    static let waterBloom = Color(hex: 0x194CA6)
    static let presetWaterOn = Color(hex: 0x95C5FF, alpha: 0x69)
    static let presetWaterOff = Color(hex: 0x8BB1FF, alpha: 0x33)
    static let presetOutline = Color(hex: 0xDCE8FF)
    static let presetLineOn = Color(hex: 0xE5F3FF)
    static let presetLineOff = Color(hex: 0xD6E6FF, alpha: 0x96)
    static let presetTileOn = Color(hex: 0x151C2B)
    static let presetGlow = Color(hex: 0x7FA8FF, alpha: 0x30)
    static let presetRim = Color(hex: 0x7FA8FF, alpha: 0x3D)
    static let walkBloom = Color(hex: 0x2F9F7A)
    static let stepLit = Color(hex: 0xB5F0D6)
    static let stepDim = Color(hex: 0xB7CCFF)
    static let stepGlow = Color(hex: 0x5FD3A3, alpha: 0xAA)
    static let runBloom = Color(hex: 0x1A8FB0)
    static let route = Color(hex: 0xD2F5FB)
    static let heartRing = Color(hex: 0xFF8F9C, alpha: 0x40)
    static let heartGlow = Color(hex: 0xE8485C, alpha: 0x66)

    /// Insights bar fills, top to bottom.
    enum Chart {
        static let water = LinearGradient(colors: [Color(hex: 0xBCD2FF), Color(hex: 0x5F8EF2)], startPoint: .top, endPoint: .bottom)
        static let sleep = LinearGradient(colors: [Color(hex: 0x5A50C4), Color(hex: 0xBDB4FF)], startPoint: .top, endPoint: .bottom)
        static let walk = LinearGradient(colors: [Color(hex: 0xC9F5E2), Color(hex: 0x4FBF96)], startPoint: .top, endPoint: .bottom)
        static let run = LinearGradient(colors: [Color(hex: 0xD2F5FB), Color(hex: 0x3FB4D0)], startPoint: .top, endPoint: .bottom)
        /// The heart bubble's radial stops, light to dark.
        static let heart = [Color(hex: 0xFFF1F1), Color(hex: 0xFFA3AB), Color(hex: 0xE8485C), Color(hex: 0x8A1A2C)]
    }

    static let ease = Animation.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.45)
}

extension Color {
    init(hex: UInt32, alpha: UInt8 = 0xFF) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: Double(alpha) / 255)
    }
}

// MARK: - Fonts

enum Fonts {
    /// Written once by `register()` at launch, before any view reads it; read-only afterwards.
    nonisolated(unsafe) private static var names: [String: String] = [:]

    /// Registers the bundled Inter files and remembers their PostScript names.
    static func register() {
        let files = ["Inter-Regular", "Inter-Medium", "Inter-SemiBold",
                     "InterDisplay-ExtraLight", "InterDisplay-Light", "InterDisplay-Regular", "InterDisplay-Medium"]
        for file in files {
            guard let url = Bundle.main.url(forResource: file, withExtension: "ttf"),
                  let provider = CGDataProvider(url: url as CFURL),
                  let font = CGFont(provider) else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let ps = font.postScriptName as String? { names[file] = ps }
        }
    }

    /// Body text (Inter).
    static func body(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let file: String
        switch weight {
        case .medium: file = "Inter-Medium"
        case .semibold, .bold: file = "Inter-SemiBold"
        default: file = "Inter-Regular"
        }
        // Grows with the reader's text size; the root view caps it at xxLarge so layouts hold.
        if let n = names[file] { return .custom(n, size: size, relativeTo: .body) }
        return .system(size: size, weight: weight)
    }

    /// Display numerals and titles (Inter Display, the closest bundled cut to Inter Tight).
    static func display(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let file: String
        switch weight {
        case .ultraLight, .thin: file = "InterDisplay-ExtraLight"
        case .light: file = "InterDisplay-Light"
        case .medium, .semibold, .bold: file = "InterDisplay-Medium"
        default: file = "InterDisplay-Regular"
        }
        if let n = names[file] { return .custom(n, fixedSize: size) }
        return .system(size: size, weight: weight)
    }
}

// MARK: - Shared text styles

extension View {
    func titleStyle() -> some View {
        font(Fonts.display(32, .medium)).tracking(-1.05).foregroundStyle(Theme.text)
    }
    func heroStyle() -> some View {
        font(Fonts.display(80)).tracking(-4).monospacedDigit().foregroundStyle(Theme.text)
    }
    func bodyStyle(_ color: Color = Theme.text) -> some View {
        font(Fonts.body(16)).tracking(-0.3).foregroundStyle(color)
    }
}
