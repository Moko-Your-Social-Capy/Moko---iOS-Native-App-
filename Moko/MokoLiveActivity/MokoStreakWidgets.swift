//
//  MokoStreakWidgets.swift
//  MokoLiveActivity
//
//  Streak tracker widgets (Small, Week Streak Medium, Large) and the
//  "You're on fire!" streak celebration widget with Moko & stylized flame.
//

import SwiftUI
import WidgetKit

// ==========================================================================
// MARK: - Provider
// ==========================================================================

private struct MokoStreakEntry: TimelineEntry {
    let date: Date
    let snapshot: MokoStreakWidgetSnapshot
}

private struct MokoStreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> MokoStreakEntry {
        MokoStreakEntry(date: .now, snapshot: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (MokoStreakEntry) -> Void) {
        completion(MokoStreakEntry(date: .now, snapshot: MokoStreakWidgetSnapshot.load(forPreview: context.isPreview)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MokoStreakEntry>) -> Void) {
        let snapshot = MokoStreakWidgetSnapshot.load()
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now.addingTimeInterval(3600)
        completion(Timeline(entries: [MokoStreakEntry(date: .now, snapshot: snapshot)], policy: .after(next)))
    }
}

// ==========================================================================
// MARK: - 4. MokoStreakWidget (Small, Week Streak Medium, Large)
// ==========================================================================

private struct MokoStreakWidgetView: View {
    let entry: MokoStreakEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                smallStreak
            case .systemLarge:
                largeStreak
            default:
                weekStreakMedium
            }
        }
        .widgetURL(URL(string: "moko://streak"))
    }

    private var smallStreak: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("STREAK")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(MokoWidgetPalette.muted)
                    .tracking(0.8)
                Spacer()
                Image(systemName: "flame.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(MokoWidgetPalette.tangerine)
            }

            Spacer(minLength: 4)

            Text("\(entry.snapshot.currentStreak)")
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("DAY STREAK")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(MokoWidgetPalette.sunshine)
                .tracking(0.6)

            Text("Best \(max(entry.snapshot.longestStreak, entry.snapshot.currentStreak)) days")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(MokoWidgetPalette.muted)
        }
        .padding(16)
    }

    /// Matches the "DAY 5  --- (flame TODAY) ---  DAY 7" medium streak tracker.
    private var weekStreakMedium: some View {
        let todayDay = max(1, entry.snapshot.currentStreak)
        let prevDay = max(1, todayDay - 1)
        let nextDay = todayDay + 1

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("WEEK STREAK")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.88))
                    .tracking(0.8)

                Spacer()

                Text("\(entry.snapshot.currentStreak) DAYS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(MokoWidgetPalette.muted)
                    .tracking(0.8)
            }

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DAY \(prevDay)")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("PREVIOUS")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(MokoWidgetPalette.muted)
                }

                dashedLine(color: MokoWidgetPalette.tangerine)

                VStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(MokoWidgetPalette.tangerine)
                            .frame(width: 34, height: 34)
                        Image(systemName: "flame.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    Text("TODAY")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(MokoWidgetPalette.sunshine)
                        .tracking(0.6)
                }

                dashedLine(color: MokoWidgetPalette.trackMuted)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("DAY \(nextDay)")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("NEXT")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(MokoWidgetPalette.muted)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(18)
    }

    private var largeStreak: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CURRENT STREAK")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(MokoWidgetPalette.sunshine)
                        .tracking(0.8)
                    Text("\(entry.snapshot.currentStreak) days")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "flame.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(MokoWidgetPalette.tangerine)
            }
            .padding(16)
            .background(MokoWidgetPalette.nightSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                Text("THIS WEEK")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(MokoWidgetPalette.muted)
                    .tracking(0.8)

                ForEach(entry.snapshot.week.prefix(7)) { day in
                    HStack(spacing: 10) {
                        Text(day.shortLabel)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(MokoWidgetPalette.muted)
                            .frame(width: 40, alignment: .leading)
                        Image(systemName: icon(for: day.status))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(color(for: day.status))
                        Text(label(for: day.status))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(day.status == .completed ? .white : MokoWidgetPalette.muted)
                        Spacer()
                    }
                    if day.id != entry.snapshot.week.prefix(7).last?.id {
                        Divider().overlay(Color.white.opacity(0.08))
                    }
                }
            }
            .padding(14)
            .background(MokoWidgetPalette.nightSoft.opacity(0.65), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(16)
    }

    private func dashedLine(color: Color) -> some View {
        Rectangle()
            .fill(Color.clear)
            .frame(height: 2)
            .overlay {
                Path { path in
                    path.move(to: .zero)
                    path.addLine(to: CGPoint(x: 60, y: 0))
                }
                .stroke(color, style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
            }
            .offset(y: -7)
    }

    private func icon(for status: MokoStreakWidgetSnapshot.Day.Status) -> String {
        switch status {
        case .completed: "flame.fill"
        case .missed: "circle"
        case .upcoming: "circle.dotted"
        case .todayPending: "flame"
        }
    }

    private func label(for status: MokoStreakWidgetSnapshot.Day.Status) -> String {
        switch status {
        case .completed: "Completed"
        case .missed: "Missed"
        case .upcoming: "Upcoming"
        case .todayPending: "Today"
        }
    }

    private func color(for status: MokoStreakWidgetSnapshot.Day.Status) -> Color {
        switch status {
        case .completed, .todayPending: MokoWidgetPalette.tangerine
        default: MokoWidgetPalette.muted
        }
    }
}

struct MokoStreakWidget: Widget {
    let kind = "MokoStreakWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MokoStreakProvider()) { entry in
            MokoStreakWidgetView(entry: entry)
                .containerBackground(MokoWidgetPalette.night, for: .widget)
        }
        .configurationDisplayName("Moko Streak")
        .description("Day-by-day week streak tracker and active streak count.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// ==========================================================================
// MARK: - 5. "You're on fire!" Streak Celebration Widget (Medium & Large)
// ==========================================================================

private struct MokoStreakFireWidgetView: View {
    let entry: MokoStreakEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let streak = max(1, entry.snapshot.currentStreak)
        let isLarge = family == .systemLarge

        ZStack(alignment: .bottom) {
            // Subtle dark flame silhouette behind Moko on the bottom-left.
            HStack {
                ZStack(alignment: .bottom) {
                    MokoFlameShape()
                        .fill(Color.white.opacity(0.06))
                        .frame(width: isLarge ? 105 : 74, height: isLarge ? 125 : 88)
                        .offset(x: 6, y: -4)

                    Image("MokoPoseCheer")
                        .resizable()
                        .scaledToFit()
                        .frame(height: isLarge ? 112 : 76)
                        .offset(x: 8, y: -4)
                }

                Spacer()

                // Bright orange & yellow flame rising on the bottom-right.
                ZStack(alignment: .bottom) {
                    MokoFlameShape()
                        .fill(MokoWidgetPalette.tangerine)
                        .frame(width: isLarge ? 92 : 66, height: isLarge ? 115 : 84)
                    MokoFlameShape()
                        .fill(MokoWidgetPalette.sunshine)
                        .frame(width: isLarge ? 48 : 34, height: isLarge ? 62 : 44)
                        .offset(y: -4)
                }
                .offset(x: -10, y: -4)
            }

            // Orange bottom border stripe matching the celebration card.
            Rectangle()
                .fill(MokoWidgetPalette.tangerine)
                .frame(height: 6)

            // Centered headline, streak message, and Share button.
            VStack(spacing: isLarge ? 12 : 7) {
                Text("You're on fire!")
                    .font(.system(size: isLarge ? 28 : 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)

                Text("\(streak)-day quest streak! You didn't\nskip a single day.")
                    .font(.system(size: isLarge ? 15 : 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)

                HStack(spacing: 4) {
                    Text("Share")
                        .font(.system(size: isLarge ? 15 : 13, weight: .bold, design: .rounded))
                    Image(systemName: "chevron.right")
                        .font(.system(size: isLarge ? 12 : 10, weight: .bold))
                }
                .foregroundStyle(MokoWidgetPalette.night)
                .padding(.horizontal, isLarge ? 26 : 20)
                .padding(.vertical, isLarge ? 10 : 7)
                .background(MokoWidgetPalette.tangerine, in: Capsule())
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .padding(.bottom, isLarge ? 24 : 10)
            .padding(.horizontal, 16)
        }
        .widgetURL(URL(string: "moko://streak"))
    }
}

struct MokoStreakFireWidget: Widget {
    let kind = "MokoStreakFireWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MokoStreakProvider()) { entry in
            MokoStreakFireWidgetView(entry: entry)
                .containerBackground(MokoWidgetPalette.night, for: .widget)
        }
        .configurationDisplayName("You're on fire!")
        .description("Celebrate your active quest streak with cheering Moko.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
