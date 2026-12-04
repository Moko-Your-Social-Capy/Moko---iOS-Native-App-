//
//  Theme.swift
//  Moko
//
//  The small shared style tokens that used to live in separate files:
//  motion, the relationship-card colour families, the onboarding palettes
//  and the auth palette. The big registry (MokoScreenTheme) and the theme
//  manager stay next to this file until they are merged too.
//
//  Rule (AGENTS.md §3): screens read a name from here, never a raw number
//  or a one-off hex value.
//

import SwiftUI
import UIKit
import Observation

// MARK: - Motion

/// Shared motion/animation presets for the entire app.
/// Use these instead of hardcoded animation values for consistency.
enum MokoMotion {
    /// Snappy, responsive spring for quick interactions (selections, toggles, state changes).
    static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.86)
    /// Bouncy spring for celebratory moments and delightful completions.
    static let bouncy = Animation.spring(response: 0.5, dampingFraction: 0.6)
    /// Calm, slow easing for relaxation and breathing-like effects.
    static let calm = Animation.easeInOut(duration: 0.4)
}

/// Button press style with scale feedback (snappy animation).
struct MokoPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(reduceMotion ? .linear(duration: 0) : MokoMotion.snappy, value: configuration.isPressed)
    }
}

// MARK: - Relationship card colours

/// The five relationship themes a Moko card can wear. One colour family per
/// kind of relationship: a card about family, work, friends, dating or
/// anything else always wears the same colour.
enum MokoCardTheme: String, CaseIterable, Sendable {
    case family
    case work
    case friends
    case date
    case other

    /// The main card colour. Bold enough that white text stays easy to read.
    var card: Color {
        switch self {
        case .family:  Color(hex: 0xE0457B)   // warm rose
        case .work:    Color(hex: 0x3B7DF0)   // clear blue
        case .friends: Color(hex: 0xA855F7)   // the original purple
        case .date:    Color(hex: 0xE8590C)   // sunset orange
        case .other:   Color(hex: 0x0D9488)   // calm teal
        }
    }

    /// A darker shade of the same colour for the reflection box and chip.
    var deep: Color {
        switch self {
        case .family:  Color(hex: 0x9D174D)
        case .work:    Color(hex: 0x1E3A8A)
        case .friends: Color(hex: 0x6B21A8)
        case .date:    Color(hex: 0x7C2D12)
        case .other:   Color(hex: 0x115E59)
        }
    }

    /// A plain word for labels and VoiceOver.
    var title: String {
        switch self {
        case .family:  "Family"
        case .work:    "Work"
        case .friends: "Friends"
        case .date:    "Date"
        case .other:   "Other"
        }
    }
}

// MARK: - Onboarding (swipe deck) palette

/// Colours for the swipeable onboarding questions, taken from the Figma export.
enum OBColor {
    static let ink         = MokoTheme.titleBrown
    static let yes         = Color(hex: 0x2F6E4A)
    static let no          = Color(hex: 0xB9583F)
    static let progressOn  = Color(hex: 0x406A52)
    static let progressOff = MokoTheme.limeSelected
    static let cardFill    = MokoTheme.cardBackground
    static let cardStroke  = Color(hex: 0xDED6C7)
    static let muted       = Color(hex: 0x887B75, opacity: 0.8)
}

/// Colours for the Stitch "Swipe Deck" redesign of the question cards.
enum OBDeck {
    static let screen      = Color(hex: 0xEDE9FE)
    static let purple      = Color(hex: 0xA855F7)
    static let purpleDeep  = Color(hex: 0x6B21A8)
    static let ink         = Color(hex: 0x18181B)
    static let lime        = Color(hex: 0xA3E635)
}

// MARK: - Onboarding info palette

/// Colours for the onboarding info screens (carousel, name, age, welcome).
extension Color {
    static let ink         = MokoTheme.titleBrown
    static let forest      = Color(hex: 0x1B422F)
    static let forestLight = Color(hex: 0x26533D)
    static let cream       = MokoTheme.limeBackground
    static let cardFill    = MokoTheme.cardBackground
    static let cardStroke  = Color(hex: 0xDED6C7)
    static let track       = MokoTheme.limeSelected.opacity(0.55)
    static let dotInactive = MokoTheme.limeSelected.opacity(0.45)
    static let terracotta  = Color(hex: 0x9A442D)
}

// MARK: - Auth palette

/// Shared colours for every auth screen. Kept in one place so login, sign up
/// and the question cards always agree.
enum MokoAuthPalette {
    static let mint = Color(hex: 0xCBE6D3)
    static let mintLight = Color(hex: 0xEFF8F1)
    static let lime = Color(hex: 0xA3E635)
    static let lavender = Color(hex: 0xEDE9FE)
    static let purple = Color(hex: 0xA855F7)
    static let ink = Color(hex: 0x18181B)
    static let body = Color(hex: 0x5E6D63)
    static let border = Color(hex: 0xD7E6DB)
}


// ==========================================================================
// MARK: - From MokoScreenTheme
// ==========================================================================


// An `enum` with no cases is just a named folder for constants; you cannot create one.
enum MokoScreenTheme {

    // MARK: - §2 Color registry

    /// Every colour in the app, resolved from the active MOKO theme.
    /// Legacy token names are preserved and mapped to semantic theme colors.
    enum Colors {
        @MainActor private static var t: MokoResolvedTheme { MokoThemeManager.shared.current }
        @MainActor private static var c: MokoThemeColors { t.colors }

        // MARK: Background
        static var lightSage: Color { c.backgroundTop }
        static var cleanWhite: Color { c.backgroundBottom }
        static var canvasTop: Color { c.backgroundTop }
        static var canvasBottom: Color { c.backgroundBottom }

        // MARK: Card Surfaces
        static var surfaceWhite: Color { c.cardSurface }
        static var surfaceLavender: Color { c.elevatedCardBackground }

        static var strokeInk: Color { c.border }

        // MARK: Text Colors
        static var textTitle: Color { c.textPrimary }
        static var textMissionTitle: Color { c.textPrimary }
        static var textBody: Color { c.textSecondary }
        static var textMuted: Color { c.textSecondary.opacity(0.85) }
        static var countdownValue: Color { c.ctaAccent }

        // MARK: Data Visualization
        static var dataViolet: Color { c.chartSecondary }
        static var dataVioletDeep: Color { c.chartPrimary }
        static var dataNumeral: Color { c.chartPrimary }
        static var dataGrid: Color { c.chartGrid }
        static var dataNode: Color { c.chartPrimary }

        static var accentBlue: Color { c.ctaAccent }
        static var accentBlueTint: Color { c.ctaAccent.opacity(0.15) }

        // MARK: Avatar
        static var avatarFill: Color { c.secondary.opacity(0.35) }
        static var avatarText: Color { c.textPrimary }

        static var vectorBush: Color { c.secondary.opacity(0.15) }
        static var vectorLeaf: Color { c.accent.opacity(0.18) }

        static var tabActiveGlyph: Color { c.selectedTab }

        // MARK: Profile
        static var cream: Color { c.card }
        static var forest: Color { c.primary }
        static var sage: Color { c.secondary }

        static var heroTop: Color { c.profileAccent.opacity(t.isDark ? 0.55 : 1) }
        static var heroMid: Color { c.profileAccent.opacity(t.isDark ? 0.42 : 1) }
        static var heroBottom: Color { c.profileAccent.opacity(t.isDark ? 0.34 : 1) }
        static var heroInk: Color { t.isDark ? c.primaryText : c.inverseText }
        static var heroVector: Color { c.ctaAccent }
        static var heroVectorBush: Color { c.mokoMascotAccent.opacity(t.isDark ? 0.28 : 0.16) }
        static var heroVectorLeaf: Color { c.ctaAccent.opacity(t.isDark ? 0.24 : 0.14) }
        static var heroButtonSurface: Color { t.isDark ? c.inverseText.opacity(0.18) : c.inverseText.opacity(0.16) }

        static var avatarTop: Color { c.secondary.opacity(0.25) }
        static var avatarRing: Color { c.card }

        static var tileSage: Color { c.secondary.opacity(0.18) }
        static var tileLilac: Color { c.accent.opacity(0.14) }
        static var tileCream: Color { c.elevatedSurface }

        static var trackCream: Color { c.elevatedSurface }
        static var lockedSurface: Color { c.inputBackground }
        static var lockedInk: Color { c.placeholder }
        static var chevron: Color { c.placeholder }
        static var axisLabel: Color { c.textSecondary.opacity(0.8) }
        static var error: Color { Color(hex: 0xB9583F) }

        static var medalGold: Color { Color(hex: 0xD9A441) }
        static var medalSilver: Color { Color(hex: 0xB9C1C3) }

        // MARK: Extended data palette
        static var dataMagenta: Color { c.chart3 }
        static var dataGold: Color { c.accent }
        static var dataTeal: Color { c.secondary }
        static var dataVioletLight: Color { c.chartSecondary.opacity(0.4) }

        // Legacy chart palette aliases used by summary/insights screens.
        static var dataGreenLight: Color { c.chartSecondary.opacity(0.22) }
        static var dataGoldLight: Color { c.chartTertiary.opacity(0.22) }
        static var dataGoldDeep: Color { c.chartTertiary }
        static var dataBlueLight: Color { c.chartQuaternary.opacity(0.22) }
        static var dataIndigo: Color { c.chartQuaternary }
        static var dataIndigoLight: Color { c.chartQuaternary.opacity(0.22) }
        static var dataRoseLight: Color { c.error.opacity(0.16) }
        static var dataTealLight: Color { c.chartSecondary.opacity(0.22) }
        static var dataRustLight: Color { c.error.opacity(0.16) }

        // MARK: Parameter-specific colors
        static var parameterCourage: Color { c.chart1 }
        static var parameterCourageDark: Color { c.primary }
        static var parameterClarity: Color { c.chart2 }
        static var parameterClarityDark: Color { c.secondary }
        static var parameterPresence: Color { c.chart4 }
        static var parameterPresenceDark: Color { c.primary.opacity(0.85) }
        static var parameterWarmth: Color { c.chart3 }
        static var parameterWarmthDark: Color { c.accent }

        // MARK: Score-based colors (semantic, consistent across themes)
        static var scoreExcellent: Color { c.success }
        static var scoreExcellentDark: Color { c.success.opacity(0.85) }
        static var scoreGood: Color { c.accent }
        static var scoreGoodDark: Color { c.accent.opacity(0.85) }
        static var scoreNeedsImprovement: Color { Color(hex: 0xC4547A) }
        static var scoreNeedsImprovementDark: Color { Color(hex: 0x9A3C5D) }

        // MARK: Button & UI Colors
        static var textOnBrand: Color { c.ctaAccentText }
        static var ctaAccent: Color { c.ctaAccent }
        static var cardShadow: Color { c.cardShadow }
        static var cardGlow: Color { c.cardGlow }
        static var chartTertiary: Color { c.chartTertiary }
        static var buttonDisabled: Color { c.disabledButton }
        static var borderSubtle: Color { c.cardBorder }

        // MARK: Profile bright
        static var brightGreen: Color { c.ctaAccent }
        static var brightSun: Color { c.missionAccent }
        static var brightHeroTop: Color { c.profileAccent }
        static var brightHeroBottom: Color { c.profileAccent }
    }

    // MARK: - §1 Scale

    /// Spacing steps on a 4-point grid (s1 = 4, s2 = 8, …). Use these for padding and gaps.
    enum Space {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 20
        static let s6: CGFloat = 24
        static let s7: CGFloat = 32
        static let s8: CGFloat = 40

        /// Page gutter.
        static let page = s6
        /// Profile uses the board's 20pt inset, not the 24pt OverView gutter.
        static let profilePage: CGFloat = 20
        /// Profile card inset. The board is a touch tighter than the OverView card.
        static let profileCard: CGFloat = 15
        /// Card inset, vertical.
        static let cardVertical: CGFloat = 18
        /// Card inset, horizontal.
        static let cardHorizontal = s5
        /// Between a card and the section title above it.
        static let gapSection = s4
        /// Between two lines inside a card.
        static let gapInner = s2
        /// Between two sibling cards.
        static let gapCard = s4

        /// Floating tab capsule band, measured from the bottom edge.
        static let tabBand: CGFloat = 96
    }

    /// The card surface. Mission cards stay white in light; growth cards transparent in light.
    enum Card {
        /// Mission card fill (white in light, themed surface in dark)
        static var missionFill: Color {
            MokoThemeManager.shared.current.isDark ? Colors.surfaceWhite : Color.white
        }
        /// Progress/growth cards: white in light, themed in dark.
        static var progressFill: Color {
            MokoThemeManager.shared.current.isDark ? Colors.surfaceLavender : Color.white
        }
        /// Default/standard card fill
        static var fill: Color { Colors.surfaceWhite }
        /// §1 registers a 2pt ink outline. It is suppressed: cards separate by lift instead of line.
        static let outline: CGFloat = 0
        /// Debrief affordance wash — deliberately lighter than accent tint at full strength.
        static let wash = Colors.accentBlueTint.opacity(0.55)
    }

    /// SF Symbol point sizes. Glyphs are not type, so they get their own names.
    enum Glyph {
        static let avatar: CGFloat = 16
        static let mic: CGFloat = 18
        static let disclosure: CGFloat = 11
    }

    /// Fixed component dimensions (§6).
    enum Size {
        /// Height ÷ width of the `MokoMascot` picture. Keeps the mascot from looking squashed.
        static let mascotAspect: CGFloat = 758.0 / 592.0
        /// Size of the Moko flash image on the simulation intro screen.
        static let mascotFlash: CGFloat = 220
        static let avatar: CGFloat = 44
        static let avatarLarge: CGFloat = 84
        /// Extra-big avatar for the brighter profile hero.
        static let avatarExtraLarge: CGFloat = 130
        static let hero: CGFloat = 178
        /// Taller hero for the bigger, brighter profile section.
        static let heroLarge: CGFloat = 240
        /// Growth cards keep the taller mass they had before the migration;
        /// 140 read as too short next to the mission card.
        static let progressCard: CGFloat = 172
        static let radar: CGFloat = 106
        static let barChart = CGSize(width: 116, height: 72)
    }

    /// Corner radii. `pill` is so large that any shape becomes fully rounded.
    enum Radius {
        static let card: CGFloat = 22
        static let inner: CGFloat = 14
        static let pill: CGFloat = 999
        static let knob: CGFloat = 23
        static let avatar: CGFloat = 22
        /// Profile stat tile.
        static let tile: CGFloat = 18
        /// Profile chip and setting row.
        static let chip: CGFloat = 16
        /// Hero bottom corners.
        static let hero: CGFloat = 42
    }

    /// Line widths for borders and chart strokes.
    enum Line {
        static let card: CGFloat = 2
        static let hair: CGFloat = 1
        static let data: CGFloat = 1.5
        static let tab: CGFloat = 1
    }

    // MARK: - §6.4 Control/Slide metrics

    /// Sizes for the "slide to finish" control (`MokoSlideControl`).
    enum Control {
        static let trackHeight: CGFloat = 54
        static let knob: CGFloat = 46
        static let knobInset: CGFloat = 4
        /// How far (0–1) you must slide before letting go counts as "done".
        static let completionThreshold: CGFloat = 0.78
        static let chevronSize: CGFloat = 10
        /// Minimum touch target for the debrief affordance.
        static let mic: CGFloat = 54
    }

    // MARK: - §3 Type registry

    /// One registered type style. Sizes are scaled by Dynamic Type unless
    /// `fixed` is set, matching the spec's `moko.type.tab` exception.
    struct TextStyle {
        let size: CGFloat
        let leading: CGFloat
        let weight: Font.Weight
        let tracking: CGFloat
        let relativeTo: Font.TextStyle
        var tabularFigures: Bool = false
        var fixed: Bool = false

        /// SwiftUI adds ~20% of the point size as default leading.
        var extraLineSpacing: CGFloat { max(0, leading - size * 1.2) }
    }

    /// Named text styles. Apply one with `.mokoText(MokoScreenTheme.Typeface.body)`.
    enum Typeface {
        static let title1 = TextStyle(size: 32, leading: 38, weight: .bold,
                                      tracking: -0.4, relativeTo: .largeTitle)
        static let title2 = TextStyle(size: 22, leading: 28, weight: .semibold,
                                      tracking: -0.2, relativeTo: .title2)
        // Mid-level heading, one step below title2.
        static let title3 = TextStyle(size: 18, leading: 24, weight: .semibold,
                                      tracking: -0.1, relativeTo: .title3)
        // Section label above a form group (e.g. "Profile photo").
        static let sectionHeader = TextStyle(size: 13, leading: 18, weight: .semibold,
                                             tracking: 0.2, relativeTo: .caption)
        // Small label sitting directly above an input field.
        static let fieldLabel = TextStyle(size: 13, leading: 18, weight: .medium,
                                          tracking: 0, relativeTo: .footnote)
        static let section = TextStyle(size: 21, leading: 26, weight: .semibold,
                                       tracking: 0, relativeTo: .title3)
        static let cardTitle = TextStyle(size: 18, leading: 26, weight: .semibold,
                                         tracking: -0.2, relativeTo: .title2)
        static let body = TextStyle(size: 15, leading: 22, weight: .regular,
                                    tracking: 0, relativeTo: .subheadline)
        static let caption = TextStyle(size: 13, leading: 18, weight: .medium,
                                       tracking: 0, relativeTo: .footnote)
        static let numeral = TextStyle(size: 44, leading: 34, weight: .bold,
                                       tracking: -0.8, relativeTo: .largeTitle,
                                       tabularFigures: true)
        static let unit = TextStyle(size: 15, leading: 20, weight: .medium,
                                    tracking: 0, relativeTo: .subheadline)
        static let slider = TextStyle(size: 15, leading: 20, weight: .semibold,
                                      tracking: 0.2, relativeTo: .headline)
        static let tab = TextStyle(size: 10, leading: 12, weight: .medium,
                                   tracking: 0, relativeTo: .caption2, fixed: true)
        static let button = TextStyle(size: 16, leading: 22, weight: .semibold,
                                      tracking: 0, relativeTo: .headline)

        // MARK: Profile

        /// Stat tile value.
        static let stat = TextStyle(size: 19, leading: 21, weight: .bold,
                                    tracking: 0, relativeTo: .title2, tabularFigures: true)
        /// Smallest label: stat captions, chip labels, day axis.
        static let badge = TextStyle(size: 9.5, leading: 11, weight: .bold,
                                     tracking: 0, relativeTo: .caption2)
        /// Setting row title.
        static let rowTitle = TextStyle(size: 12.5, leading: 16, weight: .semibold,
                                        tracking: 0, relativeTo: .subheadline)
        /// Journey headline number.
        static let journeyValue = TextStyle(size: 25, leading: 30, weight: .bold,
                                            tracking: 0, relativeTo: .title2,
                                            tabularFigures: true)
        /// Profile display name.
        static let profileName = TextStyle(size: 27, leading: 32, weight: .bold,
                                           tracking: -0.3, relativeTo: .largeTitle)
    }

    // MARK: - §1 Elevation

    /// Shadow settings that make cards look like they float above the background.
    enum Elevation {
        /// Cards float on a tinted two-layer lift: contact + ambient shadow from the active theme.
        @MainActor private static var shadow: Color { MokoThemeManager.shared.current.colors.cardShadow }
        static var nearColor: Color { shadow.opacity(0.06) }
        static let nearRadius: CGFloat = 1
        static let nearOffset: CGFloat = 1

        static var ambientColor: Color { shadow.opacity(0.14) }
        static let ambientRadius: CGFloat = 13
        static let ambientOffset: CGFloat = 12

        /// The knob needs to read as grabbable, still without a hard shadow.
        static let knobColor = Color.black.opacity(0.14)
        static let knobRadius: CGFloat = 6
        static let knobOffset: CGFloat = 2

        /// The hero avatar straddles the seam, so it needs its own lift.
        static var avatarColor: Color { shadow.opacity(0.22) }
        static let avatarRadius: CGFloat = 12
        static let avatarOffset: CGFloat = 10
    }

    // MARK: - §7 Motion

    /// Shared animations. Use them with `withAnimation(MokoScreenTheme.Motion.tap) { ... }`.
    /// A "spring" moves like a bouncy spring; `easeInOut` starts and ends slowly.
    enum Motion {
        /// One-shot mascot and achievement entrances.
        static let mascotEntrance = Animation.spring(duration: 0.5, bounce: 0.2)
        /// Selection and value changes.
        static let tap = Animation.spring(response: 0.28, dampingFraction: 0.86)
        /// Release under threshold.
        static let snapBack = Animation.spring(response: 0.34, dampingFraction: 0.82)
        /// Snap to the end once the threshold is crossed.
        static let snapToEnd = Animation.spring(response: 0.24, dampingFraction: 0.9)
        /// Card state crossfade.
        static let crossfade = Animation.easeInOut(duration: 0.24)
        /// Two panels part once to reveal a finished session.
        static let completionReveal = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.28)
        /// Knob glyph swap.
        static let glyphSwap = Animation.easeInOut(duration: 0.18)
        /// Idle knob breath.
        static let breath = Animation.easeInOut(duration: 2.4)
        /// Track flash while completing.
        static let flash = Animation.easeInOut(duration: 0.12)
    }
}

// MARK: - Type application

/// Turns one of our `TextStyle`s into a real SwiftUI font.
private struct MokoTextStyleModifier: ViewModifier {
    private let style: MokoScreenTheme.TextStyle

    // @ScaledMetric grows the size when the user picks bigger text in Settings.
    @ScaledMetric private var size: CGFloat

    init(_ style: MokoScreenTheme.TextStyle) {
        self.style = style
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        // Fixed styles (like tab labels) ignore the text-size setting.
        let resolvedSize = style.fixed ? style.size : size
        // Use the font style chosen in Appearance settings (stored with the theme).
        let design = MokoThemeManager.shared.fontOption.design
        let base = Font.system(size: resolvedSize, weight: style.weight, design: design)

        return content
            // monospacedDigit makes every number the same width, so counters don't wobble.
            .font(style.tabularFigures ? base.monospacedDigit() : base)
            .tracking(style.tracking)
            .lineSpacing(style.extraLineSpacing)
    }
}

extension View {
    /// Applies a registered `moko.type.*` style, including Dynamic Type scaling.
    func mokoText(_ style: MokoScreenTheme.TextStyle) -> some View {
        modifier(MokoTextStyleModifier(style))
    }
}

// MARK: - Hex colours

extension Color {
    /// Makes a colour from a web-style hex code, e.g. `Color(hex: 0x2F6E4A)`.
    /// `>>` shifts the bits right and `& 0xFF` keeps the last two hex digits,
    /// which pulls out the red, green and blue parts one by one.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}


// ==========================================================================
// MARK: - From MokoTheme
// ==========================================================================


/// The six MOKO visual identities.
enum MokoThemeID: String, CaseIterable, Codable, Identifiable {
    // This is the user's Default palette and the app's starting theme.
    case `default`
    case lavender
    case ocean
    case blossom
    case midnight
    case batman

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .default: return "Default"
        case .lavender: return "Lavender"
        case .ocean: return "Ocean"
        case .blossom: return "Blossom"
        case .midnight: return "Midnight"
        case .batman: return "Batman"
        }
    }

    var subtitle: String {
        switch self {
        case .default: return "MOKO's original identity"
        case .lavender: return "Calm violet warmth"
        case .ocean: return "Cool and clear"
        case .blossom: return "Soft rose comfort"
        case .midnight: return "Deep indigo focus"
        case .batman: return "Dark minimal premium"
        }
    }
}

/// How the app should follow light/dark appearance.
enum MokoAppearanceMode: String, CaseIterable, Codable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var preferredColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// App-wide font style choice, stored with the theme settings.
enum MokoFontOption: String, CaseIterable, Codable, Identifiable {
    case rounded
    case standard
    case serif
    case monospaced

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .rounded: return "Rounded"
        case .standard: return "Standard"
        case .serif: return "Serif"
        case .monospaced: return "Mono"
        }
    }

    var design: Font.Design {
        switch self {
        case .rounded: return .rounded
        case .standard: return .default
        case .serif: return .serif
        case .monospaced: return .monospaced
        }
    }
}

/// A complete set of semantic colors for one theme + one appearance.
/// This is the single source of truth for app-owned UI colors.
struct MokoThemeColors {
    // Backgrounds
    let screenBackground: Color
    let primaryBackground: Color
    let secondaryBackground: Color
    let cardBackground: Color
    let elevatedCardBackground: Color
    let modalBackground: Color
    let sheetBackground: Color
    let navigationBackground: Color
    let tabBarBackground: Color

    // Typography
    let primaryText: Color
    let secondaryText: Color
    let tertiaryText: Color
    let disabledText: Color
    let inverseText: Color
    let headingText: Color
    let buttonText: Color
    let captionText: Color

    // Interactive elements
    let primaryButton: Color
    let primaryButtonText: Color
    let secondaryButton: Color
    let secondaryButtonText: Color
    let destructiveButton: Color
    let disabledButton: Color
    let selectedControl: Color
    let unselectedControl: Color
    let focusColor: Color
    // Special accent for important CTA buttons and emphasis text (changes per theme).
    let ctaAccent: Color
    let ctaAccentText: Color

    // Cards and borders
    let cardSurface: Color
    let cardBorder: Color
    let cardShadow: Color
    let cardGlow: Color
    let divider: Color
    let separator: Color

    // Data visualization
    let chartPrimary: Color
    let chartSecondary: Color
    let chartTertiary: Color
    let chartQuaternary: Color
    let chartGrid: Color
    let chartLabel: Color
    let chartPositive: Color
    let chartNegative: Color

    // Status colors
    let success: Color
    let warning: Color
    let error: Color
    let information: Color

    // MOKO-specific colors
    let mokoMascotBackground: Color
    let mokoMascotAccent: Color
    let missionAccent: Color
    let questAccent: Color
    let growthAccent: Color
    let relaxAccent: Color
    let debriefAccent: Color
    let profileAccent: Color

    // Legacy/aux tokens kept for compatibility with existing V2 integrations
    let inputBackground: Color
    let placeholder: Color
    let icon: Color
    let selectedTab: Color
    let unselectedTab: Color
    let glow: Color
    let loadingBackground: Color
    let completionBackground: Color

    var backgroundGradient: LinearGradient {
        LinearGradient(colors: [screenBackground, secondaryBackground], startPoint: .top, endPoint: .bottom)
    }

    // Backward-compatible aliases
    var backgroundTop: Color { screenBackground }
    var backgroundBottom: Color { secondaryBackground }
    var surface: Color { cardSurface }
    var elevatedSurface: Color { elevatedCardBackground }
    var card: Color { cardSurface }
    var primary: Color { primaryButton }
    var secondary: Color { secondaryButtonText }
    var accent: Color { missionAccent }
    var textPrimary: Color { primaryText }
    var textSecondary: Color { secondaryText }
    var textOnPrimary: Color { primaryButtonText }
    var border: Color { cardBorder }
    var tabBar: Color { tabBarBackground }
    var navBar: Color { navigationBackground }
    var chart1: Color { chartPrimary }
    var chart2: Color { chartSecondary }
    var chart3: Color { chartTertiary }
    var chart4: Color { chartQuaternary }
    var questCard: Color { cardSurface }
    var shadow: Color { cardShadow }
}

/// The resolved theme: palette + appearance + semantic colors.
struct MokoResolvedTheme {
    let id: MokoThemeID
    let appearance: MokoAppearanceMode
    let isDark: Bool
    let colors: MokoThemeColors

    var preferredColorScheme: ColorScheme? { appearance.preferredColorScheme }
}

private struct MokoResolvedThemeKey: EnvironmentKey {
    static let defaultValue = MokoResolvedTheme(
        id: .default,
        appearance: .system,
        isDark: false,
        colors: MokoThemePalette.colors(for: .default, dark: false)
    )
}

extension EnvironmentValues {
    var mokoTheme: MokoResolvedTheme {
        get { self[MokoResolvedThemeKey.self] }
        set { self[MokoResolvedThemeKey.self] = newValue }
    }
}


// MARK: - Legacy compatibility (mapped to the active MOKO theme)


/// Backwards-compatible tokens used across existing screens.
/// Values are mapped to the active theme where possible so theme switching applies app-wide.
enum MokoTheme {
    @MainActor private static var c: MokoThemeColors { MokoThemeManager.shared.current.colors }

    // Core brand-ish colors mapped to semantic tokens
    static var forestGreen: Color { c.primaryButton }
    static var limeBackground: Color { c.screenBackground }
    static var limeSelected: Color { c.selectedControl.opacity(0.35) }
    static var titleBrown: Color { c.primaryText }
    static var bodyBrown: Color { c.secondaryText }

    static let white = Color.white
    static var warmNeutral: Color { c.elevatedCardBackground }
    static var dividerGray: Color { c.divider }

    static var primaryText: Color { c.primaryText }
    static var background: Color { c.screenBackground }
    static var cardBackground: Color { c.cardSurface }
    static var textPrimary: Color { c.primaryText }
    static var textSecondary: Color { c.secondaryText }
    static var textTertiary: Color { c.tertiaryText }
    static var borderLight: Color { c.cardBorder }

    // Haptic feedback helpers (kept for legacy call sites).
    static func playFeedback(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }

    static func playNotificationFeedback(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(type)
    }
}



// ==========================================================================
// MARK: - From MokoThemePalette
// ==========================================================================


/// Centralized MOKO theme palettes.
///
/// MOKO theme IDs (unchanged): Default, Lavender, Ocean, Blossom, Midnight, Batman.
/// daisyUI 5 is used as a semantic color-role reference only (no runtime dependency).
/// Source: https://colorvio.com/daisyui-colors (extracted semantic hex values).
///
/// daisyUI reference pairs mapped to MOKO identities:
/// - Default: preserved as original MOKO palette (not changed).
/// - Lavender: cupcake (light) + dracula (dark) — violet adaptation.
/// - Ocean: nord (light) + dim (dark).
/// - Blossom: winter (light) + night (dark).
/// - Midnight: corporate (light) + business (dark) — deep indigo adaptation.
/// - Batman: emerald (light) + forest (dark) references for neutrals/status only — Batman identity preserved.
/// MOKO overrides: Light cards are always pure white (#FFFFFF); Dark cards are raised dark surfaces.
/// Quest/mission accents remain semantic and readable (purple/teal/blue per theme identity), separate from Profile where applicable.
enum MokoThemePalette {

    static func colors(for theme: MokoThemeID, dark: Bool) -> MokoThemeColors {
        dark ? darkColors(for: theme) : lightColors(for: theme)
    }

    // MARK: - Light

    static func lightColors(for theme: MokoThemeID) -> MokoThemeColors {
        switch theme {
        case .default:
            // Default light: gradient from green to white, white cards, themed accents.
            return MokoThemeColors(
                screenBackground: Color(hex: 0xCBE6D3),
                primaryBackground: Color(hex: 0xCBE6D3),
                secondaryBackground: Color(hex: 0xFFFFFF),
                cardBackground: Color(hex: 0xFFFFFF),
                elevatedCardBackground: Color(hex: 0xFFFFFF),
                modalBackground: Color(hex: 0xFFFFFF),
                sheetBackground: Color(hex: 0xFFFFFF),
                navigationBackground: Color(hex: 0xCBE6D3),
                tabBarBackground: Color(hex: 0xFFFFFF),
                primaryText: Color(hex: 0x1E2D23),
                secondaryText: Color(hex: 0x5E6D63),
                tertiaryText: Color(hex: 0x4A5A50),
                disabledText: Color(hex: 0x8A9A90),
                inverseText: .white,
                headingText: Color(hex: 0x1E2D23),
                buttonText: .white,
                captionText: Color(hex: 0x5E6D63),
                primaryButton: Color(hex: 0x2F6E4A),
                primaryButtonText: .white,
                secondaryButton: Color(hex: 0xE8F5EB),
                secondaryButtonText: Color(hex: 0x2F6E4A),
                destructiveButton: Color(hex: 0xB9583F),
                disabledButton: Color(hex: 0xE8F5EB),
                selectedControl: Color(hex: 0x2F6E4A),
                unselectedControl: Color(hex: 0x5E6D63),
                focusColor: Color(hex: 0x2F6E4A),
                ctaAccent: Color(hex: 0x2F6E4A),
                ctaAccentText: .white,
                cardSurface: Color(hex: 0xFFFFFF),
                cardBorder: Color(hex: 0xD7E6DB),
                cardShadow: Color(hex: 0x1E2D23),
                cardGlow: Color(hex: 0x2F6E4A),
                divider: Color(hex: 0xDCE8DF),
                separator: Color(hex: 0xD7E6DB),
                chartPrimary: Color(hex: 0x2F6E4A),
                chartSecondary: Color(hex: 0x5F7E68),
                chartTertiary: Color(hex: 0xE3A72F),
                chartQuaternary: Color(hex: 0x3B9A8C),
                chartGrid: Color(hex: 0xD7E6DB),
                chartLabel: Color(hex: 0x5E6D63),
                chartPositive: Color(hex: 0x3D8B5A),
                chartNegative: Color(hex: 0xB9583F),
                success: Color(hex: 0x3D8B5A),
                warning: Color(hex: 0xD97706),
                error: Color(hex: 0xB9583F),
                information: Color(hex: 0x2F6E4A),
                mokoMascotBackground: Color(hex: 0xE8F5EB),
                mokoMascotAccent: Color(hex: 0x2F6E4A),
                missionAccent: Color(hex: 0xE3A72F),
                questAccent: Color(hex: 0x2F6E4A),
                growthAccent: Color(hex: 0x5F7E68),
                relaxAccent: Color(hex: 0x3B9A8C),
                debriefAccent: Color(hex: 0x3D8B5A),
                profileAccent: Color(hex: 0x2F6E4A),
                inputBackground: Color(hex: 0xF4FAF6),
                placeholder: Color(hex: 0x7A8A80),
                icon: Color(hex: 0x2F6E4A),
                selectedTab: Color(hex: 0x2F6E4A),
                unselectedTab: Color(hex: 0x5E6D63),
                glow: Color(hex: 0x2F6E4A),
                loadingBackground: Color(hex: 0xCBE6D3),
                completionBackground: Color(hex: 0xFFFFFF)
            )
        case .lavender:
            // daisyUI ref: cupcake (light) + dracula (dark) semantic roles, rendered as calm violet.
            return make(
                screenBackground: 0xFAF7F5, primaryBackground: 0xFAF7F5, secondaryBackground: 0xEFEAE6,
                cardBackground: 0xFFFFFF, elevatedCardBackground: 0xFFFFFF, modalBackground: 0xFFFFFF, sheetBackground: 0xFFFFFF,
                navigationBackground: 0xFAF7F5, tabBarBackground: 0xFFFFFF,
                primaryText: 0x291334, secondaryText: 0x5E5873, tertiaryText: 0x8E88A3, disabledText: 0xAEA8BF, inverseText: 0xFFFFFF,
                headingText: 0x291334, buttonText: 0xFFFFFF, captionText: 0x5E5873,
                primaryButton: 0x7C3AED, primaryButtonText: 0xFFFFFF, secondaryButton: 0xEFEAE6, secondaryButtonText: 0x7C3AED,
                destructiveButton: 0xFF5555, disabledButton: 0xE7E2DF, selectedControl: 0x7C3AED, unselectedControl: 0x8E88A3, focusColor: 0xBD93F9,
                ctaAccent: 0x7C3AED, ctaAccentText: 0xFFFFFF,
                cardSurface: 0xFFFFFF, cardBorder: 0xE7E2DF, cardShadow: 0x291334, cardGlow: 0xBD93F9, divider: 0xEFEAE6, separator: 0xE7E2DF,
                chartPrimary: 0x7C3AED, chartSecondary: 0xBD93F9, chartTertiary: 0xFF79C6, chartQuaternary: 0x6272A4, chartGrid: 0xE7E2DF, chartLabel: 0x5E5873, chartPositive: 0x00BA7B, chartNegative: 0xFF5555,
                success: 0x00BA7B, warning: 0xEEAF00, error: 0xFF5555, information: 0x00A4F2,
                mokoMascotBackground: 0xEFEAE6, mokoMascotAccent: 0x7C3AED, missionAccent: 0xBD93F9, questAccent: 0x7C3AED, growthAccent: 0xBD93F9, relaxAccent: 0x6272A4, debriefAccent: 0x7C3AED, profileAccent: 0x7C3AED,
                inputBackground: 0xFAF7F5, placeholder: 0x8E88A3, icon: 0x7C3AED, selectedTab: 0x7C3AED, unselectedTab: 0x8E88A3, glow: 0xBD93F9,
                loadingBackground: 0xFAF7F5, completionBackground: 0xFFFFFF, dark: false
            )

        case .ocean:
            // daisyUI ref: nord (light). base-100 #ECEFF4, base-200 #E5E9F0, base-300 #D8DEE9, base-content #2E3440,
            // primary #5E81AC, secondary #81A1C1, accent #88C0D0, info #B48EAD, success #A3BE8D, warning #EBCB8B, error #BF616A.
            return make(
                screenBackground: 0xECEFF4, primaryBackground: 0xECEFF4, secondaryBackground: 0xE5E9F0,
                cardBackground: 0xFFFFFF, elevatedCardBackground: 0xFFFFFF, modalBackground: 0xFFFFFF, sheetBackground: 0xFFFFFF,
                navigationBackground: 0xECEFF4, tabBarBackground: 0xFFFFFF,
                primaryText: 0x2E3440, secondaryText: 0x4C566A, tertiaryText: 0x7B88A1, disabledText: 0xA3ABB8, inverseText: 0xECEFF4,
                headingText: 0x2E3440, buttonText: 0xECEFF4, captionText: 0x4C566A,
                primaryButton: 0x5E81AC, primaryButtonText: 0xECEFF4, secondaryButton: 0xE5E9F0, secondaryButtonText: 0x5E81AC,
                destructiveButton: 0xBF616A, disabledButton: 0xD8DEE9, selectedControl: 0x5E81AC, unselectedControl: 0x4C566A, focusColor: 0x88C0D0,
                ctaAccent: 0x5E81AC, ctaAccentText: 0xECEFF4,
                cardSurface: 0xFFFFFF, cardBorder: 0xD8DEE9, cardShadow: 0x2E3440, cardGlow: 0x88C0D0, divider: 0xE5E9F0, separator: 0xD8DEE9,
                chartPrimary: 0x5E81AC, chartSecondary: 0x88C0D0, chartTertiary: 0x81A1C1, chartQuaternary: 0xB48EAD, chartGrid: 0xD8DEE9, chartLabel: 0x4C566A, chartPositive: 0xA3BE8D, chartNegative: 0xBF616A,
                success: 0xA3BE8D, warning: 0xEBCB8B, error: 0xBF616A, information: 0xB48EAD,
                mokoMascotBackground: 0xE5E9F0, mokoMascotAccent: 0x5E81AC, missionAccent: 0x88C0D0, questAccent: 0x5E81AC, growthAccent: 0xA3BE8D, relaxAccent: 0x81A1C1, debriefAccent: 0x5E81AC, profileAccent: 0x5E81AC,
                inputBackground: 0xF5F7FA, placeholder: 0x7B88A1, icon: 0x5E81AC, selectedTab: 0x5E81AC, unselectedTab: 0x4C566A, glow: 0x88C0D0,
                loadingBackground: 0xECEFF4, completionBackground: 0xFFFFFF, dark: false
            )

        case .blossom:
            // daisyUI ref: winter (light). base-100 #FFFFFF, base-200 #F2F7FE, base-300 #E3E9F4, primary #0069FF,
            // secondary #463AA2, accent #C148AC, info #94E7FB, success #81CFD1, warning #EFD7BC, error #E58B8B.
            // Adapted to soft rose/blossom identity while keeping semantic contrast.
            return make(
                screenBackground: 0xFFF5F7, primaryBackground: 0xFFF5F7, secondaryBackground: 0xF2F7FE,
                cardBackground: 0xFFFFFF, elevatedCardBackground: 0xFFFFFF, modalBackground: 0xFFFFFF, sheetBackground: 0xFFFFFF,
                navigationBackground: 0xFFF5F7, tabBarBackground: 0xFFFFFF,
                primaryText: 0x021431, secondaryText: 0x463AA2, tertiaryText: 0x7A6FB3, disabledText: 0xA9A3C8, inverseText: 0xFFFFFF,
                headingText: 0x021431, buttonText: 0xFFFFFF, captionText: 0x463AA2,
                primaryButton: 0xC148AC, primaryButtonText: 0xFFFFFF, secondaryButton: 0xF2F7FE, secondaryButtonText: 0x463AA2,
                destructiveButton: 0xE58B8B, disabledButton: 0xE3E9F4, selectedControl: 0xC148AC, unselectedControl: 0x463AA2, focusColor: 0x0069FF,
                ctaAccent: 0xC148AC, ctaAccentText: 0xFFFFFF,
                cardSurface: 0xFFFFFF, cardBorder: 0xE3E9F4, cardShadow: 0x021431, cardGlow: 0xC148AC, divider: 0xF2F7FE, separator: 0xE3E9F4,
                chartPrimary: 0xC148AC, chartSecondary: 0x0069FF, chartTertiary: 0x463AA2, chartQuaternary: 0x81CFD1, chartGrid: 0xE3E9F4, chartLabel: 0x463AA2, chartPositive: 0x81CFD1, chartNegative: 0xE58B8B,
                success: 0x81CFD1, warning: 0xEFD7BC, error: 0xE58B8B, information: 0x0069FF,
                mokoMascotBackground: 0xF2F7FE, mokoMascotAccent: 0xC148AC, missionAccent: 0x0069FF, questAccent: 0xC148AC, growthAccent: 0x81CFD1, relaxAccent: 0x463AA2, debriefAccent: 0xC148AC, profileAccent: 0xC148AC,
                inputBackground: 0xF7FAFF, placeholder: 0x7A6FB3, icon: 0xC148AC, selectedTab: 0xC148AC, unselectedTab: 0x463AA2, glow: 0xC148AC,
                loadingBackground: 0xFFF5F7, completionBackground: 0xFFFFFF, dark: false
            )

        case .midnight:
            // daisyUI ref: corporate (light). base-100 #FFFFFF, base-200 #E8E8E8, base-300 #D1D1D1, primary #0082CE,
            // secondary #61738D, accent #009689, info #0090B5, success #00A43B, warning #FDC700, error #FF6266.
            // Adapted to deep indigo "midnight" identity in light mode.
            return make(
                screenBackground: 0xF4F6FB, primaryBackground: 0xF4F6FB, secondaryBackground: 0xE8E8E8,
                cardBackground: 0xFFFFFF, elevatedCardBackground: 0xFFFFFF, modalBackground: 0xFFFFFF, sheetBackground: 0xFFFFFF,
                navigationBackground: 0xF4F6FB, tabBarBackground: 0xFFFFFF,
                primaryText: 0x18181B, secondaryText: 0x61738D, tertiaryText: 0x8590AD, disabledText: 0xA8B0C7, inverseText: 0xFFFFFF,
                headingText: 0x18181B, buttonText: 0xFFFFFF, captionText: 0x61738D,
                primaryButton: 0x3949AB, primaryButtonText: 0xFFFFFF, secondaryButton: 0xE8E8E8, secondaryButtonText: 0x3949AB,
                destructiveButton: 0xFF6266, disabledButton: 0xD1D1D1, selectedControl: 0x3949AB, unselectedControl: 0x61738D, focusColor: 0x0082CE,
                ctaAccent: 0x3949AB, ctaAccentText: 0xFFFFFF,
                cardSurface: 0xFFFFFF, cardBorder: 0xD1D1D1, cardShadow: 0x18181B, cardGlow: 0x0082CE, divider: 0xE8E8E8, separator: 0xD1D1D1,
                chartPrimary: 0x3949AB, chartSecondary: 0x0082CE, chartTertiary: 0x009689, chartQuaternary: 0x61738D, chartGrid: 0xD1D1D1, chartLabel: 0x61738D, chartPositive: 0x00A43B, chartNegative: 0xFF6266,
                success: 0x00A43B, warning: 0xFDC700, error: 0xFF6266, information: 0x0090B5,
                mokoMascotBackground: 0xE8E8E8, mokoMascotAccent: 0x3949AB, missionAccent: 0x0082CE, questAccent: 0x3949AB, growthAccent: 0x009689, relaxAccent: 0x61738D, debriefAccent: 0x3949AB, profileAccent: 0x3949AB,
                inputBackground: 0xF7F8FC, placeholder: 0x8590AD, icon: 0x3949AB, selectedTab: 0x3949AB, unselectedTab: 0x61738D, glow: 0x0082CE,
                loadingBackground: 0xF4F6FB, completionBackground: 0xFFFFFF, dark: false
            )

        case .batman:
            // Batman identity preserved (existing approved palette), not replaced by daisyUI.
            // daisyUI emerald referenced only conceptually for light-neutral balance; cards remain white.
            return make(
                screenBackground: 0xE6DDD6, primaryBackground: 0xE6DDD6, secondaryBackground: 0xF2ECE6,
                cardBackground: 0xFFFFFF, elevatedCardBackground: 0xFFFFFF, modalBackground: 0xFFFFFF, sheetBackground: 0xFFFFFF,
                navigationBackground: 0xE6DDD6, tabBarBackground: 0xFFFFFF,
                primaryText: 0x1C1713, secondaryText: 0x4A4138, tertiaryText: 0x6E6358, disabledText: 0x9A8F84, inverseText: 0xF2F2F2,
                headingText: 0x14110E, buttonText: 0xFFFFFF, captionText: 0x4A4138,
                primaryButton: 0x2D69E0, primaryButtonText: 0xFFFFFF, secondaryButton: 0xE7DED4, secondaryButtonText: 0x008F8A,
                destructiveButton: 0xEC6746, disabledButton: 0xD8CFC6, selectedControl: 0x008F8A, unselectedControl: 0x6E6358, focusColor: 0x00A39E,
                ctaAccent: 0x008F8A, ctaAccentText: 0xFFFFFF,
                cardSurface: 0xFFFFFF, cardBorder: 0xD2C6BC, cardShadow: 0x1C1713, cardGlow: 0x00A39E, divider: 0xD8CDC3, separator: 0xD2C6BC,
                chartPrimary: 0x008F8A, chartSecondary: 0x2D69E0, chartTertiary: 0xEC6746, chartQuaternary: 0x4A4138, chartGrid: 0xD8CDC3, chartLabel: 0x4A4138, chartPositive: 0x008F8A, chartNegative: 0xEC6746,
                success: 0x00A96E, warning: 0xFFBE00, error: 0xEC6746, information: 0x2D69E0,
                mokoMascotBackground: 0xE9E1D8, mokoMascotAccent: 0x008F8A, missionAccent: 0x00A39E, questAccent: 0x2D69E0, growthAccent: 0x008F8A, relaxAccent: 0x6E6358, debriefAccent: 0xEC6746, profileAccent: 0x008F8A,
                inputBackground: 0xF5F5F5, placeholder: 0x7A6F64, icon: 0x1C1713, selectedTab: 0x008F8A, unselectedTab: 0x6E6358, glow: 0x00A39E,
                loadingBackground: 0xE6DDD6, completionBackground: 0xFFFFFF, dark: false
            )
        }
    }

    // MARK: - Dark

    static func darkColors(for theme: MokoThemeID) -> MokoThemeColors {
        switch theme {
        case .default:
            // Dark counterpart for Default palette (deep greens, readable surfaces).
            return MokoThemeColors(
                screenBackground: Color(hex: 0x121A15),
                primaryBackground: Color(hex: 0x121A15),
                secondaryBackground: Color(hex: 0x1C2A21),
                cardBackground: Color(hex: 0x1E2A22),
                elevatedCardBackground: Color(hex: 0x243228),
                modalBackground: Color(hex: 0x1E2A22),
                sheetBackground: Color(hex: 0x18221B),
                navigationBackground: Color(hex: 0x121A15),
                tabBarBackground: Color(hex: 0x18221B),
                primaryText: Color(hex: 0xEAF4EE),
                secondaryText: Color(hex: 0xB9C8BE),
                tertiaryText: Color(hex: 0x93A79A),
                disabledText: Color(hex: 0x6E8074),
                inverseText: Color(hex: 0x121A15),
                headingText: Color(hex: 0xF4FBF7),
                buttonText: Color(hex: 0x0F1712),
                captionText: Color(hex: 0xB9C8BE),
                primaryButton: Color(hex: 0x5FAF7A),
                primaryButtonText: Color(hex: 0x0F1712),
                secondaryButton: Color(hex: 0x243228),
                secondaryButtonText: Color(hex: 0x8FD1A6),
                destructiveButton: Color(hex: 0xD07A5E),
                disabledButton: Color(hex: 0x2A3830),
                selectedControl: Color(hex: 0x5FAF7A),
                unselectedControl: Color(hex: 0x7F9486),
                focusColor: Color(hex: 0x5FAF7A),
                ctaAccent: Color(hex: 0x3B9A8C),
                ctaAccentText: Color(hex: 0x0F1712),
                cardSurface: Color(hex: 0x1E2A22),
                cardBorder: Color(hex: 0x2D3C33),
                cardShadow: .black,
                cardGlow: Color(hex: 0x5FAF7A),
                divider: Color(hex: 0x2A3830),
                separator: Color(hex: 0x2D3C33),
                chartPrimary: Color(hex: 0x5FAF7A),
                chartSecondary: Color(hex: 0x3B9A8C),
                chartTertiary: Color(hex: 0xE3A72F),
                chartQuaternary: Color(hex: 0x8FD1A6),
                chartGrid: Color(hex: 0x2D3C33),
                chartLabel: Color(hex: 0xB9C8BE),
                chartPositive: Color(hex: 0x5FAF7A),
                chartNegative: Color(hex: 0xD07A5E),
                success: Color(hex: 0x5FAF7A),
                warning: Color(hex: 0xE3A72F),
                error: Color(hex: 0xD07A5E),
                information: Color(hex: 0x3B9A8C),
                mokoMascotBackground: Color(hex: 0x223027),
                mokoMascotAccent: Color(hex: 0x5FAF7A),
                missionAccent: Color(hex: 0xE3A72F),
                questAccent: Color(hex: 0x5FAF7A),
                growthAccent: Color(hex: 0x3B9A8C),
                relaxAccent: Color(hex: 0x8FD1A6),
                debriefAccent: Color(hex: 0x5FAF7A),
                profileAccent: Color(hex: 0x3B9A8C),
                inputBackground: Color(hex: 0x223027),
                placeholder: Color(hex: 0x7F9486),
                icon: Color(hex: 0x8FD1A6),
                selectedTab: Color(hex: 0x5FAF7A),
                unselectedTab: Color(hex: 0x7F9486),
                glow: Color(hex: 0x5FAF7A),
                loadingBackground: Color(hex: 0x121A15),
                completionBackground: Color(hex: 0x18221B)
            )
        case .lavender:
            // daisyUI ref: dracula (dark).
            return make(
                screenBackground: 0x1F202A, primaryBackground: 0x1F202A, secondaryBackground: 0x232530,
                cardBackground: 0x282A36, elevatedCardBackground: 0x303241, modalBackground: 0x282A36, sheetBackground: 0x232530,
                navigationBackground: 0x1F202A, tabBarBackground: 0x232530,
                primaryText: 0xF8F8F2, secondaryText: 0xC9CAD3, tertiaryText: 0x9AA0B4, disabledText: 0x6E748A, inverseText: 0x282A36,
                headingText: 0xF8F8F2, buttonText: 0x282A36, captionText: 0xC9CAD3,
                primaryButton: 0xBD93F9, primaryButtonText: 0x282A36, secondaryButton: 0x303241, secondaryButtonText: 0xFF79C6,
                destructiveButton: 0xFF5555, disabledButton: 0x343746, selectedControl: 0xBD93F9, unselectedControl: 0x9AA0B4, focusColor: 0x8BE9FD,
                ctaAccent: 0xBD93F9, ctaAccentText: 0x282A36,
                cardSurface: 0x282A36, cardBorder: 0x414558, cardShadow: 0x000000, cardGlow: 0xBD93F9, divider: 0x343746, separator: 0x414558,
                chartPrimary: 0xBD93F9, chartSecondary: 0xFF79C6, chartTertiary: 0xFFB86C, chartQuaternary: 0x8BE9FD, chartGrid: 0x414558, chartLabel: 0xC9CAD3, chartPositive: 0x51FA7B, chartNegative: 0xFF5555,
                success: 0x51FA7B, warning: 0xF1FA8C, error: 0xFF5555, information: 0x8BE9FD,
                mokoMascotBackground: 0x303241, mokoMascotAccent: 0xBD93F9, missionAccent: 0xFF79C6, questAccent: 0xBD93F9, growthAccent: 0x51FA7B, relaxAccent: 0x8BE9FD, debriefAccent: 0xBD93F9, profileAccent: 0xBD93F9,
                inputBackground: 0x303241, placeholder: 0x9AA0B4, icon: 0xF8F8F2, selectedTab: 0xBD93F9, unselectedTab: 0x9AA0B4, glow: 0xBD93F9,
                loadingBackground: 0x1F202A, completionBackground: 0x232530, dark: true
            )

        case .ocean:
            // daisyUI ref: dim (dark). base-100 #2A303C, base-200 #242933, base-300 #20252E, base-content #B5BFD9,
            // primary #9FE88D, secondary #FF7D5D, accent #C792E9, info #28EBFF, success #62EFBD, warning #EFD057, error #FFAE9B.
            // Adapted to ocean blues/teals with dim surfaces.
            return make(
                screenBackground: 0x20252E, primaryBackground: 0x20252E, secondaryBackground: 0x242933,
                cardBackground: 0x2A303C, elevatedCardBackground: 0x313846, modalBackground: 0x2A303C, sheetBackground: 0x242933,
                navigationBackground: 0x20252E, tabBarBackground: 0x242933,
                primaryText: 0xE8EEF9, secondaryText: 0xB5BFD9, tertiaryText: 0x8F9AB8, disabledText: 0x6B758F, inverseText: 0x20252E,
                headingText: 0xF4F7FF, buttonText: 0x20252E, captionText: 0xB5BFD9,
                primaryButton: 0x28EBFF, primaryButtonText: 0x20252E, secondaryButton: 0x313846, secondaryButtonText: 0x62EFBD,
                destructiveButton: 0xFFAE9B, disabledButton: 0x343B4A, selectedControl: 0x28EBFF, unselectedControl: 0x8F9AB8, focusColor: 0x28EBFF,
                ctaAccent: 0x28EBFF, ctaAccentText: 0x20252E,
                cardSurface: 0x2A303C, cardBorder: 0x3A4252, cardShadow: 0x000000, cardGlow: 0x28EBFF, divider: 0x343B4A, separator: 0x3A4252,
                chartPrimary: 0x28EBFF, chartSecondary: 0x62EFBD, chartTertiary: 0x9FE88D, chartQuaternary: 0xC792E9, chartGrid: 0x3A4252, chartLabel: 0xB5BFD9, chartPositive: 0x62EFBD, chartNegative: 0xFFAE9B,
                success: 0x62EFBD, warning: 0xEFD057, error: 0xFFAE9B, information: 0x28EBFF,
                mokoMascotBackground: 0x313846, mokoMascotAccent: 0x28EBFF, missionAccent: 0x62EFBD, questAccent: 0x28EBFF, growthAccent: 0x62EFBD, relaxAccent: 0x9FE88D, debriefAccent: 0x28EBFF, profileAccent: 0x28EBFF,
                inputBackground: 0x313846, placeholder: 0x8F9AB8, icon: 0xE8EEF9, selectedTab: 0x28EBFF, unselectedTab: 0x8F9AB8, glow: 0x28EBFF,
                loadingBackground: 0x20252E, completionBackground: 0x242933, dark: true
            )

        case .blossom:
            // daisyUI ref: night (dark). base-100 #0F172A, base-200 #0C1425, base-300 #0A1120, primary #3ABDF7,
            // secondary #818CF8, accent #F471B5, info #0CA5E9, success #2FD4BF, warning #F4BF51, error #FB7085.
            // Adapted to blossom rose on night surfaces.
            return make(
                screenBackground: 0x0A1120, primaryBackground: 0x0A1120, secondaryBackground: 0x0C1425,
                cardBackground: 0x0F172A, elevatedCardBackground: 0x162033, modalBackground: 0x0F172A, sheetBackground: 0x0C1425,
                navigationBackground: 0x0A1120, tabBarBackground: 0x0C1425,
                primaryText: 0xEAF2FF, secondaryText: 0xB8C4D9, tertiaryText: 0x8B97B0, disabledText: 0x667289, inverseText: 0x0A1120,
                headingText: 0xF5FAFF, buttonText: 0x0A1120, captionText: 0xB8C4D9,
                primaryButton: 0xF471B5, primaryButtonText: 0x0A1120, secondaryButton: 0x162033, secondaryButtonText: 0x818CF8,
                destructiveButton: 0xFB7085, disabledButton: 0x1C2740, selectedControl: 0xF471B5, unselectedControl: 0x8B97B0, focusColor: 0x3ABDF7,
                ctaAccent: 0xF471B5, ctaAccentText: 0x0A1120,
                cardSurface: 0x0F172A, cardBorder: 0x24324A, cardShadow: 0x000000, cardGlow: 0xF471B5, divider: 0x1C2740, separator: 0x24324A,
                chartPrimary: 0xF471B5, chartSecondary: 0x818CF8, chartTertiary: 0x3ABDF7, chartQuaternary: 0x2FD4BF, chartGrid: 0x24324A, chartLabel: 0xB8C4D9, chartPositive: 0x2FD4BF, chartNegative: 0xFB7085,
                success: 0x2FD4BF, warning: 0xF4BF51, error: 0xFB7085, information: 0x0CA5E9,
                mokoMascotBackground: 0x162033, mokoMascotAccent: 0xF471B5, missionAccent: 0x3ABDF7, questAccent: 0xF471B5, growthAccent: 0x2FD4BF, relaxAccent: 0x818CF8, debriefAccent: 0xF471B5, profileAccent: 0xF471B5,
                inputBackground: 0x162033, placeholder: 0x8B97B0, icon: 0xEAF2FF, selectedTab: 0xF471B5, unselectedTab: 0x8B97B0, glow: 0xF471B5,
                loadingBackground: 0x0A1120, completionBackground: 0x0C1425, dark: true
            )

        case .midnight:
            // daisyUI ref: business (dark). base-100 #202020, base-200 #1C1C1C, base-300 #181818, primary #1C4E80,
            // secondary #7C909A, accent #EA6947, info #0291D5, success #6BB187, warning #DBAE5A, error #AC3E31.
            // Adapted to midnight indigo with business neutrals.
            return make(
                screenBackground: 0x181818, primaryBackground: 0x181818, secondaryBackground: 0x1C1C1C,
                cardBackground: 0x202020, elevatedCardBackground: 0x262626, modalBackground: 0x202020, sheetBackground: 0x1C1C1C,
                navigationBackground: 0x181818, tabBarBackground: 0x1C1C1C,
                primaryText: 0xE6EAF0, secondaryText: 0xA7B4BD, tertiaryText: 0x87939C, disabledText: 0x626D75, inverseText: 0x181818,
                headingText: 0xF5F7FA, buttonText: 0xFFFFFF, captionText: 0xA7B4BD,
                primaryButton: 0x4C7DFF, primaryButtonText: 0x0E1118, secondaryButton: 0x262626, secondaryButtonText: 0x0291D5,
                destructiveButton: 0xAC3E31, disabledButton: 0x2C2C2C, selectedControl: 0x4C7DFF, unselectedControl: 0x7C909A, focusColor: 0x0291D5,
                ctaAccent: 0x4C7DFF, ctaAccentText: 0x0E1118,
                cardSurface: 0x202020, cardBorder: 0x333333, cardShadow: 0x000000, cardGlow: 0x0291D5, divider: 0x2C2C2C, separator: 0x333333,
                chartPrimary: 0x4C7DFF, chartSecondary: 0x0291D5, chartTertiary: 0x6BB187, chartQuaternary: 0xEA6947, chartGrid: 0x333333, chartLabel: 0xA7B4BD, chartPositive: 0x6BB187, chartNegative: 0xAC3E31,
                success: 0x6BB187, warning: 0xDBAE5A, error: 0xAC3E31, information: 0x0291D5,
                mokoMascotBackground: 0x262626, mokoMascotAccent: 0x4C7DFF, missionAccent: 0x0291D5, questAccent: 0x4C7DFF, growthAccent: 0x6BB187, relaxAccent: 0x7C909A, debriefAccent: 0x4C7DFF, profileAccent: 0x4C7DFF,
                inputBackground: 0x262626, placeholder: 0x87939C, icon: 0xE6EAF0, selectedTab: 0x4C7DFF, unselectedTab: 0x87939C, glow: 0x0291D5,
                loadingBackground: 0x181818, completionBackground: 0x1C1C1C, dark: true
            )

        case .batman:
            // Batman identity preserved (existing approved palette). daisyUI forest dark neutrals referenced only for contrast;
            // cards remain raised dark surfaces (not white).
            return make(
                screenBackground: 0x0D0D0D, primaryBackground: 0x0D0D0D, secondaryBackground: 0x161212,
                cardBackground: 0x1B1717, elevatedCardBackground: 0x222222, modalBackground: 0x1B1717, sheetBackground: 0x121212,
                navigationBackground: 0x0D0D0D, tabBarBackground: 0x121212,
                primaryText: 0xF5F5F5, secondaryText: 0xC4C4C4, tertiaryText: 0x999999, disabledText: 0x6B6B6B, inverseText: 0x0D0D0D,
                headingText: 0xF5F5F5, buttonText: 0xFFFFFF, captionText: 0xC4C4C4,
                primaryButton: 0x2D69E0, primaryButtonText: 0xFFFFFF, secondaryButton: 0x222222, secondaryButtonText: 0x00CEC8,
                destructiveButton: 0xEC6746, disabledButton: 0x333333, selectedControl: 0x00CEC8, unselectedControl: 0x7A7A7A, focusColor: 0x00CEC8,
                ctaAccent: 0x00CEC8, ctaAccentText: 0x0D0D0D,
                cardSurface: 0x1B1717, cardBorder: 0x383838, cardShadow: 0x000000, cardGlow: 0x00CEC8, divider: 0x2E2E2E, separator: 0x383838,
                chartPrimary: 0x00CEC8, chartSecondary: 0x2D69E0, chartTertiary: 0xEC6746, chartQuaternary: 0x1FB854, chartGrid: 0x383838, chartLabel: 0xC4C4C4, chartPositive: 0x1FB854, chartNegative: 0xEC6746,
                success: 0x00A96E, warning: 0xFFBE00, error: 0xEC6746, information: 0x2D69E0,
                mokoMascotBackground: 0x222222, mokoMascotAccent: 0x00CEC8, missionAccent: 0x00CEC8, questAccent: 0x2D69E0, growthAccent: 0x00CEC8, relaxAccent: 0x7A7A7A, debriefAccent: 0xEC6746, profileAccent: 0x00CEC8,
                inputBackground: 0x222222, placeholder: 0x999999, icon: 0xF5F5F5, selectedTab: 0x00CEC8, unselectedTab: 0x7A7A7A, glow: 0x00CEC8,
                loadingBackground: 0x0D0D0D, completionBackground: 0x121212, dark: true
            )
        }
    }

    private static func make(
        screenBackground: UInt32, primaryBackground: UInt32, secondaryBackground: UInt32,
        cardBackground: UInt32, elevatedCardBackground: UInt32, modalBackground: UInt32, sheetBackground: UInt32,
        navigationBackground: UInt32, tabBarBackground: UInt32,
        primaryText: UInt32, secondaryText: UInt32, tertiaryText: UInt32, disabledText: UInt32, inverseText: UInt32,
        headingText: UInt32, buttonText: UInt32, captionText: UInt32,
        primaryButton: UInt32, primaryButtonText: UInt32, secondaryButton: UInt32, secondaryButtonText: UInt32,
        destructiveButton: UInt32, disabledButton: UInt32, selectedControl: UInt32, unselectedControl: UInt32, focusColor: UInt32,
        ctaAccent: UInt32, ctaAccentText: UInt32,
        cardSurface: UInt32, cardBorder: UInt32, cardShadow: UInt32, cardGlow: UInt32, divider: UInt32, separator: UInt32,
        chartPrimary: UInt32, chartSecondary: UInt32, chartTertiary: UInt32, chartQuaternary: UInt32, chartGrid: UInt32, chartLabel: UInt32, chartPositive: UInt32, chartNegative: UInt32,
        success: UInt32, warning: UInt32, error: UInt32, information: UInt32,
        mokoMascotBackground: UInt32, mokoMascotAccent: UInt32, missionAccent: UInt32, questAccent: UInt32, growthAccent: UInt32, relaxAccent: UInt32, debriefAccent: UInt32, profileAccent: UInt32,
        inputBackground: UInt32, placeholder: UInt32, icon: UInt32, selectedTab: UInt32, unselectedTab: UInt32, glow: UInt32,
        loadingBackground: UInt32, completionBackground: UInt32,
        dark: Bool
    ) -> MokoThemeColors {
        MokoThemeColors(
            screenBackground: Color(hex: screenBackground),
            primaryBackground: Color(hex: primaryBackground),
            secondaryBackground: Color(hex: secondaryBackground),
            cardBackground: Color(hex: cardBackground),
            elevatedCardBackground: Color(hex: elevatedCardBackground),
            modalBackground: Color(hex: modalBackground),
            sheetBackground: Color(hex: sheetBackground),
            navigationBackground: Color(hex: navigationBackground),
            tabBarBackground: Color(hex: tabBarBackground),
            primaryText: Color(hex: primaryText),
            secondaryText: Color(hex: secondaryText),
            tertiaryText: Color(hex: tertiaryText),
            disabledText: Color(hex: disabledText),
            inverseText: Color(hex: inverseText),
            headingText: Color(hex: headingText),
            buttonText: Color(hex: buttonText),
            captionText: Color(hex: captionText),
            primaryButton: Color(hex: primaryButton),
            primaryButtonText: Color(hex: primaryButtonText),
            secondaryButton: Color(hex: secondaryButton),
            secondaryButtonText: Color(hex: secondaryButtonText),
            destructiveButton: Color(hex: destructiveButton),
            disabledButton: Color(hex: disabledButton),
            selectedControl: Color(hex: selectedControl),
            unselectedControl: Color(hex: unselectedControl),
            focusColor: Color(hex: focusColor),
            ctaAccent: Color(hex: ctaAccent),
            ctaAccentText: Color(hex: ctaAccentText),
            cardSurface: Color(hex: cardSurface),
            cardBorder: Color(hex: cardBorder),
            cardShadow: Color(hex: cardShadow),
            cardGlow: Color(hex: cardGlow),
            divider: Color(hex: divider),
            separator: Color(hex: separator),
            chartPrimary: Color(hex: chartPrimary),
            chartSecondary: Color(hex: chartSecondary),
            chartTertiary: Color(hex: chartTertiary),
            chartQuaternary: Color(hex: chartQuaternary),
            chartGrid: Color(hex: chartGrid),
            chartLabel: Color(hex: chartLabel),
            chartPositive: Color(hex: chartPositive),
            chartNegative: Color(hex: chartNegative),
            success: Color(hex: success),
            warning: Color(hex: warning),
            error: Color(hex: error),
            information: Color(hex: information),
            mokoMascotBackground: Color(hex: mokoMascotBackground),
            mokoMascotAccent: Color(hex: mokoMascotAccent),
            missionAccent: Color(hex: missionAccent),
            questAccent: Color(hex: questAccent),
            growthAccent: Color(hex: growthAccent),
            relaxAccent: Color(hex: relaxAccent),
            debriefAccent: Color(hex: debriefAccent),
            profileAccent: Color(hex: profileAccent),
            inputBackground: Color(hex: inputBackground),
            placeholder: Color(hex: placeholder),
            icon: Color(hex: icon),
            selectedTab: Color(hex: selectedTab),
            unselectedTab: Color(hex: unselectedTab),
            glow: Color(hex: glow),
            loadingBackground: Color(hex: loadingBackground),
            completionBackground: Color(hex: completionBackground)
        )
    }
}


// ==========================================================================
// MARK: - From MokoThemeManager
// ==========================================================================


/// Holds the selected theme and appearance, resolves colors, and persists choices.
@Observable
@MainActor
final class MokoThemeManager {
    static let shared = MokoThemeManager()

    private enum Keys {
        static let theme = "moko.theme.selected"
        static let appearance = "moko.theme.appearance"
        static let font = "moko.theme.font"
    }

    var selectedTheme: MokoThemeID {
        didSet {
            UserDefaults.standard.set(selectedTheme.rawValue, forKey: Keys.theme)
            refreshCurrent()
        }
    }

    var appearanceMode: MokoAppearanceMode {
        didSet {
            UserDefaults.standard.set(appearanceMode.rawValue, forKey: Keys.appearance)
            refreshCurrent()
        }
    }

    // Selected font style applied across MOKO text styles.
    var fontOption: MokoFontOption {
        didSet {
            UserDefaults.standard.set(fontOption.rawValue, forKey: Keys.font)
        }
    }

    /// Last known system color scheme, updated by the root modifier.
    private(set) var systemScheme: ColorScheme = .light

    /// The currently resolved theme (used by legacy static tokens).
    private(set) var current: MokoResolvedTheme

    private init() {
        let storedRaw = UserDefaults.standard.string(forKey: Keys.theme) ?? MokoThemeID.default.rawValue
        let themeRaw: String
        // Back-compat: older builds saved "forest" for the original theme; removed "sunset" falls back to default.
        if storedRaw == "forest" || storedRaw == "sunset" {
            themeRaw = MokoThemeID.default.rawValue
        } else {
            themeRaw = storedRaw
        }
        let appearanceRaw = UserDefaults.standard.string(forKey: Keys.appearance) ?? MokoAppearanceMode.system.rawValue
        let fontRaw = UserDefaults.standard.string(forKey: Keys.font) ?? MokoFontOption.rounded.rawValue
        let theme = MokoThemeID(rawValue: themeRaw) ?? .default
        let appearance = MokoAppearanceMode(rawValue: appearanceRaw) ?? .system
        let font = MokoFontOption(rawValue: fontRaw) ?? .rounded
        self.selectedTheme = theme
        self.appearanceMode = appearance
        self.fontOption = font
        // Resolve immediately for the stored preference; system scheme synced by root.
        let isDark: Bool
        switch appearance {
        case .system: isDark = false
        case .light: isDark = false
        case .dark: isDark = true
        }
        self.current = MokoResolvedTheme(
            id: theme,
            appearance: appearance,
            isDark: isDark,
            colors: MokoThemePalette.colors(for: theme, dark: isDark)
        )
    }

    func updateSystemScheme(_ scheme: ColorScheme) {
        if systemScheme != scheme {
            systemScheme = scheme
        }
        refreshCurrent()
    }

    func sync(systemScheme: ColorScheme) -> MokoResolvedTheme {
        self.systemScheme = systemScheme
        let resolved = resolved(systemScheme: systemScheme)
        current = resolved
        applySystemControlAppearance(for: resolved)
        return resolved
    }

    private func refreshCurrent() {
        current = resolved(systemScheme: systemScheme)
        applySystemControlAppearance(for: current)
    }

    /// Keeps UIKit segmented pickers readable in light/dark and aligned to theme tokens.
    func applySystemControlAppearance(for theme: MokoResolvedTheme) {
        let appearance = UISegmentedControl.appearance()
        let selectedBG = UIColor(theme.colors.selectedControl)
        let normalText = UIColor(theme.colors.primaryText)
        let selectedText = UIColor(theme.colors.primaryButtonText)
        let unselectedBG = UIColor(theme.colors.elevatedCardBackground)

        appearance.selectedSegmentTintColor = selectedBG
        appearance.backgroundColor = unselectedBG
        appearance.setTitleTextAttributes([
            .foregroundColor: normalText,
            .font: UIFont.systemFont(ofSize: 13, weight: .semibold)
        ], for: .normal)
        appearance.setTitleTextAttributes([
            .foregroundColor: selectedText,
            .font: UIFont.systemFont(ofSize: 13, weight: .semibold)
        ], for: .selected)
    }

    func resolved(systemScheme: ColorScheme) -> MokoResolvedTheme {
        let isDark: Bool
        switch appearanceMode {
        case .system: isDark = (systemScheme == .dark)
        case .light: isDark = false
        case .dark: isDark = true
        }
        let colors = MokoThemePalette.colors(for: selectedTheme, dark: isDark)
        return MokoResolvedTheme(id: selectedTheme, appearance: appearanceMode, isDark: isDark, colors: colors)
    }
}

/// Applies the resolved MOKO theme to the view tree and keeps it in sync.
struct MokoThemeRootModifier: ViewModifier {
    @Environment(\.colorScheme) private var systemScheme

    func body(content: Content) -> some View {
        let manager = MokoThemeManager.shared
        // Synchronously sync so legacy static tokens match the active appearance this render.
        let resolved = manager.sync(systemScheme: systemScheme)
        content
            .environment(\.mokoTheme, resolved)
            .environment(manager)
            .preferredColorScheme(resolved.preferredColorScheme)
            .tint(resolved.colors.primaryButton)
            .onChange(of: systemScheme) { _, newValue in
                manager.updateSystemScheme(newValue)
            }
    }
}

extension View {
    func mokoThemeRoot() -> some View { modifier(MokoThemeRootModifier()) }
}


// ==========================================================================
// MARK: - From MokoAnimatedBackground
// ==========================================================================


/// Subtle Metal-based water-flow background used in dark mode only.
/// Rendered only in the top half of the screen so content below stays static.
struct MokoWaterFlowBackground: View {
    @Environment(\.mokoTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    // Fixed start time avoids resetting animation on view redraws.
    private let startDate = Date()

    private var shaderPalette: (Color, Color, Color) {
        switch theme.id {
        case .default:
            return (Color(hex: 0x163323), Color(hex: 0x2F6E4A), Color(hex: 0x7FE3B0))
        case .lavender:
            return (Color(hex: 0x24123F), Color(hex: 0x5B3FA3), Color(hex: 0xC7A6FF))
        case .ocean:
            return (Color(hex: 0x08263A), Color(hex: 0x0F5C8C), Color(hex: 0x4FD1C5))
        case .blossom:
            return (Color(hex: 0x321225), Color(hex: 0x7A2F4E), Color(hex: 0xFF9FC0))
        case .midnight:
            return (Color(hex: 0x0B1430), Color(hex: 0x243A7A), Color(hex: 0x7FB0FF))
        case .batman:
            return (Color(hex: 0x05070B), Color(hex: 0x102235), Color(hex: 0x00CEC8))
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let height = proxy.size.height * 0.5
            ZStack(alignment: .top) {
                shaderLayer(height: height)
                    .frame(height: height)
                    .frame(maxWidth: .infinity, alignment: .top)
                    // Soft fade into the static lower background (no hard edge).
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.72),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func shaderLayer(height: CGFloat) -> some View {
        let (a, b, accent) = shaderPalette
        // Reduce Motion or inactive app: show a calm static tint instead of animating.
        if reduceMotion || scenePhase != .active {
            LinearGradient(colors: [a.opacity(0.28), b.opacity(0.12), .clear], startPoint: .top, endPoint: .bottom)
        } else if #available(iOS 17.0, *) {
            GeometryReader { geo in
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: scenePhase != .active)) { context in
                    let time = Float(context.date.timeIntervalSince(startDate))
                    Rectangle()
                        .fill(theme.colors.screenBackground)
                        .colorEffect(
                            ShaderLibrary.mokoWaterFlow(
                                .float2(Float(geo.size.width), Float(geo.size.height)),
                                .float(time),
                                .color(a),
                                .color(b),
                                .color(accent)
                            )
                        )
                }
            }
        } else {
            LinearGradient(colors: [a.opacity(0.22), b.opacity(0.10), .clear], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// App background with subtle theme gradient and dark-mode water-flow shader (top half only).
struct MokoAnimatedBackdrop: View {
    @Environment(\.mokoTheme) private var theme

    var body: some View {
        ZStack {
            // Base theme gradient for all appearances.
            theme.colors.backgroundGradient
                .ignoresSafeArea()

            // Atmospheric shader only in dark mode, limited to top half.
            if theme.isDark {
                MokoWaterFlowBackground()
                    .ignoresSafeArea(edges: .top)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}


// ==========================================================================
// MARK: - Primary CTA
// ==========================================================================

// MARK: - Primary CTA (theme-aware, glows in dark mode)

private struct MokoPrimaryCTAStyle: ViewModifier {
    @Environment(\.mokoTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(theme.colors.textOnPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                Capsule()
                    .fill(isEnabled ? theme.colors.primary : theme.colors.placeholder.opacity(0.35))
            )
            .overlay(
                Capsule()
                    .stroke(theme.colors.border.opacity(theme.isDark ? 0.35 : 0.0), lineWidth: 1)
            )
            .shadow(color: theme.isDark ? theme.colors.glow.opacity(isEnabled ? 0.55 : 0.0) : .clear,
                    radius: theme.isDark ? 16 : 0, x: 0, y: 0)
            .shadow(color: theme.isDark ? theme.colors.primary.opacity(isEnabled ? 0.35 : 0.0) : .clear,
                    radius: theme.isDark ? 6 : 0, x: 0, y: 2)
    }
}

extension View {
    /// Full-width primary call-to-action button styled by the active theme.
    /// In dark mode it emits a soft glow using the theme glow color.
    func mokoPrimaryCTA() -> some View { modifier(MokoPrimaryCTAStyle()) }
}
