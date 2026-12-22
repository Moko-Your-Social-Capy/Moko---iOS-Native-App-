//
//  MokoWidgets.swift
//  MokoLiveActivity
//
//  WidgetBundle entry point and Live Activity widget for Lock Screen & Dynamic Island.
//  The Live Activity changes its colour, symbol, timer and step bar with the
//  kind of activity (today's quest, a Simulate scene or a debrief).
//

import ActivityKit
import SwiftUI
import WidgetKit

@main
struct MokoLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        MokoTodayQuestWidget()
        MokoQuickCalmWidget()
        MokoDailyQuoteWidget()
        MokoStreakWidget()
        MokoStreakFireWidget()
        MokoLiveActivityWidget()
    }
}

/// Colours and symbols for one kind of Live Activity.
private struct MokoLiveTheme {
    let accent: Color
    let cardTop: Color
    let cardBottom: Color
    let tag: String

    static func forKind(_ kind: String) -> MokoLiveTheme {
        switch kind {
        case "simulate":
            // Deep green card, like the delivery-in-progress cards in the reference.
            return MokoLiveTheme(
                accent: Color(red: 0.42, green: 0.90, blue: 0.62),
                cardTop: Color(red: 0.10, green: 0.36, blue: 0.27),
                cardBottom: Color(red: 0.08, green: 0.26, blue: 0.20),
                tag: "PRACTICE"
            )
        case "debrief":
            // Deep indigo card for the reflective debrief.
            return MokoLiveTheme(
                accent: Color(red: 0.72, green: 0.66, blue: 1.0),
                cardTop: Color(red: 0.24, green: 0.18, blue: 0.48),
                cardBottom: Color(red: 0.16, green: 0.13, blue: 0.34),
                tag: "DEBRIEF"
            )
        default:
            // Dark night card with sunshine accent for today's quest.
            return MokoLiveTheme(
                accent: MokoWidgetPalette.sunshine,
                cardTop: MokoWidgetPalette.nightSoft,
                cardBottom: MokoWidgetPalette.night,
                tag: "TODAY"
            )
        }
    }
}

struct MokoLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MokoActivityAttributes.self) { context in
            // Lock Screen banner: colours and content follow the activity kind.
            let state = context.state
            let theme = MokoLiveTheme.forKind(state.kind)
            MokoLiveActivityLockView(state: state, theme: theme)
                .activityBackgroundTint(theme.cardBottom)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            let theme = MokoLiveTheme.forKind(state.kind)
            return DynamicIsland {
                // Top left: Moko mark in the kind colour.
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        Image(systemName: state.symbol)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(MokoWidgetPalette.night)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(theme.accent))
                        Text(theme.tag)
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(theme.accent)
                            .lineLimit(1)
                    }
                }
                // Top right: live timer (countdown for a scene, elapsed otherwise).
                DynamicIslandExpandedRegion(.trailing) {
                    MokoLiveTimer(state: state, theme: theme, size: 13)
                }
                // Middle: the big title and its small line.
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.title.isEmpty ? "Moko" : state.title)
                            .font(.system(size: 17, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if !state.subtitle.isEmpty {
                            Text(state.subtitle)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(MokoWidgetPalette.muted)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Bottom: goal, step bar, progress and quick facts.
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        if !state.goal.isEmpty {
                            Text(state.goal)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(2)
                        }

                        if state.stepCount > 1 {
                            MokoLiveStepBar(state: state, theme: theme)
                        } else {
                            ProgressView(value: min(max(state.progress, 0), 1))
                                .tint(theme.accent)
                        }

                        HStack(spacing: 6) {
                            MokoLiveFact(symbol: "flame.fill", text: "\(state.streak)", tint: MokoWidgetPalette.tangerine)
                            MokoLiveFact(symbol: "bolt.fill", text: "\(state.xp) XP", tint: MokoWidgetPalette.sunshine)
                            MokoLiveFact(symbol: "wind", text: "\(state.calmMinutes) min", tint: MokoWidgetPalette.sky)
                            Spacer(minLength: 0)
                            if !state.stepText.isEmpty {
                                Text(state.stepText)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(theme.accent)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            } compactLeading: {
                // Left of the island: the activity symbol in the kind colour.
                Image(systemName: state.symbol)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(theme.accent)
            } compactTrailing: {
                // Right of the island: a small progress ring with the step number or percent.
                ZStack {
                    Circle()
                        .stroke(MokoWidgetPalette.trackMuted, lineWidth: 2.5)
                    Circle()
                        .trim(from: 0, to: min(max(state.progress, 0.06), 1))
                        .stroke(theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(state.kind == "quest" ? "\(state.streak)" : "\(Int((state.progress * 100).rounded()))")
                        .font(.system(size: 8, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                .frame(width: 24, height: 24)
            } minimal: {
                // Smallest form: symbol inside a ring in the kind colour.
                ZStack {
                    Circle()
                        .stroke(theme.accent.opacity(0.55), lineWidth: 2.5)
                    Image(systemName: state.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(theme.accent)
                }
                .frame(width: 24, height: 24)
            }
            .keylineTint(theme.accent)
        }
    }
}

/// Lock Screen banner: gradient card with title, goal, step bar and fact pills.
private struct MokoLiveActivityLockView: View {
    let state: MokoActivityAttributes.ContentState
    let theme: MokoLiveTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: state.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(MokoWidgetPalette.night)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(theme.accent))

                VStack(alignment: .leading, spacing: 1) {
                    Text(theme.tag)
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(theme.accent)
                    Text(state.title.isEmpty ? "Moko" : state.title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                MokoLiveTimer(state: state, theme: theme, size: 14)
            }

            if !state.goal.isEmpty {
                Text(state.goal)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(2)
            }

            if state.stepCount > 1 {
                MokoLiveStepBar(state: state, theme: theme)
            } else {
                ProgressView(value: min(max(state.progress, 0), 1))
                    .tint(theme.accent)
            }

            HStack(spacing: 6) {
                MokoLiveFact(symbol: "flame.fill", text: "\(state.streak) days", tint: MokoWidgetPalette.tangerine)
                MokoLiveFact(symbol: "bolt.fill", text: "\(state.xp) XP", tint: MokoWidgetPalette.sunshine)
                MokoLiveFact(symbol: "wind", text: "\(state.calmMinutes) min", tint: MokoWidgetPalette.sky)
                Spacer(minLength: 0)
                if !state.stepText.isEmpty {
                    Text(state.stepText)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(theme.accent)
                        .lineLimit(1)
                }
            }
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [theme.cardTop, theme.cardBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
}

/// Live timer: counts down for a scene with a set length, else counts up.
private struct MokoLiveTimer: View {
    let state: MokoActivityAttributes.ContentState
    let theme: MokoLiveTheme
    let size: CGFloat

    var body: some View {
        Group {
            if state.durationMinutes > 0 {
                Text(timerInterval: state.startedAt...state.startedAt.addingTimeInterval(Double(state.durationMinutes) * 60),
                     countsDown: true)
            } else {
                Text(state.startedAt, style: .timer)
            }
        }
        .font(.system(size: size, weight: .semibold).monospacedDigit())
        .foregroundStyle(theme.accent)
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: 56, alignment: .trailing)
    }
}

/// Segmented step bar: one capsule per step, filled up to the current step.
private struct MokoLiveStepBar: View {
    let state: MokoActivityAttributes.ContentState
    let theme: MokoLiveTheme

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(state.stepCount, 1), id: \.self) { index in
                Capsule()
                    .fill(index <= state.stepIndex ? theme.accent : MokoWidgetPalette.trackMuted)
                    .frame(height: 5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(min(state.stepIndex + 1, state.stepCount)) of \(state.stepCount)")
    }
}

/// One small rounded fact pill with a symbol, like the chips in the reference.
private struct MokoLiveFact: View {
    let symbol: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(Capsule().fill(MokoWidgetPalette.nightSoft))
    }
}

#Preview("Lock Screen", as: .content, using: MokoActivityAttributes(title: "Moko practice")) {
    MokoLiveActivityWidget()
} contentStates: {
    MokoActivityAttributes.ContentState(
        message: "Practice scene",
        startedAt: .now,
        updatedAt: .now,
        kind: "simulate",
        title: "Coffee Shop",
        subtitle: "With Barista",
        goal: "Order calmly and share one warm hello.",
        stepText: "Step 2 of 4",
        progress: 0.5,
        stepIndex: 1,
        stepCount: 4,
        durationMinutes: 2,
        streak: 6,
        calmMinutes: 3,
        xp: 150,
        symbol: "bubble.left.and.bubble.right.fill"
    )
}
