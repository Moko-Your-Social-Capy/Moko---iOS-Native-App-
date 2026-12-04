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

extension Animation {
    /// Placeholder for reduce-motion; the real check happens at the view level.
    static func respectReduceMotion(_ animation: Animation) -> Animation { animation }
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
