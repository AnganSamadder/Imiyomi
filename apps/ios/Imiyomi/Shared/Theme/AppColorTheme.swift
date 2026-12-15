import Foundation
import SwiftUI

/// App chrome colors, independent of subject, grading, and SRS semantics.
public enum AppColorTheme: String, CaseIterable, Identifiable, Sendable {
    case imiyomi
    // The Classic preset retains its original persisted identifier.
    case wanikani
    case matcha
    case sakura
    case ink
    case aurora
    case marigold
    case deepSea = "deep-sea"
    case ember
    case blueHour = "blue-hour"
    case parchment
    case wisteria
    case neonDusk = "neon-dusk"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .imiyomi: return "Imiyomi"
        case .wanikani: return "Classic"
        case .matcha: return "Matcha"
        case .sakura: return "Sakura"
        case .ink: return "Ink"
        case .aurora: return "Aurora"
        case .marigold: return "Marigold"
        case .deepSea: return "Deep Sea"
        case .ember: return "Ember"
        case .blueHour: return "Blue Hour"
        case .parchment: return "Parchment"
        case .wisteria: return "Wisteria"
        case .neonDusk: return "Neon Dusk"
        }
    }

    // An exhaustive lookup keeps every preset paired with its palette.
    // swiftlint:disable:next cyclomatic_complexity
    public func palette(
        for colorScheme: ColorScheme,
        contrast: ColorSchemeContrast = .standard
    ) -> AppPalette {
        let dark = colorScheme == .dark
        let increased = contrast == .increased
        switch self {
        case .imiyomi: return imiyomiPalette(dark: dark, increased: increased)
        case .wanikani: return wanikaniPalette(dark: dark, increased: increased)
        case .matcha: return matchaPalette(dark: dark, increased: increased)
        case .sakura: return sakuraPalette(dark: dark, increased: increased)
        case .ink: return inkPalette(dark: dark, increased: increased)
        case .aurora: return auroraPalette(dark: dark, increased: increased)
        case .marigold: return marigoldPalette(dark: dark, increased: increased)
        case .deepSea: return deepSeaPalette(dark: dark, increased: increased)
        case .ember: return emberPalette(dark: dark, increased: increased)
        case .blueHour: return blueHourPalette(dark: dark, increased: increased)
        case .parchment: return parchmentPalette(dark: dark, increased: increased)
        case .wisteria: return wisteriaPalette(dark: dark, increased: increased)
        case .neonDusk: return neonDuskPalette(dark: dark, increased: increased)
        }
    }

    private func imiyomiPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0x98F8E6 : 0x69DBCA,
                screenBackground: increased ? 0x050E0E : 0x101B1B,
                cardBackground: increased ? 0x112322 : 0x213332,
                cardBorder: increased ? 0x92BEB7 : 0x476663,
                headerStart: increased ? 0x073632 : 0x105550,
                headerEnd: increased ? 0x041F20 : 0x0E3539,
                decoration: increased ? 0x9FC1FC : 0x729FDF,
                activityPeak: increased ? 0x98F8E6 : 0x69DBCA,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x00423E : 0x00645D,
            screenBackground: increased ? 0xFFFCF5 : 0xF8F4EB,
            cardBackground: 0xFFFDF8,
            cardBorder: increased ? 0x596D68 : 0xDAD6CB,
            headerStart: increased ? 0x003F3B : 0x075E58,
            headerEnd: increased ? 0x06282B : 0x10383D,
            decoration: increased ? 0x3864A6 : 0x8FB3E9,
            activityPeak: increased ? 0x00423E : 0x00645D,
            increasedContrast: increased
        )
    }

    private func wanikaniPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xFFA0D8 : 0xF28BCB,
                screenBackground: increased ? 0x09070F : 0x100D17,
                cardBackground: increased ? 0x282332 : 0x322D3D,
                cardBorder: increased ? 0xB8A5C7 : 0x64566F,
                headerStart: increased ? 0x382445 : 0x603D7A,
                headerEnd: increased ? 0x21162F : 0x3E2651,
                decoration: increased ? 0xBD8DDD : 0x80569E,
                activityPeak: increased ? 0xE4C0FF : 0xC89DE8,
                increasedContrast: increased,
                secondaryControlBorder: increased ? 0xCEB3CD : 0x916E90
            )
        }
        return AppPalette(
            accent: increased ? 0x97005D : 0xBE167F,
            screenBackground: increased ? 0xFAF8FC : 0xF3F1F6,
            cardBackground: 0xFFFFFF,
            cardBorder: increased ? 0x6E5A7B : 0xDCD7E3,
            headerStart: increased ? 0x3B1E50 : 0x45265A,
            headerEnd: increased ? 0x251233 : 0x2B183B,
            decoration: increased ? 0xA35CC7 : 0xD2A6EE,
            activityPeak: increased ? 0x470E6B : 0x7028A0,
            increasedContrast: increased
        )
    }

    private func matchaPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xC0DE96 : 0xACCD86,
                screenBackground: increased ? 0x080D07 : 0x141A12,
                cardBackground: increased ? 0x11190E : 0x202A1D,
                cardBorder: increased ? 0x94A581 : 0x47573D,
                headerStart: increased ? 0x1C3216 : 0x304A27,
                headerEnd: increased ? 0x101F0C : 0x1B3017,
                decoration: increased ? 0x9BBE76 : 0x718D56,
                activityPeak: increased ? 0xCCEAA8 : 0xACCD86,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x2C4D23 : 0x466A32,
            screenBackground: increased ? 0xF8FBF4 : 0xEFF3E8,
            cardBackground: 0xFEFFFA,
            cardBorder: increased ? 0x57694A : 0xCAD5BC,
            headerStart: increased ? 0x29431F : 0x3D5D32,
            headerEnd: increased ? 0x182C13 : 0x243E20,
            decoration: increased ? 0x7A965E : 0xB6CD96,
            activityPeak: increased ? 0x28461D : 0x466A32,
            increasedContrast: increased
        )
    }

    private func sakuraPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xFFB0C5 : 0xF29BB6,
                screenBackground: increased ? 0x10080B : 0x211419,
                cardBackground: increased ? 0x1D1015 : 0x322029,
                cardBorder: increased ? 0xBA8B9C : 0x65434F,
                headerStart: increased ? 0x50182B : 0x6E2942,
                headerEnd: increased ? 0x310E1A : 0x431B2C,
                decoration: increased ? 0xD89AAF : 0xA3667D,
                activityPeak: increased ? 0xFFC2D4 : 0xF29BB6,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x8C2040 : 0xAB365B,
            screenBackground: increased ? 0xFFF7F9 : 0xFBEFF2,
            cardBackground: 0xFFFCFD,
            cardBorder: increased ? 0x8A5364 : 0xE6C8D1,
            headerStart: increased ? 0x70233D : 0x963653,
            headerEnd: increased ? 0x4E172A : 0x6E2640,
            decoration: increased ? 0xBF7189 : 0xE8ACBE,
            activityPeak: increased ? 0x711D39 : 0xAB365B,
            increasedContrast: increased
        )
    }

    private func inkPalette(dark: Bool, increased: Bool) -> AppPalette {
        if dark {
            return AppPalette(
                accent: increased ? 0xD6E3F3 : 0xB6C7DF,
                screenBackground: increased ? 0x06090D : 0x12171F,
                cardBackground: increased ? 0x0E141D : 0x1E2733,
                cardBorder: increased ? 0x92A3BA : 0x455366,
                headerStart: increased ? 0x17202C : 0x2D3848,
                headerEnd: increased ? 0x0B1019 : 0x19222F,
                decoration: increased ? 0xA7BBD6 : 0x6D819E,
                activityPeak: increased ? 0xDFEAF9 : 0xB6C7DF,
                increasedContrast: increased
            )
        }
        return AppPalette(
            accent: increased ? 0x222B39 : 0x455268,
            screenBackground: increased ? 0xF8FAFD : 0xEDF0F5,
            cardBackground: 0xFFFFFF,
            cardBorder: increased ? 0x5A6678 : 0xCAD1DC,
            headerStart: increased ? 0x242C39 : 0x3F4654,
            headerEnd: increased ? 0x121923 : 0x222833,
            decoration: increased ? 0x8391A8 : 0xB1BDCE,
            activityPeak: increased ? 0x222B39 : 0x455268,
            increasedContrast: increased
        )
    }
}

extension EnvironmentValues {
    @Entry var appColorTheme: AppColorTheme = .imiyomi
}

/// Resolved, immutable appearance tokens. Activity colors indicate volume only.
public struct AppPalette {
    /// Tint/text on app surfaces. Solid fills use white labels in light mode, black in dark mode.
    public let accent: Color
    public let screenBackground: Color
    public let cardBackground: Color
    public let cardBorder: Color
    public let secondaryControlBorder: Color
    public let headerStart: Color
    public let headerEnd: Color
    public let decoration: Color

    private let activityColors: [Color]
    private let activityForegrounds: [Color]

    public var headerGradient: LinearGradient {
        LinearGradient(colors: [headerStart, headerEnd], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    public var decorativeGradient: LinearGradient {
        LinearGradient(colors: [decoration.opacity(0.45), decoration.opacity(0)], startPoint: .top, endPoint: .bottom)
    }

    public func activityColor(for count: Int) -> Color {
        activityColors[activityBin(for: count)]
    }

    /// Chooses opaque black or white for at least 4.5:1 contrast on each activity fill.
    public func activityForeground(for count: Int) -> Color {
        activityForegrounds[activityBin(for: count)]
    }

    init(
        accent: UInt32,
        screenBackground: UInt32,
        cardBackground: UInt32,
        cardBorder: UInt32,
        headerStart: UInt32,
        headerEnd: UInt32,
        decoration: UInt32,
        activityPeak: UInt32,
        increasedContrast: Bool,
        secondaryControlBorder: UInt32? = nil
    ) {
        self.accent = PaletteRGB(accent).color
        self.screenBackground = PaletteRGB(screenBackground).color
        self.cardBackground = PaletteRGB(cardBackground).color
        self.cardBorder = PaletteRGB(cardBorder).color
        self.secondaryControlBorder = PaletteRGB(secondaryControlBorder ?? cardBorder).color
        self.headerStart = PaletteRGB(headerStart).color
        self.headerEnd = PaletteRGB(headerEnd).color
        self.decoration = PaletteRGB(decoration).color

        let base = PaletteRGB(screenBackground)
        let peak = PaletteRGB(activityPeak)
        let strengths = increasedContrast ? [0, 0.32, 0.56, 0.78, 1] : [0, 0.25, 0.5, 0.75, 1]
        let activityRGBs = strengths.map { base.mixed(with: peak, fraction: $0) }
        activityColors = activityRGBs.map(\.color)
        activityForegrounds = activityRGBs.map(\.readableForeground)
    }

    private func activityBin(for count: Int) -> Int {
        switch count {
        case ...0: return 0
        case 1...3: return 1
        case 4...9: return 2
        case 10...29: return 3
        default: return 4
        }
    }
}

private struct PaletteRGB {
    let red: Double
    let green: Double
    let blue: Double

    init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    private init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }

    var readableForeground: Color {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        let blackContrast = (luminance + 0.05) / 0.05
        let whiteContrast = 1.05 / (luminance + 0.05)
        return blackContrast >= whiteContrast ? .black : .white
    }

    func mixed(with other: Self, fraction: Double) -> Self {
        Self(
            red: red + (other.red - red) * fraction,
            green: green + (other.green - green) * fraction,
            blue: blue + (other.blue - blue) * fraction
        )
    }
}
