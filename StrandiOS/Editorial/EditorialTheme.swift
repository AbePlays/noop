#if os(iOS)
import SwiftUI

/// Surface polarity for the Editorial × Swiss iPhone UI.
/// Daylight maps to the light palette (warm paper), Night Ink to the dark palette (OLED slate).
enum EditorialTone: String, CaseIterable, Identifiable {
    case daylight
    case nightInk

    var id: String { rawValue }

    var label: String {
        switch self {
        case .daylight: return "Daylight"
        case .nightInk: return "Night Ink"
        }
    }

    var colorScheme: ColorScheme {
        switch self {
        case .daylight: return .light
        case .nightInk: return .dark
        }
    }
}

/// User-selectable appearance for the Editorial UI: follow iOS (System), or force Light or Dark.
/// Stored under NOOP's shared `theme.appearance` key (`AppearanceMode.storageKey`) so Classic NOOP
/// and Editorial always agree on the active theme.
enum EditorialAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    static let storageKey = "theme.appearance"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// `nil` for `.system` so SwiftUI follows the device's appearance setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Resolves the active appearance to a concrete Editorial palette polarity. `.system` follows
    /// the environment's live color scheme.
    func resolvedTone(systemScheme: ColorScheme) -> EditorialTone {
        switch self {
        case .light: return .daylight
        case .dark: return .nightInk
        case .system: return systemScheme == .dark ? .nightInk : .daylight
        }
    }
}

/// Semantic signal status used sparingly across hero deltas, band markers, and sparklines.
enum EditorialSignalTone: Equatable, Sendable {
    case good
    case warn
    case low
    case neutral
}

/// Scoped color tokens matching the approved Editorial × Swiss prototype.
/// Daylight uses warm paper and espresso ink; Night Ink preserves the same contrast
/// hierarchy for OLED viewing without neon glows or drop shadows.
struct EditorialPalette: Equatable {
    let background: Color
    let paper: Color
    let ink: Color
    let mutedInk: Color
    let rule: Color
    let strongRule: Color
    let track: Color
    let band: Color
    let sage: Color
    let sageSoft: Color
    let slate: Color
    let amber: Color
    let hot: Color

    static let daylight = EditorialPalette(
        background: Color(hex: 0xFAF9F6),
        paper: Color(hex: 0xF4F1EA),
        ink: Color(hex: 0x1A1916),
        mutedInk: Color(hex: 0x6F6A61),
        rule: Color(hex: 0xE2DDD2),
        strongRule: Color(hex: 0x1A1916),
        track: Color(hex: 0xECE8DF),
        band: Color(hex: 0xCFC9BC),
        sage: Color(hex: 0x2F5D46),
        sageSoft: Color(hex: 0x7E9F8B),
        slate: Color(hex: 0x3B5F7A),
        amber: Color(hex: 0xB8833D),
        hot: Color(hex: 0xD44224)
    )

    static let nightInk = EditorialPalette(
        background: Color(hex: 0x151412),
        paper: Color(hex: 0x1B1A17),
        ink: Color(hex: 0xF2EFE9),
        mutedInk: Color(hex: 0x9B958A),
        rule: Color(hex: 0x2D2A25),
        strongRule: Color(hex: 0xE4E0D8),
        track: Color(hex: 0x25231F),
        band: Color(hex: 0x454139),
        sage: Color(hex: 0x7AB394),
        sageSoft: Color(hex: 0x4F7D64),
        slate: Color(hex: 0x7FA7C4),
        amber: Color(hex: 0xD7A661),
        hot: Color(hex: 0xEE6548)
    )

    static func resolve(_ tone: EditorialTone) -> EditorialPalette {
        tone == .daylight ? .daylight : .nightInk
    }

    func color(for signal: EditorialSignalTone) -> Color {
        switch signal {
        case .good: return sage
        case .warn: return amber
        case .low: return hot
        case .neutral: return mutedInk
        }
    }
}

/// Editorial × Swiss type scale using native Apple font families:
/// New York (`.serif`) for editorial display numbers & verdicts, SF Pro for body copy,
/// and SF Mono (`.monospaced`) with tabular digits for micro-labels, units, and deltas.
enum EditorialType {
    static let heroNumber = Font.system(size: 58, weight: .regular, design: .serif)
    static let heroUnit = Font.system(size: 34, weight: .regular, design: .serif).italic()
    static let verdict = Font.system(size: 27, weight: .regular, design: .serif)
    static let screenTitle = Font.system(size: 30, weight: .regular, design: .serif)
    static let archiveBig = Font.system(size: 56, weight: .regular, design: .serif)

    // Sleep tab — single-night editorial hierarchy
    static let sleepHero = Font.system(size: 55, weight: .regular, design: .serif)
    static let sleepHeroUnit = Font.system(size: 22, weight: .regular, design: .serif).italic()
    static let sleepPerf = Font.system(size: 30, weight: .regular, design: .serif)
    static let sleepPerfUnit = Font.system(size: 16, weight: .regular, design: .serif)
    static let sleepVerdict = Font.system(size: 22, weight: .regular, design: .serif)
    static let sleepSectionBig = Font.system(size: 34, weight: .regular, design: .serif)
    static let sleepEmptyTitle = Font.system(size: 30, weight: .regular, design: .serif)
    static let sleepTableHead = Font.system(size: 7.8, weight: .regular, design: .monospaced)
    static let sleepTableTime = Font.system(size: 11, weight: .medium, design: .monospaced)
    static let sleepTableMeta = Font.system(size: 9, weight: .regular, design: .monospaced)
    static let sleepVitalName = Font.system(size: 11.5, weight: .medium)
    static let sleepVitalDelta = Font.system(size: 8.5, weight: .regular, design: .monospaced)
    static let sleepVitalValue = Font.system(size: 13, weight: .medium, design: .monospaced)
    static let sleepVitalUnit = Font.system(size: 8.5, weight: .regular)
    static let sleepVitalSparkMissing = Font.system(size: 9, weight: .regular, design: .monospaced)
    static let sleepDebtCaption = Font.system(size: 8, weight: .regular, design: .monospaced)
    static let sleepFoot = Font.system(size: 7.8, weight: .regular, design: .monospaced)
    static let sleepHypnoLabel = Font.system(size: 7.2, weight: .regular, design: .monospaced)
    static let sleepHypnoTick = Font.system(size: 8, weight: .regular, design: .monospaced)
    static let sleepImportedTitle = Font.system(size: 18, weight: .regular, design: .serif)
    static let sleepImportedNote = Font.system(size: 8.5, weight: .regular, design: .monospaced)
    static let sleepBody = Font.system(size: 11.5, weight: .regular)
    static let sleepEmptyNote = Font.system(size: 8, weight: .regular, design: .monospaced)

    static let vitalValue = Font.system(size: 26, weight: .semibold, design: .default)
    static let vitalUnit = Font.system(size: 11, weight: .regular, design: .default)
    static let rowTitle = Font.system(size: 12.5, weight: .semibold, design: .default)
    static let tableTitle = Font.system(size: 12.5, weight: .medium, design: .default)
    static let body = Font.system(size: 12.5, weight: .regular, design: .default)
    static let caption = Font.system(size: 11.5, weight: .regular, design: .default)

    static let kicker = Font.system(size: 9.5, weight: .regular, design: .monospaced)
    static let micro = Font.system(size: 9.5, weight: .medium, design: .monospaced)
    static let dataMono = Font.system(size: 12, weight: .regular, design: .monospaced)
    static let deltaMono = Font.system(size: 10.5, weight: .regular, design: .monospaced)
    static let scaleMono = Font.system(size: 8.5, weight: .regular, design: .monospaced)
}

/// Shared layout constants for hairline precision and comfortable iPhone 15 Pro Max spacing.
enum EditorialLayout {
    static let horizontalInset: CGFloat = 18
    static let hairline: CGFloat = 1
    static let strongRule: CGFloat = 1.5
}

private struct EditorialPaletteKey: EnvironmentKey {
    static let defaultValue: EditorialPalette = .daylight
}

extension EnvironmentValues {
    var editorialPalette: EditorialPalette {
        get { self[EditorialPaletteKey.self] }
        set { self[EditorialPaletteKey.self] = newValue }
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, opacity: opacity)
    }
}
#endif
