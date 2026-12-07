//
//  WidgetTestLabView.swift
//  Moko
//
//  In-app WidgetKit preview and iPhone testing lab: inspect all 5 widgets,
//  push test presets to Home Screen timelines, and test Live Activities.
//

import SwiftData
import SwiftUI
import WidgetKit

/// Allows testing WidgetKit snapshots, presets, and Live Activities on iPhone.
struct WidgetTestLabView: View {
    // SwiftData queries read the user's real quests, calm sessions, and streak records.
    @Query(sort: \Quest.date, order: .reverse) private var quests: [Quest]
    @Query private var calmDowns: [CalmDownModel]
    @Query private var activityRecords: [ActivityRecord]

    // @State tracks the live preview snapshot currently pushed to WidgetKit.
    @State private var dashboard = MokoDashboardWidgetSnapshot.load()
    @State private var streak = MokoStreakWidgetSnapshot.load()
    @State private var statusBanner: String?

    private let settings = SettingsStore.shared

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                headerCard
                presetSection
                livePreviewSection
                liveActivitySection
                howToTestSection
            }
            .padding(.horizontal, MokoLayout.Space.page)
            .padding(.vertical, 16)
        }
        .background(MokoColor.skyTint.ignoresSafeArea())
        .navigationTitle("Widgets & Lab")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        // `.task` refreshes the lab with the latest saved widget snapshots when opened.
        .task {
            dashboard = MokoDashboardWidgetSnapshot.load()
            streak = MokoStreakWidgetSnapshot.load()
            await settings.refresh()
        }
    }

    // MARK: - Header & Presets

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Test Moko widgets on iPhone")
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(MokoColor.night)

            Text("Tap a scenario below to push fresh data to WidgetKit and reload your Home Screen widgets immediately.")
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.nightMuted)

            if let statusBanner {
                Text(statusBanner)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.11, green: 0.36, blue: 0.25))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(red: 0.84, green: 0.94, blue: 0.88), in: Capsule())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoCard(fill: MokoColor.surface, radius: 22)
    }

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Push test state to iPhone")
                .mokoText(MokoFont.Typeface.section)
                .foregroundStyle(MokoColor.night)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                presetButton("6-Day Fire Streak", icon: "flame.fill", tint: MokoColor.tangerine) {
                    applyPreset(streakDays: 6, questTitle: "Say hi to someone new", progress: 0.55, completed: false)
                }

                presetButton("Quest Completed", icon: "checkmark.circle.fill", tint: MokoColor.sky) {
                    applyPreset(streakDays: 7, questTitle: "Speak up in a meeting", progress: 1.0, completed: true)
                }

                presetButton("Day 1 Fresh Start", icon: "sparkles", tint: MokoColor.sunshine) {
                    applyPreset(streakDays: 1, questTitle: "Order a coffee calmly", progress: 0.22, completed: false)
                }

                presetButton("Sync Real Data", icon: "arrow.triangle.2.circlepath", tint: MokoColor.night) {
                    syncRealAppData()
                }
            }
        }
    }

    private func presetButton(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(tint == MokoColor.sunshine ? MokoColor.night : tint)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MokoColor.night)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(MokoPressStyle())
    }

    // MARK: - Live In-App Previews

    private var livePreviewSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Widget previews")
                .mokoText(MokoFont.Typeface.section)
                .foregroundStyle(MokoColor.night)

            // 1. Today's Quest Medium preview
            todayQuestPreview

            // 2 & 3. Quick Calm & Daily Quote Small previews side by side
            HStack(spacing: 12) {
                quickCalmPreview
                dailyQuotePreview
            }

            // 4. Week Streak Medium preview
            weekStreakPreview

            // 5. "You're on fire!" Streak Celebration preview
            streakFirePreview
        }
    }

    private var todayQuestPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text("\(dashboard.questMinutes) min · +\(dashboard.questXP) XP")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text("TODAY'S\nQUEST")
                    .font(.system(size: 10, weight: .bold))
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(MokoColor.sunshine)
            }

            LabQuestArc(progress: dashboard.isQuestCompleted ? 1.0 : dashboard.questProgress)
                .frame(height: 26)

            Text(dashboard.isQuestCompleted ? "Quest complete!" : dashboard.questTitle)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)

            Text("\(dashboard.questCategory) · \(dashboard.questIntensity)")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(MokoColor.sunshine)
                .tracking(0.8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MokoColor.night, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var quickCalmPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(dashboard.calmMinutes) min")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(dashboard.calmExerciseTitle.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "flame.fill")
                    .foregroundStyle(MokoColor.tangerine)
            }
            Spacer(minLength: 14)
            Text("Breathe now")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(MokoColor.night)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(MokoColor.tangerine, in: Capsule())
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 146, alignment: .topLeading)
        .background(MokoColor.night, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var dailyQuotePreview: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("MOKO QUOTE")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.62))
                Spacer()
                Image(systemName: "wind")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(MokoColor.sky)
            }
            Text("Daily quote")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("“\(dashboard.dailyQuote)”")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.86))
                .lineLimit(3)
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 146, alignment: .topLeading)
        .background(MokoColor.night, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var weekStreakPreview: some View {
        let today = max(1, streak.currentStreak)
        let prev = max(1, today - 1)
        let next = today + 1

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("WEEK STREAK")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.86))
                Spacer()
                Text("\(streak.currentStreak) DAYS")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.62))
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("DAY \(prev)")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("PREVIOUS")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                }

                Rectangle().fill(MokoColor.tangerine.opacity(0.75)).frame(height: 2)

                VStack(spacing: 3) {
                    Circle()
                        .fill(MokoColor.tangerine)
                        .frame(width: 34, height: 34)
                        .overlay {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                        }
                    Text("TODAY")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(MokoColor.sunshine)
                }

                Rectangle().fill(Color.white.opacity(0.2)).frame(height: 2)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("DAY \(next)")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("NEXT")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(MokoColor.night, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var streakFirePreview: some View {
        let count = max(1, streak.currentStreak)
        return ZStack(alignment: .bottom) {
            HStack {
                MokoMascot(mood: .cheer, size: 74)
                    .padding(.leading, 8)
                    .padding(.bottom, 6)
                Spacer()
                Image(systemName: "flame.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(MokoColor.tangerine)
                    .padding(.trailing, 14)
                    .padding(.bottom, 8)
            }

            Rectangle()
                .fill(MokoColor.tangerine)
                .frame(height: 6)

            VStack(spacing: 6) {
                Text("You're on fire!")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("\(count)-day quest streak! You didn't\nskip a single day.")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                Text("Share ›")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(MokoColor.night)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 6)
                    .background(MokoColor.tangerine, in: Capsule())
                    .padding(.top, 2)
            }
            .padding(.vertical, 20)
        }
        .frame(maxWidth: .infinity)
        .background(MokoColor.night, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: - Live Activity & Instructions

    private var liveActivitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Live Activity (Lock Screen & Dynamic Island)")
                .mokoText(MokoFont.Typeface.section)
                .foregroundStyle(MokoColor.night)

            HStack(spacing: 10) {
                Button("Start") {
                    settings.liveActivities.start()
                    statusBanner = settings.liveActivities.statusMessage ?? "Live Activity started."
                }
                .buttonStyle(.borderedProminent)
                .tint(MokoColor.tangerine)

                Button("Update") {
                    Task {
                        await settings.liveActivities.update()
                        statusBanner = settings.liveActivities.statusMessage
                    }
                }
                .buttonStyle(.bordered)

                Button("End") {
                    Task {
                        await settings.liveActivities.end()
                        statusBanner = settings.liveActivities.statusMessage
                    }
                }
                .buttonStyle(.bordered)
            }

            if let message = settings.liveActivities.statusMessage {
                Text(message)
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.nightMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoCard(fill: MokoColor.surface, radius: 22)
    }

    private var howToTestSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("How to add on your iPhone")
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(MokoColor.night)
            Text("1. Go to your iPhone Home Screen and touch & hold an empty space.\n2. Tap Edit (or +) in the top corner and search “Moko”.\n3. Choose Today's Quest, Quick Calm, Daily Quote, Moko Streak, or You're on fire!.")
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.nightMuted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoCard(fill: MokoColor.surface, radius: 22)
    }

    // MARK: - Actions

    private func applyPreset(streakDays: Int, questTitle: String, progress: Double, completed: Bool) {
        let newDashboard = MokoDashboardWidgetSnapshot(
            questTitle: questTitle,
            questCategory: "FRIENDS",
            questIntensity: completed ? "MEDIUM" : "EASY",
            questMinutes: 3,
            questXP: completed ? 150 : 50,
            questProgress: progress,
            isQuestCompleted: completed,
            calmMinutes: 3,
            calmExerciseTitle: "Box Breathing",
            dailyQuote: "One small hello can brighten your whole day.",
            quoteAuthor: "Moko",
            lastUpdated: .now,
            hasData: true
        )
        newDashboard.save()
        dashboard = newDashboard

        let newStreak = MokoStreakWidgetSnapshot(
            currentStreak: streakDays,
            longestStreak: max(streakDays, streak.longestStreak),
            totalActiveDays: max(streakDays, 6),
            lastUpdated: .now,
            week: MokoStreakWidgetSnapshot.load().week,
            hasData: true
        )
        newStreak.save()
        streak = newStreak

        // WidgetCenter reloads every Moko Home Screen widget timeline right away.
        WidgetCenter.shared.reloadAllTimelines()
        statusBanner = "Reloaded all iPhone widgets (\(streakDays)-day streak)."
    }

    private func syncRealAppData() {
        let mission = Quest.todaysMission(from: quests)
        let lastCalm = calmDowns.max(by: { $0.date < $1.date })
        MokoDashboardWidgetSnapshot.sync(
            mission: mission,
            lastCalm: lastCalm,
            quote: "One small hello can brighten your whole day."
        )
        MokoStreakWidgetSnapshot.update(from: activityRecords)
        dashboard = MokoDashboardWidgetSnapshot.load()
        streak = MokoStreakWidgetSnapshot.load()
        WidgetCenter.shared.reloadAllTimelines()
        statusBanner = "Synced live app data to iPhone widgets."
    }
}

private struct LabQuestArc: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let start = CGPoint(x: 6, y: h * 0.72)
            let end = CGPoint(x: w - 6, y: h * 0.72)
            let control = CGPoint(x: w * 0.5, y: -h * 0.25)
            let clamped = min(max(progress, 0.06), 0.96)
            let u = 1 - clamped
            let thumb = CGPoint(
                x: u * u * start.x + 2 * u * clamped * control.x + clamped * clamped * end.x,
                y: u * u * start.y + 2 * u * clamped * control.y + clamped * clamped * end.y
            )

            ZStack {
                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: control)
                }
                .stroke(Color.white.opacity(0.18), style: StrokeStyle(lineWidth: 5, lineCap: .round))

                Path { path in
                    path.move(to: start)
                    path.addQuadCurve(to: end, control: control)
                }
                .trim(from: 0, to: clamped)
                .stroke(MokoColor.sunshine, style: StrokeStyle(lineWidth: 5, lineCap: .round))

                Circle()
                    .fill(Color.white)
                    .frame(width: 11, height: 11)
                    .position(thumb)
            }
        }
    }
}

#Preview {
    NavigationStack {
        WidgetTestLabView()
    }
}
