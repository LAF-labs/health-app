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

    /// Screen side margin used everywhere (24pt). Inside a floating sheet, which sits 10pt in, use `margin - 10`.
    static let margin: CGFloat = 24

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

    static let ease = Animation.timingCurve(0.22, 0.9, 0.25, 1, duration: 0.45)
    static let springy = Animation.timingCurve(0.3, 1.35, 0.4, 1, duration: 0.5)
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
    private static var names: [String: String] = [:]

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
