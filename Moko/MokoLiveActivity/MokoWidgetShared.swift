//
//  MokoWidgetShared.swift
//  MokoLiveActivity
//
//  Shared dark-navy Moko palette, snapshots, and custom vector shapes
//  used across all Home Screen WidgetKit widgets.
//

import ActivityKit
import Foundation
import SwiftUI
import WidgetKit

// ==========================================================================
// MARK: - MokoActivityAttributes
// ==========================================================================

struct MokoActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        // A short note shown on the Lock Screen, like "Today's quest".
        var message: String
        // When the activity first started. The timer counts from here.
        var startedAt: Date
        // The last time the app sent an update.
        var updatedAt: Date
        // What the activity is about: "quest", "simulate" or "debrief".
        var kind: String = "quest"
        // Big heading, like the quest title or the scene name.
        var title: String = ""
        // Small line under the heading, like the category or the speaker role.
        var subtitle: String = ""
        // One simple goal sentence for the user.
        var goal: String = ""
        // Short step line, like "Step 2 of 4" or "Done".
        var stepText: String = ""
        // Progress from 0 to 1, used by the bar and the ring.
        var progress: Double = 0
        // Step numbers for the segmented bar: current step (starts at 0) and total steps.
        var stepIndex: Int = 0
        var stepCount: Int = 0
        // Countdown minutes for the timer. 0 shows the time since start instead.
        var durationMinutes: Int = 0
        // Quick facts for the user: streak days, calm minutes and XP.
        var streak: Int = 0
        var calmMinutes: Int = 0
        var xp: Int = 0
        // SF Symbol name shown in the compact and minimal views.
        var symbol: String = "leaf.fill"
    }

    // The part of the activity that never changes.
    var title: String
}

// ==========================================================================
// MARK: - Shared Palette
// ==========================================================================

enum MokoWidgetPalette {
    static let night = Color(red: 36 / 255, green: 35 / 255, blue: 63 / 255)
    static let nightSoft = Color(red: 52 / 255, green: 50 / 255, blue: 86 / 255)
    static let sunshine = Color(red: 255 / 255, green: 232 / 255, blue: 77 / 255)
    static let tangerine = Color(red: 255 / 255, green: 138 / 255, blue: 61 / 255)
    static let sky = Color(red: 70 / 255, green: 168 / 255, blue: 255 / 255)
    static let muted = Color.white.opacity(0.62)
    static let trackMuted = Color.white.opacity(0.18)
}

// ==========================================================================
// MARK: - Shared Snapshots
// ==========================================================================

struct MokoStreakWidgetSnapshot: Codable, Sendable {
    struct Day: Codable, Sendable, Identifiable {
        var id: String { isoDate }
        let isoDate: String
        let shortLabel: String
        let status: Status

        enum Status: String, Codable, Sendable {
            case completed
            case missed
            case upcoming
            case todayPending
        }
    }

    let currentStreak: Int
    let longestStreak: Int
    let totalActiveDays: Int
    let lastUpdated: Date
    let week: [Day]
    // False until the app has written a real snapshot for the widget.
    var hasData: Bool = false

    static let sample = MokoStreakWidgetSnapshot(
        currentStreak: 6,
        longestStreak: 6,
        totalActiveDays: 14,
        lastUpdated: .now,
        week: [
            Day(isoDate: "2026-12-01", shortLabel: "MON", status: .completed),
            Day(isoDate: "2026-12-02", shortLabel: "TUE", status: .completed),
            Day(isoDate: "2026-12-03", shortLabel: "WED", status: .completed),
            Day(isoDate: "2026-12-04", shortLabel: "THU", status: .completed),
            Day(isoDate: "2026-12-05", shortLabel: "FRI", status: .completed),
            Day(isoDate: "2026-12-06", shortLabel: "SAT", status: .completed),
            Day(isoDate: "2026-12-07", shortLabel: "SUN", status: .upcoming)
        ],
        hasData: true
    )

    static let empty = MokoStreakWidgetSnapshot(
        currentStreak: 0,
        longestStreak: 0,
        totalActiveDays: 0,
        lastUpdated: .now,
        week: []
    )

    static let appGroupID = "group.com.mahik.MokoAppFinalv10"
    private static let key = "moko.streak.widget.snapshot.v1"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    static func load(forPreview: Bool = false) -> MokoStreakWidgetSnapshot {
        if forPreview { return .sample }
        guard let data = defaults.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(MokoStreakWidgetSnapshot.self, from: data)
        else { return .empty }
        return snapshot
    }
}

struct MokoDashboardWidgetSnapshot: Codable, Sendable {
    let questTitle: String
    let questCategory: String
    let questIntensity: String
    let questMinutes: Int
    let questXP: Int
    let questProgress: Double
    let isQuestCompleted: Bool
    let calmMinutes: Int
    let calmExerciseTitle: String
    let dailyQuote: String
    let quoteAuthor: String
    let lastUpdated: Date
    // False until the app has written a real snapshot for the widget.
    var hasData: Bool = false

    static let sample = MokoDashboardWidgetSnapshot(
        questTitle: "Say hi to someone new",
        questCategory: "FRIENDS",
        questIntensity: "EASY",
        questMinutes: 3,
        questXP: 50,
        questProgress: 0.52,
        isQuestCompleted: false,
        calmMinutes: 3,
        calmExerciseTitle: "Box Breathing",
        dailyQuote: "One small hello can brighten your whole day.",
        quoteAuthor: "Moko",
        lastUpdated: .now,
        hasData: true
    )

    // Honest empty state: no made-up quest, no made-up streak.
    static let empty = MokoDashboardWidgetSnapshot(
        questTitle: "Open Moko to get started",
        questCategory: "MOKO",
        questIntensity: "TODAY",
        questMinutes: 0,
        questXP: 0,
        questProgress: 0,
        isQuestCompleted: false,
        calmMinutes: 3,
        calmExerciseTitle: "Box Breathing",
        dailyQuote: "One small step is enough for today.",
        quoteAuthor: "Moko",
        lastUpdated: .now
    )

    private static let key = "moko.dashboard.widget.snapshot.v1"

    static func load(forPreview: Bool = false) -> MokoDashboardWidgetSnapshot {
        if forPreview { return .sample }
        guard let data = MokoStreakWidgetSnapshot.defaults.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(MokoDashboardWidgetSnapshot.self, from: data)
        else { return .empty }
        return snapshot
    }
}

// ==========================================================================
// MARK: - Reusable Widget Artwork
// ==========================================================================

/// Curved golden progress arc with a white dot indicator for Today's Quest widget.
struct QuestProgressArc: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let start = CGPoint(x: 6, y: h * 0.72)
            let end = CGPoint(x: w - 6, y: h * 0.72)
            let control = CGPoint(x: w * 0.5, y: -h * 0.25)
            let clamped = min(max(progress, 0.06), 0.96)
            let thumb = quadPoint(t: clamped, p0: start, p1: control, p2: end)

            ZStack {
                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: control)
                }
                .stroke(MokoWidgetPalette.trackMuted, style: StrokeStyle(lineWidth: 5, lineCap: .round))

                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: control)
                }
                .trim(from: 0, to: clamped)
                .stroke(MokoWidgetPalette.sunshine, style: StrokeStyle(lineWidth: 5, lineCap: .round))

                Circle()
                    .fill(Color.white)
                    .frame(width: 11, height: 11)
                    .shadow(color: Color.black.opacity(0.25), radius: 2, y: 1)
                    .position(thumb)
            }
        }
    }

    private func quadPoint(t: CGFloat, p0: CGPoint, p1: CGPoint, p2: CGPoint) -> CGPoint {
        let u = 1 - t
        let x = u * u * p0.x + 2 * u * t * p1.x + t * t * p2.x
        let y = u * u * p0.y + 2 * u * t * p1.y + t * t * p2.y
        return CGPoint(x: x, y: y)
    }
}

/// Layered vector flame matching the "You're on fire!" streak celebration card.
struct MokoFlameShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()
        path.move(to: CGPoint(x: w * 0.52, y: 0))
        path.addCurve(
            to: CGPoint(x: w * 0.96, y: h * 0.72),
            control1: CGPoint(x: w * 0.78, y: h * 0.25),
            control2: CGPoint(x: w * 1.02, y: h * 0.52)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.50, y: h),
            control1: CGPoint(x: w * 0.92, y: h * 0.92),
            control2: CGPoint(x: w * 0.72, y: h)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.04, y: h * 0.70),
            control1: CGPoint(x: w * 0.24, y: h),
            control2: CGPoint(x: w * 0.06, y: h * 0.90)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.25, y: h * 0.34),
            control1: CGPoint(x: 0, y: h * 0.52),
            control2: CGPoint(x: w * 0.10, y: h * 0.42)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.34, y: h * 0.50),
            control1: CGPoint(x: w * 0.28, y: h * 0.42),
            control2: CGPoint(x: w * 0.31, y: h * 0.48)
        )
        path.addCurve(
            to: CGPoint(x: w * 0.52, y: 0),
            control1: CGPoint(x: w * 0.36, y: h * 0.28),
            control2: CGPoint(x: w * 0.43, y: h * 0.12)
        )
        path.closeSubpath()
        return path
    }
}
