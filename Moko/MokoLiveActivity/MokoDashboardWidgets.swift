//
//  MokoDashboardWidgets.swift
//  MokoLiveActivity
//
//  Home Screen widgets for Today's Quest (curved arc), Quick Calm (3 min),
//  and Daily Quote (sky wave), matching the Stitch dark-navy widget set.
//

import SwiftUI
import WidgetKit

// ==========================================================================
// MARK: - Provider
// ==========================================================================

private struct MokoDashboardEntry: TimelineEntry {
    let date: Date
    let snapshot: MokoDashboardWidgetSnapshot
}

private struct MokoDashboardProvider: TimelineProvider {
    func placeholder(in context: Context) -> MokoDashboardEntry {
        MokoDashboardEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (MokoDashboardEntry) -> Void) {
        completion(MokoDashboardEntry(date: .now, snapshot: MokoDashboardWidgetSnapshot.load(forPreview: context.isPreview)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MokoDashboardEntry>) -> Void) {
        let snapshot = MokoDashboardWidgetSnapshot.load()
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: .now) ?? .now.addingTimeInterval(1800)
        completion(Timeline(entries: [MokoDashboardEntry(date: .now, snapshot: snapshot)], policy: .after(next)))
    }
}

// ==========================================================================
// MARK: - 1. Today's Quest Widget (Medium)
// ==========================================================================

private struct MokoTodayQuestWidgetView: View {
    let entry: MokoDashboardEntry

    var body: some View {
        let s = entry.snapshot
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(s.questMinutes > 0 ? "\(s.questMinutes) min · +\(s.questXP) XP" : "MOKO")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)

                Spacer()

                Text("TODAY'S\nQUEST")
                    .font(.system(size: 10, weight: .bold))
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(MokoWidgetPalette.sunshine)
                    .tracking(0.6)
            }

            QuestProgressArc(progress: s.isQuestCompleted ? 1.0 : s.questProgress)
                .frame(height: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(questTitle)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(s.hasData ? "\(s.questCategory) · \(s.questIntensity)" : "OPEN THE APP")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(MokoWidgetPalette.sunshine)
                    .tracking(0.8)
            }
        }
        .padding(16)
        .widgetURL(URL(string: "moko://overview"))
    }

    private var questTitle: String {
        let s = entry.snapshot
        if !s.hasData { return "Open Moko to get started" }
        if s.isQuestCompleted { return "Quest complete!" }
        if s.questMinutes == 0 { return "No quest yet today" }
        return s.questTitle
    }
}

struct MokoTodayQuestWidget: Widget {
    let kind = "MokoTodayQuestWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MokoDashboardProvider()) { entry in
            MokoTodayQuestWidgetView(entry: entry)
                .containerBackground(MokoWidgetPalette.night, for: .widget)
        }
        .configurationDisplayName("Today's Quest")
        .description("Track today's social quest and XP progress.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

// ==========================================================================
// MARK: - 2. Quick Calm Widget (Small)
// ==========================================================================

private struct MokoQuickCalmWidgetView: View {
    let entry: MokoDashboardEntry

    var body: some View {
        let s = entry.snapshot
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(s.calmMinutes) min")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text(s.calmExerciseTitle.uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(MokoWidgetPalette.muted)
                        .tracking(0.5)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "flame.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(MokoWidgetPalette.tangerine)
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                Image(systemName: "wind")
                    .font(.system(size: 11, weight: .bold))
                Text("Breathe now")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
            }
            .foregroundStyle(MokoWidgetPalette.night)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(MokoWidgetPalette.tangerine, in: Capsule())
        }
        .padding(15)
        .widgetURL(URL(string: "moko://relax"))
    }
}

struct MokoQuickCalmWidget: Widget {
    let kind = "MokoQuickCalmWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MokoDashboardProvider()) { entry in
            MokoQuickCalmWidgetView(entry: entry)
                .containerBackground(MokoWidgetPalette.night, for: .widget)
        }
        .configurationDisplayName("Quick Calm")
        .description("Jump straight into a 3-minute calm breathing reset.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

// ==========================================================================
// MARK: - 3. Daily Quote Widget (Small)
// ==========================================================================

private struct MokoDailyQuoteWidgetView: View {
    let entry: MokoDashboardEntry

    var body: some View {
        let s = entry.snapshot
        ZStack(alignment: .bottom) {
            // Subtle sky-blue horizon wave along the bottom edge.
            Path { path in
                path.move(to: CGPoint(x: 0, y: 120))
                path.addQuadCurve(to: CGPoint(x: 170, y: 118), control: CGPoint(x: 85, y: 98))
                path.addLine(to: CGPoint(x: 170, y: 170))
                path.addLine(to: CGPoint(x: 0, y: 170))
                path.closeSubpath()
            }
            .fill(MokoWidgetPalette.sky.opacity(0.18))

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center) {
                    Text("MOKO QUOTE")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(MokoWidgetPalette.muted)
                        .tracking(0.8)

                    Spacer()

                    Image(systemName: "wind")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(MokoWidgetPalette.sky)
                }

                Text("Daily quote")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                Text("“\(s.dailyQuote)”")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.86))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(15)
        }
        .widgetURL(URL(string: "moko://overview"))
    }
}

struct MokoDailyQuoteWidget: Widget {
    let kind = "MokoDailyQuoteWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MokoDashboardProvider()) { entry in
            MokoDailyQuoteWidgetView(entry: entry)
                .containerBackground(MokoWidgetPalette.night, for: .widget)
        }
        .configurationDisplayName("Daily Quote")
        .description("A calm daily reminder from Moko on your Home Screen.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}
