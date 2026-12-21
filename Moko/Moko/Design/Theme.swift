//
//  Theme.swift
//  Moko
//

import SwiftUI

enum MokoColor {
    static let brownMoko  = Color(hex: 0xA8845E)
    static let surface       = Color(hex: 0xFFFFFF)
    static let error         = Color(hex: 0xD32F2F)
    static let night         = Color(hex: 0x24233F)
    static let nightMuted    = Color(hex: 0x454462)
    static let sky           = Color(hex: 0x46A8FF)
    static let skyTint       = Color(hex: 0xEAF5FF)
    static let sunshine      = Color(hex: 0xFFE84D)
    static let sunshineTint  = Color(hex: 0xFFF8C2)
    static let tangerine     = Color(hex: 0xFF8A3D)
    static let tangerineEdge = Color(hex: 0xE07226)

    // Medium-dark Insights parameter colours that sit comfortably on white cards.
    static let insightCourage  = Color(hex: 0xD9651B) // Orange
    static let insightPresence = Color(hex: 0x2E7D5B) // Green
    static let insightWarmth   = Color(hex: 0x2B6CB0) // Blue
    static let insightClarity  = Color(hex: 0x6B46C1) // Purple
}

enum MokoCardTheme: String, CaseIterable, Sendable {
    case family
    case work
    case friends
    case date
    case other

    var card: Color {
        switch self {
        case .family: MokoColor.tangerine
        case .work: MokoColor.sky
        case .friends: MokoColor.nightMuted
        case .date: MokoColor.sunshine
        case .other: MokoColor.skyTint
        }
    }

    var deep: Color {
        switch self {
        case .family: MokoColor.tangerineEdge
        case .work: MokoColor.night
        case .friends: MokoColor.night
        case .date: MokoColor.tangerineEdge
        case .other: MokoColor.nightMuted
        }
    }

    var title: String {
        switch self {
        case .family: "Family"
        case .work: "Work"
        case .friends: "Friends"
        case .date: "Date"
        case .other: "Other"
        }
    }
}

struct MokoTextStyle {
    let font: Font
    let size: CGFloat
    let leading: CGFloat
}

enum MokoFont {
    static let headlineLG = Font.custom("ArialRoundedMTBold", size: 36).weight(.heavy)
    static let headlineMD = Font.custom("ArialRoundedMTBold", size: 30).weight(.bold)
    static let wordmark   = Font.custom("ArialRoundedMTBold", size: 24).weight(.bold)
    static let bodyMD     = Font.custom("AvenirNext-Regular", size: 16).weight(.regular)
    static let bodyBold   = Font.custom("AvenirNext-Regular", size: 16).weight(.bold)

    enum Typeface {
        static let body = style("AvenirNext-Regular", 15, leading: 22)
        static let button = style("AvenirNext-Regular", 16, .semibold, leading: 22)
        static let caption = style("AvenirNext-Regular", 13, .medium, leading: 18)
        static let cardTitle = style("ArialRoundedMTBold", 18, .semibold, leading: 26)
        static let fieldLabel = style("AvenirNext-Regular", 13, .medium, leading: 18)
        static let journeyValue = style("ArialRoundedMTBold", 25, .bold, leading: 30)
        static let numeral = style("ArialRoundedMTBold", 44, .bold, leading: 34)
        static let profileName = style("ArialRoundedMTBold", 27, .bold, leading: 32)
        static let section = style("ArialRoundedMTBold", 21, .semibold, leading: 26)
        static let slider = style("AvenirNext-Regular", 15, .semibold, leading: 20)
        static let title1 = style("ArialRoundedMTBold", 32, .bold, leading: 38)
        static let title2 = style("ArialRoundedMTBold", 22, .semibold, leading: 28)
        static let unit = style("AvenirNext-Regular", 15, .medium, leading: 20)
        static let badge = style("AvenirNext-Regular", 9.5, .bold, leading: 11)

        private static func style(
            _ name: String,
            _ size: CGFloat,
            _ weight: Font.Weight = .regular,
            leading: CGFloat? = nil
        ) -> MokoTextStyle {
            MokoTextStyle(
                font: .custom(name, size: size).weight(weight),
                size: size,
                leading: leading ?? size * 1.25
            )
        }
    }
}

enum MokoLayout {
    static let cardRadius: CGFloat = 24
    static let primaryButtonHeight: CGFloat = 56
    static let progressBarHeight: CGFloat = 8
    static let selectedOutline: CGFloat = 3

    enum Space {
        static let page: CGFloat = 24
        static let cardHorizontal: CGFloat = 20
        static let cardVertical: CGFloat = 18
        static let gapCard: CGFloat = 16
        static let gapInner: CGFloat = 8
        static let gapSection: CGFloat = 16
        static let profileCard: CGFloat = 15
        static let profilePage: CGFloat = 20
        static let tabBand: CGFloat = 96
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 20
        static let s6: CGFloat = 24
        static let s7: CGFloat = 32
        static let s8: CGFloat = 40
    }

    enum Radius {
        static let card: CGFloat = 22
        static let inner: CGFloat = 14
        static let chip: CGFloat = 16
        static let hero: CGFloat = 42
        static let tile: CGFloat = 18
    }

    enum Size {
        static let mascotAspect: CGFloat = 758.0 / 592.0
        static let mascotFlash: CGFloat = 220
        static let avatarExtraLarge: CGFloat = 130
        static let avatarLarge: CGFloat = 84
        static let barChart = CGSize(width: 116, height: 72)
        static let hero: CGFloat = 178
        static let heroLarge: CGFloat = 240
        static let progressCard: CGFloat = 172
        static let radar: CGFloat = 106
    }

    enum Control {
        static let chevronSize: CGFloat = 10
        static let completionThreshold: CGFloat = 0.78
        static let knob: CGFloat = 46
        static let knobInset: CGFloat = 4
        static let trackHeight: CGFloat = 54
    }

    enum Line {
        static let data: CGFloat = 1.5
        static let hair: CGFloat = 1
    }

    enum Glyph {
        static let avatar: CGFloat = 16
        static let disclosure: CGFloat = 11
    }

    enum Card {
        static let fill = MokoColor.surface
    }
}

enum MokoMotion {
    static let crossfade = Animation.easeInOut(duration: 0.2)
    static let inkReveal = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.22)
    static let handwritingDraw = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 1.0)
    static let mascotEntrance = Animation.spring(response: 0.6, dampingFraction: 0.82)
    static let bouncy = Animation.spring(response: 0.5, dampingFraction: 0.6)
    static let breath = Animation.easeInOut(duration: 4)
    static let calm = Animation.easeInOut(duration: 0.4)
    static let flash = Animation.easeInOut(duration: 0.15)
    static let glyphSwap = Animation.easeInOut(duration: 0.18)
    static let snapBack = Animation.spring(response: 0.35, dampingFraction: 0.82)
    static let snapToEnd = Animation.spring(response: 0.3, dampingFraction: 0.9)
    static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.86)
    static let tap = Animation.spring(response: 0.25, dampingFraction: 0.86)
}

struct MokoPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(reduceMotion ? nil : MokoMotion.tap, value: configuration.isPressed)
    }
}

extension View {
    func mokoText(_ style: MokoTextStyle) -> some View {
        font(style.font)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
