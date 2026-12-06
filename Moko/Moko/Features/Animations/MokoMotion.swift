//
//  MokoMotion.swift
//  Moko
//
//  Centralized motion/animation tokens for consistent, accessible animation
//  across the app. All animations respect @Environment(\.accessibilityReduceMotion).
//

import SwiftUI

/// Shared motion/animation presets for the entire app.
/// Use these instead of hardcoded animation values for consistency.
enum MokoMotion {
    /// Snappy, responsive spring for quick interactions (selections, toggles, state changes).
    /// response: 0.25s, damping: 0.86 – feels immediate and lively.
    static let snappy = Animation.spring(response: 0.25, dampingFraction: 0.86)
}
