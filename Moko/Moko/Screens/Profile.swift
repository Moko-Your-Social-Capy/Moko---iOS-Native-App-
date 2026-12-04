//
//  Profile.swift
//  Moko
//
//  The profile tab and everything it opens: stats, achievements, streak,
//  wardrobe, settings, account and delete-account flows. Merged from the
//  former ProfileOverView folder.
//

import ActivityKit
import AVFoundation
import Auth
import Foundation
import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import UserNotifications


// ==========================================================================
// MARK: - ProfileOverView
// ==========================================================================


extension Notification.Name {
    // Posted when a deep link asks the app to open the Streak screen.
    static let openStreakDetail = Notification.Name("moko.openStreakDetail")
}

private typealias Theme = MokoScreenTheme

/// Screen-internal nudges. They describe this one composition rather than a
/// shared design decision, so they stay out of the token registry.
private enum Nudge {
    static let subtitleTop: CGFloat = 3
    static let chipTop: CGFloat = 9
    static let journeyValueTop: CGFloat = 9
    static let journeyValueGap: CGFloat = 7
    static let journeyBarsTop: CGFloat = 11
    static let journeyAxisTop: CGFloat = 6
    static let sectionHeadGap: CGFloat = 10
}

/// Profile is presented as a sheet from the Overview avatar, so the hero owns the
/// header row and the navigation bar stays hidden.
struct ProfileOverView: View {
    // Closes the Profile sheet.
    @Environment(\.dismiss) private var dismiss
    // The phone's "Reduce Motion" setting. When on, numbers appear without counting up.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // @Query reads saved SwiftData rows and redraws this screen when they change.
    @Query private var profiles: [Profile]
    @Query private var calmDowns: [CalmDownModel]
    @Query private var quests: [Quest]
    @Query private var insights: [InsightsModel]
    @Query private var onboardingStates: [OnboardingState]
    @Query private var activityRecords: [ActivityRecord]

    // Goes from 0 to 1 once, so the stat numbers count up from zero.
    @State private var countProgress = 0.0
    // Which tab of the Day / Week / Month control is picked.
    @State private var journeySelection = JourneyRange.week.rawValue
    // The sheet that is open (edit profile or a badge). `nil` means none.
    @State private var activeSheet: ProfileSheet?
    // Accessibility text gets full-width badges so titles never need to shrink.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - Model

    private var profile: Profile? { profiles.first }

    private var displayName: String {
        let name = profile?.username.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "Your profile" : name
    }

    private var handle: String? {
        guard let handle = profile?.handle?.trimmingCharacters(in: .whitespacesAndNewlines),
              !handle.isEmpty else { return nil }
        return handle
    }

    private var xp: Int { profile?.xp ?? 0 }
    // Every 400 XP is one level. `levelXP` is the progress inside the current level.
    private var level: Int { xp / 400 + 1 }
    private var levelXP: Int { xp % 400 }
    
    // Streak stats computed from ActivityRecord rows via StreakService (single source of truth).
    private var streakStats: StreakStats {
        StreakService.shared.stats(from: activityRecords)
    }
    private var streak: Int { streakStats.currentStreak }
    private var longestStreak: Int { streakStats.longestStreak }
    private var totalActiveDays: Int { streakStats.totalActiveDays }

    // Only quests that belong to the person on this phone.
    private var localQuests: [Quest] { quests.filter { $0.ownerID == CurrentUser.localID } }
    private var questsDone: Int { localQuests.filter(\.isCompleted).count }

    private var achievements: [Achievement] {
        Achievement.all(
            profile: profile,
            onboardingCompleted: onboardingStates.contains(where: \.isCompleted),
            quests: localQuests,
            calmDowns: calmDowns,
            insights: insights
        )
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                MokoBackdrop()

                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        hero

                        VStack(spacing: Theme.Space.gapCard) {
                            identityBlock
                            levelProgressCard
                            statsRow
                            journeyCard
                            achievementsSection
                            settingsSection
                        }
                        .padding(.horizontal, Theme.Space.profilePage)
                        // Clearance for the bigger avatar, which overlaps the hero seam.
                        .padding(.top, Theme.Size.avatarExtraLarge / 2 + Theme.Space.s4)
                        .padding(.bottom, Theme.Space.s8)
                    }
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .tint(ProfilePalette.accent)
            // `.task` runs when the screen appears: start the count-up animation.
            .task { animateNumbersOnce() }
            // One `.sheet(item:)` for every sheet: the `switch` picks which screen to show.
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .editProfile:
                    ProfileOverViewEditProfile()
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                case .badge(let achievement):
                    NavigationStack {
                        ProfileOverViewAchievementDetailUnlocked(achievement: achievement)
                    }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                case .streakDetail:
                    NavigationStack {
                        StreakDetailView()
                    }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }
        }
        .preferredColorScheme(nil)
        // Open Streak Detail when a widget/deep link asks for it.
        .onReceive(NotificationCenter.default.publisher(for: .openStreakDetail)) { _ in
            openStreakDetail()
        }
    }

    /// Bigger avatar for the brighter profile section.
    private var avatar: some View {
        MokoProfileAvatar(level: level, photoData: profile?.profileImageData, size: Theme.Size.avatarExtraLarge)
    }

    // MARK: - §3 Hero

    private var hero: some View {
        MokoProfileHero(title: "Profile",
                        onClose: { dismiss() },
                        onOverflow: { activeSheet = .editProfile },
                        height: Theme.Size.heroLarge,
                        avatarSize: Theme.Size.avatarExtraLarge) {
            avatar
        }
    }

    // MARK: - §4 Identity

    private var identityBlock: some View {
        VStack(spacing: 0) {
            Text(displayName)
                .mokoText(Theme.Typeface.profileName)
                .foregroundStyle(Theme.Colors.textTitle)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            // The handle sits under the name; the XP card below now owns the progress story.
            Text(handle.map { "@\($0)" } ?? "Moko member")
                .mokoText(Theme.Typeface.caption)
                .foregroundStyle(Theme.Colors.textBody)
                .padding(.top, Nudge.subtitleTop)

            MokoLevelChip(level: level)
                .padding(.top, Nudge.chipTop)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }

    // MARK: - §5 Level progress

    /// Big total XP, a full level bar, and the exact XP left for the next level.
    private var levelProgressCard: some View {
        MokoLevelProgressCard(
            xp: xp,
            displayXP: animated(xp),
            level: level,
            displayLevelXP: animated(levelXP),
            xpPerLevel: 400
        )
    }

    // MARK: - §6 Stats

    private var statsRow: some View {
        MokoStatsRow(tiles: [
            MokoStat(id: 0,
                     symbol: "flame.fill",
                     value: "\(animated(streak)) days",
                     label: "Day streak",
                     plate: Theme.Colors.ctaAccent.opacity(0.14),
                     tint: Theme.Colors.ctaAccent,
                     fill: Theme.Colors.surfaceWhite,
                     action: { openStreakDetail() }),
            MokoStat(id: 1,
                     symbol: "checkmark.seal.fill",
                     value: "\(animated(questsDone))",
                     label: "Quests done",
                     plate: Theme.Colors.tileLilac,
                     tint: Theme.Colors.dataVioletDeep,
                     fill: Theme.Colors.surfaceWhite),
            MokoStat(id: 2,
                     symbol: "calendar",
                     value: "\(animated(totalActiveDays))",
                     label: "Active days",
                     plate: Theme.Colors.tileCream,
                     tint: Theme.Colors.chartTertiary,
                     fill: Theme.Colors.surfaceLavender)
        ])
    }
    
    @State private var didOpenStreakDetail = false

    private func openStreakDetail() {
        // Prevent duplicate sheet presentations from rapid taps.
        guard !didOpenStreakDetail else { return }
        didOpenStreakDetail = true
        activeSheet = .streakDetail
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 400_000_000)
            didOpenStreakDetail = false
        }
    }

    // MARK: - §7 Journey

    private var journeyRange: JourneyRange { JourneyRange(rawValue: journeySelection) ?? .week }

    private var journeyCard: some View {
        let buckets = journeyBuckets
        let peak = buckets.indices.max { buckets[$0].xp < buckets[$1].xp } ?? 0
        let tallest = max(1, buckets.map(\.xp).max() ?? 1)
        let total = buckets.reduce(0) { $0 + $1.xp }

        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Theme.Space.s3) {
                Text("My Journey")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.Colors.textTitle)

                MokoSegmented(titles: JourneyRange.allCases.map(\.title),
                              selection: $journeySelection)
            }

            HStack(alignment: .firstTextBaseline, spacing: Nudge.journeyValueGap) {
                Text("\(Int(total).formatted()) XP")
                    .mokoText(Theme.Typeface.journeyValue)
                    .foregroundStyle(Theme.Colors.ctaAccent)
                    .contentTransition(.numericText())

                Text(journeyRange.caption)
                    .mokoText(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Colors.textMuted)
                    .lineLimit(1)
            }
            .padding(.top, Nudge.journeyValueTop)

            // Clear Y-axis context for actual XP values.
            HStack {
                Text("XP earned")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textTitle)
                Spacer()
                Text("Peak \(Int(tallest).formatted()) XP")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textBody)
            }
            .padding(.top, 12)

            MokoWeekBars(values: buckets.map { $0.xp / tallest }, peak: peak, barHeight: 148)
                .padding(.top, 8)

            HStack(spacing: MokoWeekBars.spacing) {
                ForEach(buckets) { bucket in
                    Text(axisLabel(for: bucket.start))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.Colors.textTitle.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 8)
            .accessibilityHidden(true)
        }
        .padding(Theme.Space.profileCard)
        .mokoCard(fill: Theme.Colors.surfaceWhite)
        .animation(reduceMotion ? nil : Theme.Motion.tap, value: journeySelection)
        .accessibilityElement(children: .contain)
    }

    /// Readable period labels that match actual streak/XP data buckets.
    private func axisLabel(for start: Date) -> String {
        switch journeyRange {
        case .day:
            return start.formatted(.dateTime.weekday(.narrow))
        case .week:
            return start.formatted(.dateTime.month(.abbreviated).day())
        case .month:
            return start.formatted(.dateTime.month(.abbreviated))
        }
    }

    /// Seven complete periods ending with the current one, oldest first.
    /// Each bucket adds up the XP from quests finished in that day, week or month.
    private var journeyBuckets: [JourneyBucket] {
        let calendar = Calendar.current
        let component = journeyRange.component
        let current = calendar.dateInterval(of: component, for: .now)?.start
            ?? calendar.startOfDay(for: .now)
        let starts: [Date] = (0..<7).reversed().compactMap { offset in
            calendar.date(byAdding: component, value: -offset, to: current)
        }
        let sums = Dictionary(grouping: localQuests.filter(\.isCompleted)) { quest in
            let date = quest.completedAt ?? quest.date
            return calendar.dateInterval(of: component, for: date)?.start
                ?? calendar.startOfDay(for: date)
        }.mapValues { rows in
            rows.reduce(0.0) { $0 + Double($1.awardedXP) }
        }
        return starts.map { JourneyBucket(start: $0, xp: sums[$0] ?? 0) }
    }

    // MARK: - §8 Achievements

    private var badgeColumns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: 140), spacing: Theme.Space.s3)]
    }

    private var achievementsSection: some View {
        VStack(alignment: .leading, spacing: Nudge.sectionHeadGap) {
            HStack(spacing: Theme.Space.s2) {
                Text("Achievements")
                    .mokoText(Theme.Typeface.section)
                    .foregroundStyle(Theme.Colors.textTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: Theme.Space.s2)

                NavigationLink {
                    ProfileOverViewAchievementsList()
                        .toolbar(.hidden, for: .tabBar)
                } label: {
                    Text("View all")
                        .mokoText(Theme.Typeface.caption)
                        .foregroundStyle(Theme.Colors.ctaAccent)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                }
                .accessibilityLabel("View all achievements")
            }

            // Let larger cards wrap instead of squeezing four badge names into one row.
            LazyVGrid(columns: badgeColumns, spacing: Theme.Space.s3) {
                ForEach(chips) { chip in
                    Button {
                        activeSheet = .badge(chip.achievement)
                    } label: {
                        MokoAchievementChip(symbol: chip.achievement.symbol,
                                            title: chip.achievement.title,
                                            plate: chip.plate,
                                            tint: chip.tint,
                                            locked: !chip.achievement.unlocked)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(chip.achievement.title), \(chip.achievement.unlocked ? "earned" : "locked") badge")
                }
            }
        }
    }

    /// Three most recent badges plus the next one still locked, so the row always
    /// shows something to reach for.
    private var chips: [AchievementChipItem] {
        var picked = Array(achievements.filter(\.unlocked).sorted { $0.id > $1.id }.prefix(3))
        if let locked = achievements.first(where: { !$0.unlocked }) {
            picked.append(locked)
        }
        let plates = [Theme.Colors.tileSage,
                      Theme.Colors.tileLilac,
                      Theme.Colors.tileCream,
                      Theme.Colors.tileSage]
        let tints = [Theme.Colors.forest,
                     Theme.Colors.dataVioletDeep,
                     Theme.Colors.forest,
                     Theme.Colors.forest]
        return picked.enumerated().map { index, achievement in
            AchievementChipItem(achievement: achievement,
                                plate: plates[index % plates.count],
                                tint: tints[index % tints.count])
        }
    }

    // MARK: - §9 Settings

    private var settingsSection: some View {
        VStack(spacing: Theme.Space.s3) {
            settingsRow("Settings & preferences", symbol: "gearshape") {
                ProfileSettingsView()
            }
            settingsRow("Moko’s wardrobe", symbol: "tshirt") {
                MokoWardrobeView(level: level)
            }
            settingsRow("Account & data", symbol: "person.crop.circle") {
                ProfileOverViewAccountAndData()
            }
        }
    }

    /// One settings row that opens `destination` when tapped.
    /// `Destination` is a generic, so each row can open a different screen without `AnyView`.
    private func settingsRow<Destination: View>(
        _ title: String,
        symbol: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
                // Profile hides its own bar, but its detail screens need a Back button.
                .toolbar(.visible, for: .navigationBar)
        } label: {
            MokoSettingRow(symbol: symbol, title: title)
                .mokoCard(fill: Theme.Card.fill, radius: Theme.Radius.chip)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    // MARK: - Numbers

    /// The number to show right now while counting up (e.g. 50% of 120 = 60).
    private func animated(_ value: Int) -> Int {
        Int((Double(value) * countProgress).rounded())
    }

    /// Counts the numbers up only the first time Profile opens in this app session.
    private func animateNumbersOnce() {
        guard !ProfileSessionAnimation.didAnimateNumbers else {
            countProgress = 1
            return
        }
        ProfileSessionAnimation.didAnimateNumbers = true
        guard !reduceMotion else {
            countProgress = 1
            return
        }
        withAnimation(Theme.Motion.tap) { countProgress = 1 }
    }
}

// MARK: - Data

/// The Day / Week / Month choice for the "My Journey" chart.
private enum JourneyRange: Int, CaseIterable, Identifiable {
    case day, week, month

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        }
    }

    var caption: String {
        switch self {
        case .day: "last 7 days"
        case .week: "last 7 weeks"
        case .month: "last 7 months"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
    }
}

/// One bar in the chart: when the period starts and how much XP was earned.
private struct JourneyBucket: Identifiable {
    let start: Date
    let xp: Double
    var id: Date { start }
}

private struct AchievementChipItem: Identifiable {
    let achievement: Achievement
    let plate: Color
    let tint: Color
    var id: Int { achievement.id }
}

/// The sheets Profile can open. `Identifiable` is needed for `.sheet(item:)`.
private enum ProfileSheet: Identifiable {
    case editProfile
    case badge(Achievement)
    case streakDetail

    var id: String {
        switch self {
        case .editProfile: "edit-profile"
        case .badge(let achievement): "badge-\(achievement.id)"
        case .streakDetail: "streak-detail"
        }
    }
}

/// Remembers (until the app is closed) that the numbers already counted up once.
@MainActor
private enum ProfileSessionAnimation {
    static var didAnimateNumbers = false
}

// MARK: - Palette

/// The profile cluster's shared palette. Remapped onto the theme so every screen
/// pushed from here — edit, wardrobe, badges, settings, legal — re-skins at once.
enum ProfilePalette {
    static let background = MokoScreenTheme.Colors.canvasTop
    static let grouped = MokoScreenTheme.Colors.cream
    static let text = MokoScreenTheme.Colors.textTitle
    static let secondary = MokoScreenTheme.Colors.textBody
    static let accent = MokoScreenTheme.Colors.sage
    static let lime = MokoScreenTheme.Colors.tileCream
    static let success = MokoScreenTheme.Colors.forest
    static let error = MokoScreenTheme.Colors.error
}

#Preview {
    ProfileOverView()
        .modelContainer(for: [Profile.self, Quest.self, CalmDownModel.self, InsightsModel.self, OnboardingState.self], inMemory: true)
}

#Preview("Profile — Larger Text") {
    ProfileOverView()
        .environment(\.dynamicTypeSize, .accessibility3)
        .modelContainer(for: [Profile.self, Quest.self, CalmDownModel.self, InsightsModel.self, OnboardingState.self], inMemory: true)
}

// ==========================================================================
// MARK: - SettingsRowComponents
// ==========================================================================


/// One "label … value" row. Green means access is allowed, red means it is not.
struct SettingsStatusRow: View {
    let title: String
    let value: String
    let isGood: Bool

    var body: some View {
        LabeledContent(title) {
            Text(value)
                .foregroundStyle(isGood ? MokoScreenTheme.Colors.forest : MokoScreenTheme.Colors.error)
        }
    }
}

/// The wheel sheet used to pick the daily reminder time.
struct SettingsReminderTimeSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onSave: (Date) -> Void

    // The value the wheel is showing right now.
    @State private var time: Date

    init(initialTime: Date, onSave: @escaping (Date) -> Void) {
        _time = State(initialValue: initialTime)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                DatePicker("Reminder time", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxHeight: 200)

                Text("Moko will remind you every day at \(time.formatted(date: .omitted, time: .shortened)).")
                    .font(.body)
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Spacer()

                Button {
                    onSave(time)
                    dismiss()
                } label: {
                    Text("Save")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(MokoScreenTheme.Colors.ctaAccent)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .padding(.top, 32)
            .background(MokoBackdrop())
            .navigationTitle("Reminder Time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationCornerRadius(24)
    }
}

extension UNNotificationSetting {
    /// Turns an Apple setting into "Banners on" or "Banners off".
    func title(_ name: String) -> String {
        switch self {
        case .enabled:
            return "\(name) on"
        case .disabled:
            return "\(name) off"
        case .notSupported:
            return "\(name) unavailable"
        @unknown default:
            return name
        }
    }
}

// ==========================================================================
// MARK: - ProfileSettingsAccountSections
// ==========================================================================


/// Account info, sign out and account deletion.
struct SettingsAccountSection: View {
    @Environment(\.endSession) private var endSession

    @State private var showSignOut = false

    var body: some View {
        Section("Account") {
            NavigationLink {
                ProfileOverViewAccountAndData()
            } label: {
                Label("Account & Data", systemImage: "person.crop.circle")
            }

            Button(role: .destructive) {
                showSignOut = true
            } label: {
                Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                    .labelStyle(MokoSettingsLabelStyle(isDestructive: true))
            }
            .alert("Sign out of Moko?", isPresented: $showSignOut) {
                Button("Cancel", role: .cancel) {}
                Button("Sign Out", role: .destructive) {
                    Task { try? await AuthService().signOut() }
                    endSession?(.signOut)
                }
            } message: {
                Text("Your progress will stay on this device.")
            }

            NavigationLink {
                ProfileOverViewDeleteAccountConfirm()
            } label: {
                Label("Delete Account", systemImage: "trash")
                    .labelStyle(MokoSettingsLabelStyle(isDestructive: true))
            }
        }
        .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
    }
}

/// The project ships its legal text inside the app, so these open the local
/// pages instead of guessing at a website address.
struct SettingsLegalSection: View {
    var body: some View {
        Section("Terms & privacy") {
            NavigationLink {
                ProfileOverViewTerms()
            } label: {
                Label("Terms and Conditions", systemImage: "doc.text")
            }

            NavigationLink {
                ProfileOverViewPrivacyPolicy()
            } label: {
                Label("Privacy Policy", systemImage: "hand.raised")
            }

            NavigationLink {
                ProfileOverViewPrivacy()
            } label: {
                Label("App permissions & data", systemImage: "lock.shield")
            }
        }
        .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
    }
}

struct SettingsAboutSection: View {
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    var body: some View {
        Section("About") {
            LabeledContent("App Version", value: appVersion)
            LabeledContent("Build Number", value: buildNumber)
        }
        .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
    }
}

// ==========================================================================
// MARK: - ProfileSettingsLiveActivitySection
// ==========================================================================


struct SettingsLiveActivitySection: View {
    @Environment(\.openURL) private var openURL

    @State private var settings = SettingsStore.shared

    var body: some View {
        Section {
            SettingsStatusRow(
                title: "Device support",
                value: settings.liveActivities.isDeviceSupported ? "Supported" : "Not supported",
                isGood: settings.liveActivities.isDeviceSupported
            )

            SettingsStatusRow(
                title: "Live Activities",
                value: settings.liveActivities.areActivitiesEnabled ? "On" : "Off",
                isGood: settings.liveActivities.areActivitiesEnabled
            )

            if settings.liveActivities.isActive {
                SettingsStatusRow(title: "Current activity", value: "Running", isGood: true)

                Button("Update Live Activity") {
                    Task { await settings.liveActivities.update() }
                }
                Button("End Live Activity", role: .destructive) {
                    Task { await settings.liveActivities.end() }
                }
            } else if settings.liveActivities.areActivitiesEnabled && settings.liveActivities.isDeviceSupported {
                Button("Start Live Activity") {
                    settings.liveActivities.start()
                }
            }

            if settings.liveActivities.isDeviceSupported && !settings.liveActivities.areActivitiesEnabled {
                Button("Open iOS Settings") { openAppSettings() }
            }

            if let message = settings.liveActivities.statusMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
            }
        } header: {
            Text("Live Activities")
        } footer: {
            Text("iOS controls this permission; Moko cannot switch it on. The Dynamic Island appears only on supported iPhone models and when iOS chooses to present the activity.")
        }
        .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
    }

    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

// ==========================================================================
// MARK: - ProfileSettingsPermissionSections
// ==========================================================================


// MARK: - Notifications

struct SettingsNotificationsSection: View {
    @Environment(\.openURL) private var openURL

    @State private var settings = SettingsStore.shared
    @State private var showingTimePicker = false
    @State private var tempTime = Date()
    @State private var showingDeniedAlert = false

    private let calendar = Calendar.current

    var body: some View {
        Section {
            SettingsStatusRow(
                title: "Permission",
                value: settings.notificationStatusLabel,
                isGood: settings.notificationStatus.allowsNotifications
            )

            if let delivery = deliveryLabel {
                SettingsStatusRow(
                    title: "Delivery",
                    value: delivery,
                    isGood: settings.notificationsDeliverNormally
                )
            }

            if settings.notificationStatus == .notDetermined {
                Button("Allow notifications") {
                    // Ask only because the person tapped this row.
                    Task { await settings.requestNotificationPermission() }
                }
            }

            if settings.notificationStatus == .denied || !settings.notificationsDeliverNormally {
                Button("Open notification settings") { openNotificationSettings() }
            }

            Toggle("Daily reminder", isOn: reminderBinding)
                .alert("Notifications are off", isPresented: $showingDeniedAlert) {
                    Button("Cancel", role: .cancel) {}
                    Button("Open iOS Settings") { openNotificationSettings() }
                } message: {
                    Text("Turn on notifications for Moko in iOS Settings, then come back and enable the reminder.")
                }

            Button {
                tempTime = calendar.date(
                    bySettingHour: settings.reminderHour,
                    minute: settings.reminderMinute,
                    second: 0,
                    of: .now
                ) ?? .now
                showingTimePicker = true
            } label: {
                HStack {
                    Text("Reminder time")
                    Spacer()
                    Text(settings.reminderTimeLabel)
                        .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                }
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $showingTimePicker) {
                SettingsReminderTimeSheet(initialTime: tempTime) { date in
                    let parts = calendar.dateComponents([.hour, .minute], from: date)
                    Task {
                        await settings.setReminderTime(
                            hour: parts.hour ?? 9,
                            minute: parts.minute ?? 0
                        )
                    }
                }
            }

            if settings.hasPendingReminder {
                Label("Reminder scheduled", systemImage: "checkmark.circle")
                    .font(.subheadline)
                    .foregroundStyle(MokoScreenTheme.Colors.forest)
            }
        } header: {
            Text("Notifications")
        } footer: {
            if let message = settings.notificationMessage {
                Text(message)
            } else {
                Text("Moko asks for notification access only when you turn on a reminder or tap Allow.")
            }
        }
        .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
    }

    /// Turning the switch on asks for permission; turning it off cancels the reminder.
    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { settings.remindersEnabled },
            set: { wantsReminder in
                if wantsReminder {
                    if settings.notificationStatus == .denied {
                        showingDeniedAlert = true
                    } else {
                        Task { await settings.enableReminders() }
                    }
                } else {
                    settings.disableReminders()
                }
            }
        )
    }

    /// "Banners on · Sounds on · Badges off" from the real notification settings.
    private var deliveryLabel: String? {
        guard settings.notificationStatus != .notDetermined,
              let notificationSettings = settings.notificationSettings else { return nil }
        return [
            notificationSettings.alertSetting.title("Banners"),
            notificationSettings.soundSetting.title("Sounds"),
            notificationSettings.badgeSetting.title("Badges")
        ].joined(separator: " · ")
    }

    private func openNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            openURL(url)
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

// MARK: - Microphone

struct SettingsMicrophoneSection: View {
    @Environment(\.openURL) private var openURL

    @State private var settings = SettingsStore.shared

    var body: some View {
        Section {
            SettingsStatusRow(
                title: "Status",
                value: settings.microphoneStatusLabel,
                isGood: settings.microphoneStatus == .granted
            )

            switch settings.microphoneStatus {
            case .undetermined:
                Button("Allow microphone") {
                    Task { await settings.requestMicrophonePermission() }
                }
            case .denied:
                Button("Open iOS Settings") { openAppSettings() }
            case .granted:
                EmptyView()
            @unknown default:
                EmptyView()
            }
        } header: {
            Text("Microphone")
        } footer: {
            if let message = settings.microphoneMessage {
                Text(message)
            } else {
                Text("Used only when you record a voice reflection in a debrief. Text reflections never need it.")
            }
        }
        .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
    }

    /// Opens Moko's page in the Settings app for this permission.
    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

// MARK: - Camera

struct SettingsCameraSection: View {
    @Environment(\.openURL) private var openURL

    @State private var settings = SettingsStore.shared

    var body: some View {
        Section {
            SettingsStatusRow(
                title: "Status",
                value: settings.cameraStatusLabel,
                isGood: settings.cameraStatus == .authorized
            )

            switch settings.cameraStatus {
            case .notDetermined:
                Button("Allow camera") {
                    Task { await settings.requestCameraPermission() }
                }
            case .denied, .restricted:
                Button("Open iOS Settings") { openAppSettings() }
            case .authorized:
                EmptyView()
            @unknown default:
                EmptyView()
            }
        } header: {
            Text("Camera")
        } footer: {
            if let message = settings.cameraMessage {
                Text(message)
            } else {
                Text("Used only for the live front-camera preview in Mirror Reflection. Nothing is recorded or saved.")
            }
        }
        .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
    }

    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

// ==========================================================================
// MARK: - ProfileSettingsView
// ==========================================================================


// MARK: - Shared styling for every settings screen

private struct MokoSettingsListStyle: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content
            .listStyle(.insetGrouped)
            .labelStyle(MokoSettingsLabelStyle())
            .environment(\.defaultMinListRowHeight, 60)
            .foregroundStyle(MokoScreenTheme.Colors.textTitle)
            .scrollContentBackground(.hidden)
            .background(MokoBackdrop())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar(.visible, for: .navigationBar)
            .tint(MokoScreenTheme.Colors.ctaAccent)
    }
}

private extension View {
    func mokoSettingsList(title: String) -> some View {
        modifier(MokoSettingsListStyle(title: title))
    }
}

// MARK: - Top level

struct ProfileSettingsView: View {

    var body: some View {
        List {
            Section {
                NavigationLink {
                    AppearanceSettingsView()
                } label: {
                    Label("Theme & Appearance", systemImage: "paintpalette")
                }

                NavigationLink {
                    AccountSettingsView()
                } label: {
                    Label("Account", systemImage: "person.crop.circle")
                }

                NavigationLink {
                    PermissionsSettingsView()
                } label: {
                    Label("Permissions", systemImage: "hand.raised")
                }

                NavigationLink {
                    AboutAndLegalSettingsView()
                } label: {
                    Label("About & Legal", systemImage: "info.circle")
                }
            }
            .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
        }
        .mokoSettingsList(title: "Settings")
    }
}

// MARK: - Account (sign out + delete account live here now)

struct AccountSettingsView: View {

    var body: some View {
        List {
            SettingsAccountSection()
        }
        .mokoSettingsList(title: "Account")
    }
}

// MARK: - Permissions (toggles only)

enum PermissionState {
    case notDetermined, allowed, denied
}

@MainActor
@Observable
final class PermissionsModel {

    var notifications: PermissionState = .notDetermined
    var microphone: PermissionState = .notDetermined
    var camera: PermissionState = .notDetermined
    var liveActivities: PermissionState = .notDetermined

    // Reading only: this never shows a permission popup.
    func refresh() async {
        let notif = await UNUserNotificationCenter.current().notificationSettings()
        switch notif.authorizationStatus {
        case .notDetermined: notifications = .notDetermined
        case .denied: notifications = .denied
        default: notifications = .allowed   // authorized, provisional, ephemeral
        }

        switch AVAudioApplication.shared.recordPermission {
        case .undetermined: microphone = .notDetermined
        case .granted: microphone = .allowed
        default: microphone = .denied
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: camera = .notDetermined
        case .authorized: camera = .allowed
        default: camera = .denied
        }

        // Live Activities can't be requested, only enabled in iOS Settings.
        liveActivities = ActivityAuthorizationInfo().areActivitiesEnabled ? .allowed : .denied
    }

    func requestNotifications() async {
        _ = try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .badge, .sound])
        await refresh()
    }

    func requestMicrophone() async {
        _ = await AVAudioApplication.requestRecordPermission()
        await refresh()
    }

    func requestCamera() async {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        await refresh()
    }
}

/// A real toggle for an iOS permission.
/// - Off → On, never asked: shows the system popup.
/// - Any other flip: iOS doesn't let apps grant or revoke on their own,
///   so it opens this app's page in iOS Settings.
private struct PermissionToggleRow: View {
    let title: String
    let icon: String
    let state: PermissionState
    var canRequest: Bool = true
    let request: () async -> Void

    var body: some View {
        Toggle(isOn: Binding(
            get: { state == .allowed },
            set: { _ in
                Task {
                    if state == .notDetermined && canRequest {
                        await request()
                    } else {
                        openAppSettings()
                    }
                }
            }
        )) {
            Label(title, systemImage: icon)
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

struct PermissionsSettingsView: View {

    // Tells us when the app comes back after the person changed a permission.
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = PermissionsModel()

    var body: some View {
        List {
            Section {
                PermissionToggleRow(
                    title: "Notifications",
                    icon: "bell",
                    state: model.notifications,
                    request: model.requestNotifications
                )
                PermissionToggleRow(
                    title: "Microphone",
                    icon: "mic",
                    state: model.microphone,
                    request: model.requestMicrophone
                )
                PermissionToggleRow(
                    title: "Camera",
                    icon: "camera",
                    state: model.camera,
                    request: model.requestCamera
                )
                PermissionToggleRow(
                    title: "Live Activities",
                    icon: "platter.filled.top.iphone",
                    state: model.liveActivities,
                    canRequest: false,
                    request: {}
                )
            } footer: {
                Text("If a permission was already answered, iOS only lets you change it in Settings, so the toggle opens it for you.")
            }
            .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
        }
        .mokoSettingsList(title: "Permissions")
        .task { await model.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refresh() } }
        }
    }
}

// MARK: - About & Legal

struct AboutAndLegalSettingsView: View {

    var body: some View {
        List {
            SettingsLegalSection()
            SettingsAboutSection()
        }
        .mokoSettingsList(title: "About & Legal")
    }
}

#Preview {
    NavigationStack { ProfileSettingsView() }
}

#Preview("Permissions") {
    NavigationStack { PermissionsSettingsView() }
}

#Preview("Account") {
    NavigationStack { AccountSettingsView() }
}

// ==========================================================================
// MARK: - SettingsOverview
// ==========================================================================


struct ProfileOverViewSettingsOverview: View {
    // SwiftUI's way to open a link (a website or the Settings app).
    @Environment(\.openURL) private var openURL
    @Environment(\.mokoTheme) private var theme

    var body: some View {
        List {
            // Appearance: pick theme and light/dark mode (saved on device).
            Section {
                NavigationLink {
                    AppearanceSettingsView()
                } label: {
                    Label("Theme & Appearance", systemImage: "paintpalette")
                }
            }
           

            Section {
                NavigationLink {
                    ProfileOverViewAccountAndData()
                } label: {
                    Label("Account & Data", systemImage: "person.crop.circle")
                }
            } header: {
                sectionTitle("Account")
            }
            .listRowBackground(theme.colors.cardSurface)

            Section {
                NavigationLink {
                    ProfileOverViewNotifications()
                } label: {
                    Label("Reminders & Notifications", systemImage: "bell")
                }
            } header: {
                sectionTitle("Reminders")
            }
            .listRowBackground(theme.colors.cardSurface)

            Section {
                NavigationLink {
                    MicrophonePermissionView()
                } label: {
                    Label("Microphone", systemImage: "mic")
                }
                Button {
                    // Open existing permission choices without requesting any new access.
                    if let url = mokoOpenAppSettingsURL() { openURL(url) }
                } label: {
                    Label("Manage Permissions", systemImage: "lock")
                }
            } header: {
                sectionTitle("Permissions")
            } footer: {
                Text("Access is requested only when a supported feature needs it.")
                    .foregroundStyle(theme.colors.secondaryText)
            }
            .listRowBackground(theme.colors.cardSurface)

            Section {
                NavigationLink {
                    ProfileOverViewPrivacyPolicy()
                } label: {
                    Label("Privacy Policy", systemImage: "hand.raised")
                }
                NavigationLink {
                    ProfileOverViewTerms()
                } label: {
                    Label("Terms of Use", systemImage: "doc.text")
                }
                NavigationLink {
                    ProfileOverViewPrivacy()
                } label: {
                    Label("Data we collect", systemImage: "list.bullet.rectangle")
                }
                NavigationLink {
                    ProfileOverViewDeleteAccountConfirm()
                } label: {
                    Label("Delete Account", systemImage: "trash")
                        .labelStyle(MokoSettingsLabelStyle(isDestructive: true))
                }
            } header: {
                sectionTitle("Privacy and legal")
            }
            .listRowBackground(theme.colors.cardSurface)

            Section {
                NavigationLink {
                    ProfileOverViewHelpSupport()
                } label: {
                    Label("Help and Support", systemImage: "questionmark.circle")
                }
                NavigationLink {
                    ProfileOverViewAboutMoko()
                } label: {
                    Label("About Moko", systemImage: "info.circle")
                }
            } header: {
                sectionTitle("Support")
            }
            .listRowBackground(theme.colors.cardSurface)
        }
        .listStyle(.insetGrouped)
        .labelStyle(MokoSettingsLabelStyle())
        .foregroundStyle(theme.colors.primaryText)
        // Larger rows stay easy to find and grow further when text needs to wrap.
        .environment(\.defaultMinListRowHeight, 72)
        .scrollContentBackground(.hidden)
        .background(MokoBackdrop())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .tint(theme.colors.ctaAccent)
    }

    private func sectionTitle(_ text: String) -> some View {
        // Section titles must stay readable in dark mode.
        Text(text)
            .foregroundStyle(theme.colors.secondaryText)
    }
}

#Preview {
    NavigationStack { ProfileOverViewSettingsOverview() }
}

#Preview("Settings — Larger Text") {
    NavigationStack { ProfileOverViewSettingsOverview() }
        .environment(\.dynamicTypeSize, .accessibility3)
}

// ==========================================================================
// MARK: - AppearanceSettingsView
// ==========================================================================


struct AppearanceSettingsView: View {
    @Environment(MokoThemeManager.self) private var manager
    @Environment(\.mokoTheme) private var theme

    var body: some View {
        @Bindable var manager = manager
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                appearanceSection
                fontSection
                themesSection
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .padding(.vertical, 20)
        }
        .background(MokoBackdrop())
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Appearance")
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(theme.colors.headingText)

            Picker("Appearance", selection: Bindable(manager).appearanceMode) {
                ForEach(MokoAppearanceMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text("Choose whether MOKO follows your device or uses light or dark.")
                .font(.footnote)
                .foregroundStyle(theme.colors.secondaryText)
        }
        .padding(16)
        .background(theme.colors.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(theme.colors.cardBorder, lineWidth: 1)
        )
    }

    private var fontSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Font")
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(theme.colors.headingText)

            Picker("Font", selection: Bindable(manager).fontOption) {
                ForEach(MokoFontOption.allCases) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.segmented)

            Text("Pick a text style for MOKO.")
                .font(.footnote)
                .foregroundStyle(theme.colors.secondaryText)
        }
        .padding(16)
        .background(theme.colors.cardSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(theme.colors.cardBorder, lineWidth: 1)
        )
    }

    private var themesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Theme")
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(theme.colors.headingText)

            VStack(spacing: 12) {
                ForEach(MokoThemeID.allCases) { id in
                    themeRow(for: id)
                }
            }
        }
    }

    private func themeRow(for id: MokoThemeID) -> some View {
        let isSelected = manager.selectedTheme == id
        let preview = MokoThemePalette.colors(for: id, dark: theme.isDark)

        return Button {
            withAnimation(MokoScreenTheme.Motion.tap) {
                manager.selectedTheme = id
            }
        } label: {
            HStack(spacing: 14) {
                // Mini preview swatches showing the theme identity.
                HStack(spacing: 6) {
                    Circle().fill(preview.primaryButton).frame(width: 18, height: 18)
                    Circle().fill(preview.ctaAccent).frame(width: 18, height: 18)
                    Circle().fill(preview.missionAccent).frame(width: 18, height: 18)
                }
                .padding(10)
                .background(preview.backgroundGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(id.displayName)
                        .font(.system(size: 17, weight: .semibold, design: manager.fontOption.design))
                        .foregroundStyle(theme.colors.primaryText)
                    Text(id.subtitle)
                        .font(.footnote)
                        .foregroundStyle(theme.colors.secondaryText)
                        .lineLimit(2)
                }

                Spacer()

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(theme.colors.ctaAccent)
                        .font(.system(size: 22))
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(theme.colors.cardSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(isSelected ? theme.colors.ctaAccent : theme.colors.cardBorder, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// ==========================================================================
// MARK: - AccountAndData
// ==========================================================================


struct ProfileOverViewAccountAndData: View {
    // A shortcut from the app's root to log the user out and go back to the start.
    @Environment(\.endSession) private var endSession

    // @Query reads saved SwiftData records and keeps the list up to date by itself.
    // We need every kind of record so the export contains all of the user's data.
    @Query private var profiles: [Profile]
    @Query private var quests: [Quest]
    @Query private var calmSessions: [CalmDownModel]
    @Query private var insights: [InsightsModel]
    @Query private var responses: [OnboardingResponse]

    // The sign-in email shown at the top. Starts as a placeholder until we ask Supabase.
    @State private var email = "Loading account…"
    // True while we wait for Supabase, so a small spinner shows.
    @State private var isLoadingAccount = true
    // Opens the "Sign out?" alert.
    @State private var showSignOut = false
    // Opens the Edit Profile sheet.
    @State private var showEditProfile = false

    /// All of the user's data as pretty JSON text, ready to share.
    private var exportJSON: String {
        // Turns a date into standard text like "2026-11-14T09:30:00Z".
        let iso = ISO8601DateFormatter()
        let payload: [String: Any] = [
            "exportedAt": iso.string(from: .now),
            "profile": profiles.first.map {
                ["displayName": $0.username, "username": $0.handle ?? "", "ageRange": $0.ageRange ?? "",
                 "xp": $0.xp, "currentStreak": $0.currentStreak, "longestStreak": $0.longestStreak] as [String: Any]
            } ?? [:],
            "quests": quests.map {
                ["title": $0.title, "notes": $0.notes, "category": $0.category.rawValue,
                 "date": iso.string(from: $0.date), "completed": $0.isCompleted,
                 "completedAt": $0.completedAt.map { iso.string(from: $0) } ?? "",
                 "xp": $0.awardedXP] as [String: Any]
            },
            "calmSessions": calmSessions.map {
                ["title": $0.exerciseTitle, "seconds": $0.exerciseTime,
                 "date": iso.string(from: $0.date)] as [String: Any]
            },
            "scores": insights.map {
                ["courage": $0.courage, "clarity": $0.clarity, "presence": $0.presence,
                 "warmth": $0.warmth, "date": iso.string(from: $0.date)] as [String: Any]
            },
            "onboardingResponses": responses.map { ["questionID": $0.questionID, "response": $0.userResponse] }
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    var body: some View {
        List {
            Section("Account") {
                LabeledContent("Sign-in method") {
                    HStack(spacing: 8) {
                        if isLoadingAccount {
                            MokoLoadingView()
                                .frame(width: 28, height: 28)
                        }
                        Text(email)
                    }
                }
                Button {
                    showEditProfile = true
                } label: {
                    Label("Edit Profile", systemImage: "person")
                }
            }
            .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
            Section {
                // ShareLink opens Apple's share sheet (AirDrop, Files, Mail…) with the JSON text.
                ShareLink(item: exportJSON) {
                    Label("Export my data", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("Your export contains your profile, quests, scores, calm sessions and onboarding answers.")
            }
            .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
            Section {
                Button(role: .destructive) { showSignOut = true } label: {
                    Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                        .labelStyle(MokoSettingsLabelStyle(isDestructive: true))
                }
                NavigationLink {
                    ProfileOverViewDeleteAccountConfirm()
                } label: {
                    Label("Delete Account", systemImage: "trash")
                        .labelStyle(MokoSettingsLabelStyle(isDestructive: true))
                }
            } footer: {
                Text("Deleting your account removes your data from the service and this device.")
            }
            .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
        }
        .listStyle(.insetGrouped)
        .labelStyle(MokoSettingsLabelStyle())
        // Keep account actions as easy to read and tap as the main Settings rows.
        .environment(\.defaultMinListRowHeight, 72)
        .foregroundStyle(MokoScreenTheme.Colors.textTitle)
        .scrollContentBackground(.hidden)
        .background(MokoBackdrop())
        .navigationTitle("Account & Data")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        // `.task` runs when the screen appears: ask Supabase who is signed in.
        .task {
            // `defer` runs at the very end, even if the lookup fails, so the spinner always stops.
            defer { isLoadingAccount = false }
            if let user = try? await AuthService().getCurrentUser() {
                email = user.email ?? "Signed in"
            } else {
                email = profiles.first?.username ?? "On this device"
            }
        }
        .sheet(isPresented: $showEditProfile) {
            ProfileOverViewEditProfile()
        }
        .alert("Sign out of Moko?", isPresented: $showSignOut) {
            Button("Cancel", role: .cancel) {}
            Button("Sign Out", role: .destructive) {
                // Sign out on the server in the background, and leave this screen right away.
                Task { try? await AuthService().signOut() }
                endSession?(.signOut)
            }
        } message: {
            Text("Your progress will stay on this device.")
        }
        .tint(MokoScreenTheme.Colors.ctaAccent)
    }
}

#Preview {
    NavigationStack { ProfileOverViewAccountAndData() }
        .modelContainer(for: [Profile.self, Quest.self, CalmDownModel.self, InsightsModel.self, OnboardingResponse.self], inMemory: true)
}

// ==========================================================================
// MARK: - Notifications
// ==========================================================================


struct ProfileOverViewNotifications: View {

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    @State private var settings = SettingsStore.shared
    @State private var showingTimePicker = false
    @State private var tempTime = Date()
    @State private var showingDeniedAlert = false

    private let calendar = Calendar.current

    var body: some View {
        List {
            Section {
                LabeledContent("Permission") {
                    Text(settings.notificationStatusLabel)
                        .foregroundStyle(settings.notificationStatus.allowsNotifications
                                         ? MokoScreenTheme.Colors.forest
                                         : MokoScreenTheme.Colors.error)
                }

                if let delivery = deliveryLabel {
                    LabeledContent("Delivery") {
                        Text(delivery)
                            .foregroundStyle(settings.notificationsDeliverNormally
                                             ? MokoScreenTheme.Colors.forest
                                             : MokoScreenTheme.Colors.error)
                    }
                }

                if settings.notificationStatus == .notDetermined {
                    Button("Allow notifications") {
                        Task { await settings.requestNotificationPermission() }
                    }
                }

                if settings.notificationStatus == .denied || !settings.notificationsDeliverNormally {
                    Button("Open notification settings") { openNotificationSettings() }
                }
            } header: {
                Text("Notifications")
            } footer: {
                if let message = settings.notificationMessage {
                    Text(message)
                }
            }

            Section {
                Toggle("Daily reminder", isOn: reminderBinding)

                Button {
                    tempTime = calendar.date(
                        bySettingHour: settings.reminderHour,
                        minute: settings.reminderMinute,
                        second: 0,
                        of: .now
                    ) ?? .now
                    showingTimePicker = true
                } label: {
                    HStack {
                        Text("Reminder time")
                        Spacer()
                        Text(settings.reminderTimeLabel)
                            .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                    }
                }
                .buttonStyle(.plain)

                if settings.hasPendingReminder {
                    Label("Reminder scheduled", systemImage: "checkmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(MokoScreenTheme.Colors.forest)
                }
            } header: {
                Text("Daily reminder")
            } footer: {
                Text("Moko asks for notification access only when you turn on a reminder or tap Allow.")
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListRowHeight, 60)
        .tint(MokoScreenTheme.Colors.ctaAccent)
        .scrollContentBackground(.hidden)
        .background(MokoBackdrop())
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .task { await settings.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await settings.refresh() }
            }
        }
        .sheet(isPresented: $showingTimePicker) { timePickerSheet }
        .alert("Notifications are off", isPresented: $showingDeniedAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Open iOS Settings") { openNotificationSettings() }
        } message: {
            Text("Turn on notifications for Moko in iOS Settings, then come back and enable the reminder.")
        }
    }

    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { settings.remindersEnabled },
            set: { wantsReminder in
                if wantsReminder {
                    if settings.notificationStatus == .denied {
                        showingDeniedAlert = true
                    } else {
                        Task { await settings.enableReminders() }
                    }
                } else {
                    settings.disableReminders()
                }
            }
        )
    }

    private var deliveryLabel: String? {
        guard settings.notificationStatus != .notDetermined,
              let notificationSettings = settings.notificationSettings else { return nil }
        return [
            notificationSettings.alertSetting.title("Banners"),
            notificationSettings.soundSetting.title("Sounds"),
            notificationSettings.badgeSetting.title("Badges")
        ].joined(separator: " · ")
    }

    private var timePickerSheet: some View {
        NavigationStack {
            VStack(spacing: 24) {
                DatePicker("Reminder time", selection: $tempTime, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxHeight: 200)

                Text("Moko will remind you every day at \(tempTime.formatted(date: .omitted, time: .shortened)).")
                    .font(.body)
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                Spacer()

                Button {
                    let parts = calendar.dateComponents([.hour, .minute], from: tempTime)
                    showingTimePicker = false
                    Task {
                        await settings.setReminderTime(
                            hour: parts.hour ?? 9,
                            minute: parts.minute ?? 0
                        )
                    }
                } label: {
                    Text("Save")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(MokoScreenTheme.Colors.ctaAccent)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .padding(.top, 32)
            .background(MokoBackdrop())
            .navigationTitle("Reminder Time")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { showingTimePicker = false }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationCornerRadius(24)
    }

    private func openNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            openURL(url)
        } else if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }
}

#Preview {
    NavigationStack { ProfileOverViewNotifications() }
}

#Preview("Notifications — Larger Text") {
    NavigationStack { ProfileOverViewNotifications() }
        .environment(\.dynamicTypeSize, .accessibility3)
}

// ==========================================================================
// MARK: - SettingsInfoScreens
// ==========================================================================


// MARK: - Shared style

/// The colours used by every screen in this file.
private enum InfoTheme {
    static let screenBg = MokoScreenTheme.Colors.lightSage
    static let deepGreen = MokoScreenTheme.Colors.ctaAccent
    static let cream = MokoScreenTheme.Colors.surfaceLavender
    static let ink = MokoScreenTheme.Colors.textTitle
}

/// A scrolling page with the standard padding and background.
/// `@ViewBuilder` lets you pass several views inside `{ }`, like a VStack.
private struct InfoScrollView<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(MokoBackdrop())
    }
}

/// A rounded cream card that groups related content.
private struct InfoCard<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .mokoCard(fill: InfoTheme.cream)
    }
}

/// A heading with a paragraph under it.
private struct InfoSection: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .semibold))
                .foregroundStyle(InfoTheme.ink)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(InfoTheme.ink.opacity(0.72))
                // Lets long text wrap onto more lines instead of being cut off with "...".
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// An icon on the left, with a title and paragraph on the right.
private struct InfoPoint: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(InfoTheme.deepGreen)
                .frame(width: 34, height: 34)
                .background(Circle().fill(InfoTheme.cream))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(InfoTheme.ink)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(InfoTheme.ink.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The label for a NavigationLink row: icon, title and a ">" arrow.
private struct InfoLinkRow: View {
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(InfoTheme.deepGreen)
                .frame(width: 32, height: 32)
                .background(Circle().fill(InfoTheme.cream))

            Text(title)
                .foregroundStyle(InfoTheme.ink)

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        // Makes the empty space in the row tappable too, not just the text.
        .contentShape(Rectangle())
    }
}

/// A question that opens to show its answer. DisclosureGroup handles the open/close arrow.
private struct FAQItem: View {
    let question: String
    let answer: String

    var body: some View {
        DisclosureGroup {
            Text(answer)
                .font(.subheadline)
                .foregroundStyle(InfoTheme.ink.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
        } label: {
            Text(question)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(InfoTheme.ink)
        }
        .tint(InfoTheme.deepGreen)
    }
}

// `mailto:` links open the Mail app with this address filled in.
private let supportEmailURL = URL(string: "mailto:support@moko.app")
private let supportEmail = "support@moko.app"

// MARK: - Privacy overview

/// Settings → "Data we collect": a short, plain summary.
struct ProfileOverViewPrivacy: View {
    var body: some View {
        InfoScrollView {
            Text("Your account details support sign-in. Your practice history is stored on this device.")
                .font(.subheadline)
                .foregroundStyle(InfoTheme.ink.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)

            InfoCard {
                InfoPoint(
                    symbol: "iphone",
                    title: "Profile and practice data",
                    text: "Your profile, self-rated scores, reflection text, quests, XP, streaks and calm-session history are stored locally on this device."
                )
                Divider()
                InfoPoint(
                    symbol: "person.badge.key",
                    title: "Account information",
                    text: "Your email address and authentication session are handled by Supabase. Moko does not store your password."
                )
                Divider()
                InfoPoint(
                    symbol: "hand.raised",
                    title: "Permissions you choose",
                    text: "The microphone is used only for a voice reflection, the camera only for the Mirror Reflection preview, and notifications only for the daily reminder. Moko asks when you turn one on and shows each status in Settings. Text reflections need no permission."
                )
            }

            VStack(spacing: 0) {
                NavigationLink {
                    ProfileOverViewPrivacyPolicy()
                } label: {
                    InfoLinkRow(title: "Privacy Policy", symbol: "shield")
                }

                Divider().padding(.leading, 48)

                NavigationLink {
                    ProfileOverViewAccountAndData()
                } label: {
                    InfoLinkRow(title: "Account & Data", symbol: "person.crop.circle")
                }

                Divider().padding(.leading, 48)

                NavigationLink {
                    ProfileOverViewNotifications()
                } label: {
                    InfoLinkRow(title: "Reminders & Notifications", symbol: "bell")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(InfoTheme.cream, in: RoundedRectangle(cornerRadius: 20))
            .tint(InfoTheme.deepGreen)
        }
        .navigationTitle("Data we collect")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Privacy Policy

/// The full privacy policy text.
struct ProfileOverViewPrivacyPolicy: View {
    var body: some View {
        InfoScrollView {
            Text("Last updated 1 November 2026")
                .font(.footnote)
                .foregroundStyle(InfoTheme.ink.opacity(0.72))

            InfoCard {
                InfoSection(
                    title: "Overview",
                    text: "This policy explains how Moko handles information when you use the app. Moko is a personal wellbeing and habit-building app. We keep the collection of personal information to what is needed to provide the service."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Information we collect",
                    text: "Account details: your email address and authentication session are handled by Supabase when you create an account or sign in. Moko does not store your password.\n\nApp content: your profile name, optional username, age range, photo, onboarding answers, quest notes, self-rated scores, reflection text, XP, streaks and calm-session history are stored locally on this device. In this build, this content is not uploaded to Moko’s server.\n\nVoice: if you choose a voice reflection, the microphone records audio and Apple’s speech recognition turns it into text for that debrief. You can type instead, and you can turn microphone access off in Settings."
                )
            }

            InfoCard {
                InfoSection(
                    title: "How we use information",
                    text: "We use your account details to authenticate you and keep your session secure. Information stored on your device is used only to show your profile, progress, streaks, Insights and history inside Moko."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Storage and retention",
                    text: "Local app content stays on this device until you delete your account in Moko or remove the app. Signing out does not erase local history. Supabase keeps account credentials until account deletion succeeds."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Who can see your data",
                    text: "Your local reflections and scores are available to people with access to your unlocked device. Supabase processes account sign-in details. Moko does not sell your data or use it for targeted advertising."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Your choices",
                    text: "Export your local data or delete your account from Account & Data. Manage existing permissions through Settings → Manage Permissions. Text reflections do not require microphone access."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Children",
                    text: "Moko is intended for people aged 13 and over. We do not knowingly collect personal information from children under 13."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Wellbeing",
                    text: "Moko is a self-improvement tool. It is not medical advice or a substitute for professional care."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Need support?",
                    text: "If you are in India and need mental health support, call Tele-MANAS at 14416 or 1800-89-14416."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Contact",
                    text: "Questions about this policy or your data? Email us at \(supportEmail)."
                )

                if let supportEmailURL {
                    Link(destination: supportEmailURL) {
                        Label("Email support", systemImage: "envelope")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(InfoTheme.deepGreen)
                }
            }
        }
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Terms of Service

struct ProfileOverViewTerms: View {
    var body: some View {
        InfoScrollView {
            Text("Last updated 1 November 2026")
                .font(.footnote)
                .foregroundStyle(InfoTheme.ink.opacity(0.72))

            InfoCard {
                InfoSection(
                    title: "Using Moko",
                    text: "By using Moko, you agree to these terms. Moko is a self-improvement and wellbeing app that offers daily quests, reflections and calming exercises. You may use the app for personal, non-commercial purposes."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Your account",
                    text: "You are responsible for keeping your sign-in details secure and for activity that happens through your account. Provide accurate information and tell us if you believe your account has been used without permission."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Your content",
                    text: "You keep ownership of the reflections, notes and other content you create in Moko. Your content stays on your device unless you choose to share it. You are responsible for what you write and share."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Wellbeing disclaimer",
                    text: "Moko supports healthy habits but is not a medical device and does not provide diagnosis, treatment or emergency support. If you are in crisis or need urgent help, contact your local emergency services or a qualified professional."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Availability and changes",
                    text: "We may update, improve or occasionally interrupt the app. We may also update these terms when the service changes. Continued use after an update means you accept the revised terms."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Ending use",
                    text: "You can stop using Moko at any time and delete your account from Account & Data. We may suspend access if the app is used in a way that harms Moko, another person or the service."
                )
            }

            InfoCard {
                InfoSection(
                    title: "Contact",
                    text: "Questions about these terms? Email us at \(supportEmail)."
                )

                // `if let` only shows the link if the email URL was valid.
                if let supportEmailURL {
                    Link(destination: supportEmailURL) {
                        Label("Email support", systemImage: "envelope")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(InfoTheme.deepGreen)
                }
            }
        }
        .navigationTitle("Terms of Service")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - Help & Support

/// FAQs and a button to email support.
struct ProfileOverViewHelpSupport: View {
    var body: some View {
        InfoScrollView {
            InfoCard {
                InfoPoint(
                    symbol: "questionmark.bubble",
                    title: "We’re here to help",
                    text: "Find quick answers below, or send us an email if something still isn’t working."
                )
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Common questions")
                    .font(.title3.bold())
                    .padding(.horizontal, 4)

                InfoCard {
                    FAQItem(
                        question: "How do I complete a quest?",
                        answer: "Open Today’s mission on the Overview tab, then slide to complete it. Finished quests appear in the Quests tab, where you can start a debrief."
                    )
                    Divider()
                    FAQItem(
                        question: "What happens if I leave a debrief?",
                        answer: "Your progress is saved. Choose Finish later and Moko will keep the debrief ready for you on the Overview tab."
                    )
                    Divider()
                    FAQItem(
                        question: "Why aren’t reminders appearing?",
                        answer: "Check Settings → Notifications. If Moko is not allowed to send notifications, open iOS Settings and turn them on, then enable the daily reminder again."
                    )
                    Divider()
                    FAQItem(
                        question: "How do I export or delete my data?",
                        answer: "Go to Settings → Account & Data. Export my data opens the share sheet. Delete account removes your profile and history from this device and signs you out."
                    )
                    Divider()
                    FAQItem(
                        question: "Will signing out erase my progress?",
                        answer: "No. Signing out keeps your local profile, quests and history on this device. Delete account is the option that removes your data."
                    )
                }
            }

            InfoCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Still need a hand?")
                        .font(.headline)
                    Text("Tell us what happened and which screen you were on. We usually reply within two working days.")
                        .font(.subheadline)
                        .foregroundStyle(InfoTheme.ink.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let supportEmailURL {
                    Link(destination: supportEmailURL) {
                        Label("Email support", systemImage: "envelope")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(InfoTheme.deepGreen)
                }
            }

            VStack(spacing: 0) {
                NavigationLink {
                    ProfileOverViewPrivacyPolicy()
                } label: {
                    InfoLinkRow(title: "Privacy Policy", symbol: "shield")
                }

                Divider().padding(.leading, 48)

                NavigationLink {
                    ProfileOverViewTerms()
                } label: {
                    InfoLinkRow(title: "Terms of Service", symbol: "doc")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(InfoTheme.cream, in: RoundedRectangle(cornerRadius: 20))
            .tint(InfoTheme.deepGreen)
        }
        .navigationTitle("Help & Support")
        .navigationBarTitleDisplayMode(.large)
    }
}

// MARK: - About Moko

/// App name, version number and what Moko is for.
struct ProfileOverViewAboutMoko: View {
    // Reads the version and build numbers from the app's Info.plist (set in Xcode → General).
    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        InfoScrollView {
            VStack(spacing: 10) {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(InfoTheme.deepGreen)
                    .frame(width: 82, height: 82)
                    .background(Circle().fill(InfoTheme.cream))

                Text("Moko")
                    .font(.largeTitle.bold())

                Text("Small daily nudges, an honest chat after.")
                    .font(.subheadline)
                    .foregroundStyle(InfoTheme.ink.opacity(0.72))
                    .multilineTextAlignment(.center)

                Text(versionText)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)

            InfoCard {
                InfoSection(
                    title: "Why Moko exists",
                    text: "Building a habit is easier when it feels small. Moko gives you one gentle mission at a time, a space to reflect afterwards, and simple calming exercises for the moments in between."
                )
            }

            InfoCard {
                InfoPoint(
                    symbol: "checkmark.seal",
                    title: "Designed to stay out of the way",
                    text: "No feeds to scroll, no streak guilt and no advertising. Just a short daily practice you can return to."
                )
                Divider()
                InfoPoint(
                    symbol: "lock.shield",
                    title: "Personal by design",
                    text: "Your reflections and progress stay on your device. You choose when to export or delete them."
                )
                Divider()
                InfoPoint(
                    symbol: "heart",
                    title: "Made with care",
                    text: "Moko is built with SwiftUI and SwiftData, with account authentication provided by Supabase."
                )
            }

            VStack(spacing: 0) {
                NavigationLink {
                    ProfileOverViewPrivacyPolicy()
                } label: {
                    InfoLinkRow(title: "Privacy Policy", symbol: "shield")
                }

                Divider().padding(.leading, 48)

                NavigationLink {
                    ProfileOverViewTerms()
                } label: {
                    InfoLinkRow(title: "Terms of Service", symbol: "doc")
                }

                Divider().padding(.leading, 48)

                NavigationLink {
                    ProfileOverViewHelpSupport()
                } label: {
                    InfoLinkRow(title: "Help & Support", symbol: "questionmark.circle")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(InfoTheme.cream, in: RoundedRectangle(cornerRadius: 20))
            .tint(InfoTheme.deepGreen)

            Text("© 2026 Moko. Made with care.")
                .font(.caption)
                .foregroundStyle(InfoTheme.ink.opacity(0.72))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .navigationTitle("About Moko")
        .navigationBarTitleDisplayMode(.large)
    }
}

#Preview("Privacy") {
    NavigationStack { ProfileOverViewPrivacy() }
}

#Preview("Privacy Policy") {
    NavigationStack { ProfileOverViewPrivacyPolicy() }
}

#Preview("Terms") {
    NavigationStack { ProfileOverViewTerms() }
}

#Preview("Help") {
    NavigationStack { ProfileOverViewHelpSupport() }
}

#Preview("About") {
    NavigationStack { ProfileOverViewAboutMoko() }
}

// ==========================================================================
// MARK: - SignOutConfirmation
// ==========================================================================


extension View {
    /// Shows the sign-out alert while `isPresented` is true. `onConfirm` runs when the user taps "Sign out".
    func signOutAlert(isPresented: Binding<Bool>, onConfirm: @escaping () -> Void) -> some View {
        alert("Sign out of Moko?", isPresented: isPresented) {
            Button("Cancel", role: .cancel) { }
            Button("Sign out", action: onConfirm)
        } message: {
            Text("Your data stays saved. You can sign back in any time.")
        }
    }
}

#Preview {
    struct Demo: View {
        @State private var show = true
        var body: some View {
            Button("Sign out") { show = true }
                .signOutAlert(isPresented: $show) { }
        }
    }
    return Demo()
}

// ==========================================================================
// MARK: - DeleteAccountConfirm
// ==========================================================================


/// Step 1: explains what will be deleted.
struct ProfileOverViewDeleteAccountConfirm: View {
    var body: some View {
        List {
            Section {
                Text("This permanently deletes your account and cannot be undone.")
                    .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                Label("Your profile and account details", systemImage: "person.crop.circle")
                Label("Quests, scores, streaks and badges", systemImage: "chart.bar")
                Label("Reflection text and calm-session history", systemImage: "text.alignleft")
                Label("Voice recordings, if you have any", systemImage: "waveform")
            } header: {
                Text("What will be deleted")
            } footer: {
                Text("Moko does not currently record voice reflections. Your local app data is cleared only after the server confirms account deletion.")
            }
            Section {
                NavigationLink {
                    ProfileOverViewDeleteReauthentication()
                } label: {
                    Text("Continue to verification")
                        .fontWeight(.semibold)
                        .frame(minHeight: 44)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(MokoBackdrop())
        .navigationTitle("Delete account")
        .navigationBarTitleDisplayMode(.large)
        .tint(MokoScreenTheme.Colors.ctaAccent)
    }
}

/// Step 2: the user signs in again so nobody else can delete their account.
struct ProfileOverViewDeleteReauthentication: View {
    // What the user types in the two fields.
    @State private var email = ""
    @State private var password = ""
    // A red message under the fields when sign-in fails. `nil` means no message.
    @State private var error: String?
    // True while we wait for Supabase, so the button shows a spinner.
    @State private var isLoading = false
    // Becomes true after a correct password and opens step 3.
    @State private var isVerified = false

    var body: some View {
        Form {
            Section {
                Text("Sign in again to confirm that it is you.")
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
                TextField("Email", text: $email)
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Password", text: $password)
                    .textContentType(.password)
            } header: {
                Text("Verify your account")
            }
            if let error { Section { Text(error).foregroundStyle(MokoScreenTheme.Colors.error) } }
            Section {
                Button {
                    Task { await reauthenticate() }
                } label: {
                    HStack {
                        Spacer()
                        if isLoading {
                            MokoLoadingView()
                                .frame(width: 30, height: 30)
                        } else {
                            Text("Verify and continue").fontWeight(.semibold)
                        }
                        Spacer()
                    }.frame(minHeight: 44)
                }
                .disabled(isLoading || email.isEmpty || password.isEmpty)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(MokoBackdrop())
        .navigationTitle("Verify identity")
        .navigationBarTitleDisplayMode(.inline)
        // When `isVerified` turns true, push the final step onto the navigation stack.
        .navigationDestination(isPresented: $isVerified) {
            ProfileOverViewDeleteFinalConfirmation()
        }
        // `.task` runs when the screen appears: fill in the email for the user.
        .task {
            if let user = try? await AuthService().getCurrentUser() { email = user.email ?? "" }
        }
        .tint(MokoScreenTheme.Colors.ctaAccent)
    }

    /// Signs in with the typed details. Success opens the final step.
    @MainActor private func reauthenticate() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await AuthService().signIn(email: email, password: password)
            isVerified = true
        } catch {
            self.error = "We could not verify those details. Check them and try again."
        }
    }
}

// ==========================================================================
// MARK: - DeleteAccountFinalConfirm
// ==========================================================================


struct ProfileOverViewDeleteFinalConfirmation: View {
    // SwiftData's "save box" on the phone. We empty it after the server delete succeeds.
    @Environment(\.modelContext) private var modelContext
    // A shortcut from the app's root to leave the signed-in area.
    @Environment(\.endSession) private var endSession
    // Opens the last "Delete your account?" alert.
    @State private var showConfirm = false
    // True while deleting, so the button shows a spinner and cannot be pressed twice.
    @State private var isDeleting = false
    // A red message if something went wrong. `nil` means no message.
    @State private var error: String?

    var body: some View {
        List {
            Section {
                Text("This is the final step. Your account and its data will be permanently deleted.")
                    .foregroundStyle(ProfilePalette.text)
                if let error {
                    Text(error).foregroundStyle(ProfilePalette.error)
                }
            } footer: {
                Text("This action cannot be undone.")
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(MokoBackdrop())
        .navigationTitle("Delete permanently")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button(role: .destructive) { showConfirm = true } label: {
                HStack {
                    Spacer()
                    if isDeleting {
                        MokoLoadingView()
                            .frame(width: 34, height: 34)
                    }
                    else { Text("Delete permanently").fontWeight(.semibold) }
                    Spacer()
                }.frame(minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .tint(ProfilePalette.error)
            .disabled(isDeleting)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .alert("Delete your account?", isPresented: $showConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete permanently", role: .destructive) {
                Task { await deleteAccount() }
            }
        } message: {
            Text("Your account data will be deleted from the service and this device.")
        }
    }

    /// Deletes the account on the server, then everything stored on this phone.
    @MainActor private func deleteAccount() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            // 1. Server first. If this throws we jump to `catch` and keep the local data.
            try await AuthService().deleteAccount()

            // 2. Remove every kind of SwiftData record from the phone.
            try modelContext.delete(model: Quest.self)
            try modelContext.delete(model: CalmDownModel.self)
            try modelContext.delete(model: InsightsModel.self)
            try modelContext.delete(model: Profile.self)
            try modelContext.delete(model: OnboardingResponse.self)
            try modelContext.delete(model: OnboardingQuestion.self)
            try modelContext.delete(model: OnboardingState.self)
            try modelContext.save()

            // 3. Clear the small things saved outside SwiftData (drafts and settings).
            PendingDebriefStore.clear()
            DebriefDraftStore.clearAll()
            CurrentUser.reset()
            ["userName", "userAge", "moko.selectedCostumeLevel", "notifyDaily", "notifyStreak", "notifyQuests", "notifyCooldown"]
                .forEach(UserDefaults.standard.removeObject(forKey:))

            // 4. Go back to the welcome screen.
            endSession?(.deleteAccount)
        } catch {
            self.error = "We could not delete your account. Check your connection and try again. Your local data is still here."
        }
    }
}

// ==========================================================================
// MARK: - EditProfileSheet
// ==========================================================================


// MARK: - Sign-in method

/// How the user signed in. Shown read-only on the edit screen.
///
/// `current()` is a placeholder that reads two UserDefaults keys. Replace its body
/// with your real auth source (AuthService / GoogleAuthService / Supabase session)
/// and keep the rest of the file as it is.
enum SignInMethod {
    case apple
    case google
    case email(String?)
    case unknown

    static func current() -> SignInMethod {
        let defaults = UserDefaults.standard
        switch defaults.string(forKey: "moko.signInMethod") {
        case "apple":  return .apple
        case "google": return .google
        case "email":  return .email(defaults.string(forKey: "moko.signInEmail"))
        default:       return .unknown
        }
    }

    var title: String {
        switch self {
        case .apple:   return "Apple"
        case .google:  return "Google"
        case .email:   return "Email"
        case .unknown: return "Not available"
        }
    }

    var detail: String? {
        if case .email(let address) = self { return address }
        return nil
    }

    var symbol: String {
        switch self {
        case .apple:   return "apple.logo"
        case .google:  return "g.circle.fill"
        case .email:   return "envelope.fill"
        case .unknown: return "person.crop.circle"
        }
    }

    var isEmail: Bool {
        if case .email = self { return true }
        return false
    }
}

// MARK: - Screen

struct ProfileOverViewEditProfile: View {
    // Shown only for email accounts. Pass the action that opens your change-password flow.
    var onChangePassword: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    // The app only ever keeps one Profile.
    @Query private var profiles: [Profile]

    // Editable copies of the profile.
    @State private var name = ""
    @State private var handle = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?
    // Read-only.
    @State private var age = 0

    // Only show validation messages after the user has tried to save.
    @State private var showValidation = false
    @State private var saveError: String?
    @State private var isSaving = false

    private let signInMethod = SignInMethod.current()
    /// false: no banner, the photo sits centred with a "Change photo" button.
    /// true:  a light-green banner behind the title, with the photo straddling its edge.
    private let showsBanner = false
    private let bannerHeight: CGFloat = 150
    private let avatarSize: CGFloat = 96

    private typealias Theme = MokoScreenTheme

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedHandle: String { handle.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var nameError: String? {
        if trimmedName.isEmpty { return "Enter a display name." }
        if trimmedName.count > 30 { return "Use 30 characters or fewer." }
        return nil
    }

    private var handleError: String? {
        guard !trimmedHandle.isEmpty else { return nil }
        if trimmedHandle.count < 3 { return "Username must be at least 3 characters." }
        if trimmedHandle.count > 20 { return "Username must be 20 characters or fewer." }
        if !trimmedHandle.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }) {
            return "Use only letters, numbers, underscores and hyphens."
        }
        return nil
    }

    private var isValidForm: Bool { nameError == nil && handleError == nil }

    // MARK: Body

    var body: some View {
        ZStack {
            MokoBackdrop()

            VStack(spacing: 0) {
                if showsBanner {
                    bannerSection
                        .zIndex(1)           // keeps the avatar above the scrolling form
                } else {
                    headerBar
                }

                ScrollView {
                    VStack(spacing: Theme.Space.gapCard) {
                        if !showsBanner { photoBlock }
                        detailsCard
                        accountCard
                        if let saveError {
                            Text(saveError)
                                .mokoText(Theme.Typeface.caption)
                                .foregroundStyle(Theme.Colors.error)
                        }
                    }
                    .padding(.horizontal, Theme.Space.page)
                    .padding(.top, showsBanner ? avatarSize / 2 + Theme.Space.s7   // clears the avatar
                                               : Theme.Space.s2)
                    .padding(.bottom, Theme.Space.s6)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
            }
        }
        .onAppear(perform: loadProfile)
        // Each runs again whenever its picker changes, i.e. after the user picks an image.
        .task(id: photoItem) { await loadPhoto() }
        .interactiveDismissDisabled(isSaving)
        .tint(Theme.Colors.dataVioletDeep)
    }

    // MARK: Banner + avatar

    private var bannerSection: some View {
        ZStack(alignment: .bottom) {
            ZStack(alignment: .top) {
                bannerBackground
                    .ignoresSafeArea(edges: .top)

                headerBar
            }

            avatarButton
                .offset(y: avatarSize / 2 + 5)     // half of the ringed avatar hangs below the banner
        }
        .frame(height: bannerHeight)
    }

    private var bannerBackground: some View {
        ZStack {
            LinearGradient(colors: [Theme.Colors.lightSage, Theme.Colors.tileLilac],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0,
                                          bottomLeadingRadius: Theme.Radius.hero,
                                          bottomTrailingRadius: Theme.Radius.hero,
                                          topTrailingRadius: 0,
                                          style: .continuous))
        .shadow(color: Theme.Elevation.ambientColor, radius: 14, x: 0, y: 6)
    }

    private var headerBar: some View {
        HStack {
            Text("Edit profile")
                .mokoText(Theme.Typeface.title2)
                .foregroundStyle(Theme.Colors.textTitle)

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textTitle)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.Colors.surfaceWhite.opacity(0.85)))
                    .shadow(color: Theme.Elevation.ambientColor, radius: 6, x: 0, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.top, Theme.Space.s4)
        .padding(.bottom, showsBanner ? 0 : Theme.Space.s2)
        .frame(maxHeight: showsBanner ? .infinity : nil, alignment: .top)
    }

    /// No-banner layout: centred photo plus an explicit button to change it.
    private var photoBlock: some View {
        VStack(spacing: Theme.Space.s3) {
            avatarButton

            PhotosPicker(selection: $photoItem, matching: .images) {
                HStack(spacing: Theme.Space.s1) {
                    Image(systemName: "photo")
                        .font(.system(size: 13, weight: .semibold))
                    Text(photoData == nil ? "Add photo" : "Change photo")
                        .mokoText(Theme.Typeface.button)
                }
                .foregroundStyle(Theme.Colors.dataVioletDeep)
                .padding(.horizontal, Theme.Space.s5)
                .frame(minHeight: 44)
                .background(Capsule().fill(Theme.Colors.surfaceLavender))
                .shadow(color: Theme.Elevation.ambientColor.opacity(0.5), radius: 6, x: 0, y: 2)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, Theme.Space.s2)
    }

    /// Tapping the avatar opens the photo library.
    private var avatarButton: some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            ZStack(alignment: .bottomTrailing) {
                avatarImage
                    .frame(width: avatarSize, height: avatarSize)
                    .clipShape(Circle())
                    .padding(5)
                    .background(Circle().fill(Theme.Colors.surfaceWhite))
                    .shadow(color: Theme.Elevation.ambientColor, radius: 10, x: 0, y: 4)

                Image(systemName: "camera.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Colors.textOnBrand)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.Colors.dataVioletDeep))
                    .shadow(color: Theme.Elevation.ambientColor, radius: 6, x: 0, y: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(photoData == nil ? "Choose profile photo" : "Change profile photo")
    }

    @ViewBuilder
    private var avatarImage: some View {
        if let photoData, let image = UIImage(data: photoData) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else if UIImage(named: "profile_empty_moko") != nil {
            Image("profile_empty_moko")
                .resizable()
                .scaledToFit()
                .padding(10)
                .background(Theme.Colors.surfaceLavender)
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: 40))
                .foregroundStyle(Theme.Colors.dataVioletDeep)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.Colors.surfaceLavender)
        }
    }

    // MARK: Cards

    /// Editable: display name and username, plus a link to remove the photo.
    private var detailsCard: some View {
        card {
            fieldGroup(title: "Display name",
                       error: showValidation ? nameError : nil) {
                TextField("Required", text: $name)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .onChange(of: name) { _, newValue in
                        if newValue.count > 30 { name = String(newValue.prefix(30)) }
                    }
            }

            fieldGroup(title: "Username",
                       error: showValidation ? handleError : nil) {
                HStack(spacing: Theme.Space.s1) {
                    Text("@")
                        .foregroundStyle(Theme.Colors.textMuted)
                    TextField("username", text: $handle)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: handle) { _, newValue in
                            if newValue.contains(" ") {
                                handle = newValue.replacingOccurrences(of: " ", with: "")
                            }
                        }
                }
            }

            if photoData != nil {
                removeLink("Remove photo") {
                    photoData = nil
                    photoItem = nil
                }
            }
        }
    }

    /// Read-only: age and sign-in method.
    private var accountCard: some View {
        card {
            readOnlyRow(title: "Age",
                        value: age > 0 ? "\(age)" : "Not set",
                        symbol: "lock.fill",
                        note: "Age can't be changed here.")

            signInRow
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s5) {
            content()
        }
        .padding(Theme.Space.cardHorizontal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                .fill(Theme.Colors.surfaceWhite)
                .shadow(color: Theme.Elevation.ambientColor,
                        radius: Theme.Elevation.ambientRadius,
                        x: 0,
                        y: Theme.Elevation.ambientOffset)
        )
    }

    private func removeLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .mokoText(Theme.Typeface.caption)
                .foregroundStyle(Theme.Colors.error)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// A label above a rounded text field. No outline: the field is a soft tinted block.
    private func fieldGroup<Content: View>(
        title: String,
        error: String?,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            Text(title)
                .mokoText(Theme.Typeface.fieldLabel)
                .foregroundStyle(Theme.Colors.textMuted)

            content()
                .mokoText(Theme.Typeface.body)
                .foregroundStyle(Theme.Colors.textTitle)
                .padding(.horizontal, Theme.Space.s4)
                .frame(minHeight: 52)
                .background(
                    RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                        .fill(error == nil ? Theme.Colors.surfaceLavender
                                           : Theme.Colors.error.opacity(0.10))
                )

            if let error {
                Text(error)
                    .mokoText(Theme.Typeface.caption)
                    .foregroundStyle(Theme.Colors.error)
                    .padding(.horizontal, Theme.Space.s1)
            }
        }
    }

    // MARK: Read-only rows

    private func readOnlyRow(title: String, value: String, symbol: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            Text(title)
                .mokoText(Theme.Typeface.fieldLabel)
                .foregroundStyle(Theme.Colors.textMuted)

            HStack {
                Text(value)
                    .mokoText(Theme.Typeface.body)
                    .foregroundStyle(Theme.Colors.textBody)
                Spacer()
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.Colors.lockedInk)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Theme.Space.s4)
            .frame(minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .fill(Theme.Colors.lockedSurface)
            )

            Text(note)
                .mokoText(Theme.Typeface.caption)
                .foregroundStyle(Theme.Colors.textMuted)
                .padding(.horizontal, Theme.Space.s1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value), not editable")
    }

    private var signInRow: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            Text("Sign-in method")
                .mokoText(Theme.Typeface.fieldLabel)
                .foregroundStyle(Theme.Colors.textMuted)

            HStack(spacing: Theme.Space.s3) {
                Image(systemName: signInMethod.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.Colors.dataVioletDeep)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.Colors.dataVioletLight.opacity(0.55)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(signInMethod.title)
                        .mokoText(Theme.Typeface.cardTitle)
                        .foregroundStyle(Theme.Colors.textTitle)
                    if let detail = signInMethod.detail {
                        Text(detail)
                            .mokoText(Theme.Typeface.caption)
                            .foregroundStyle(Theme.Colors.textMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 0)

                if case .unknown = signInMethod {} else {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(Theme.Colors.dataVioletDeep)
                        .accessibilityHidden(true)
                }
            }
            .padding(Theme.Space.s3)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .fill(Theme.Colors.surfaceLavender)
            )
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Signed in with \(signInMethod.title)")
        }
    }

    // MARK: Pinned buttons

    private var actionBar: some View {
        VStack(spacing: Theme.Space.s2) {
            Button(action: save) {
                Group {
                    if isSaving {
                        MokoInlineLoader(size: 20, tint: Theme.Colors.textOnBrand)
                    } else {
                        Text("Save")
                            .mokoText(Theme.Typeface.button)
                    }
                }
                .foregroundStyle(Theme.Colors.textOnBrand)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(
                    Capsule()
                        .fill(Theme.Colors.dataVioletDeep)
                        .shadow(color: Theme.Elevation.ambientColor, radius: 10, x: 0, y: 4)
                )
                .opacity(isValidForm ? 1 : 0.5)
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
            .accessibilityLabel("Save profile")

            // Only email accounts have a password to change.
            if signInMethod.isEmail, let onChangePassword {
                Button(action: onChangePassword) {
                    Text("Change password")
                        .mokoText(Theme.Typeface.button)
                        .foregroundStyle(Theme.Colors.textBody)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(Theme.Colors.surfaceLavender))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, Theme.Space.page)
        .padding(.top, Theme.Space.s3)
        .padding(.bottom, Theme.Space.s3)
        .background(.ultraThinMaterial)
    }

    // MARK: Data

    /// Copies the saved profile into the form.
    private func loadProfile() {
        guard let profile = profiles.first else { return }
        name = profile.username
        handle = profile.handle ?? ""
        age = profile.age
        photoData = profile.profileImageData
    }

    /// Reads the picked profile photo from the library and shrinks it to a square.
    private func loadPhoto() async {
        guard let raw = try? await photoItem?.loadTransferable(type: Data.self),
              let image = UIImage(data: raw) else { return }
        photoData = centeredJPEG(image, size: CGSize(width: 512, height: 512), quality: 0.78)
    }

    /// Crops the middle of an image to `size` and saves it as a JPEG, which keeps the database small.
    private func centeredJPEG(_ image: UIImage, size: CGSize, quality: CGFloat) -> Data? {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1     // `size` is real pixels, not points
        return UIGraphicsImageRenderer(size: size, format: format)
            .jpegData(withCompressionQuality: quality) { _ in
                let source = image.size
                let scale = max(size.width / source.width, size.height / source.height)
                let drawSize = CGSize(width: source.width * scale, height: source.height * scale)
                let rect = CGRect(x: (size.width - drawSize.width) / 2,
                                  y: (size.height - drawSize.height) / 2,
                                  width: drawSize.width, height: drawSize.height)
                image.draw(in: rect)
            }
    }

    /// Checks the form, updates (or creates) the Profile, then saves to disk.
    /// Age is never written here: it is read-only.
    private func save() {
        showValidation = true
        guard isValidForm else {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            return
        }

        isSaving = true
        saveError = nil
        let normalizedHandle = trimmedHandle.isEmpty ? nil : trimmedHandle

        if let profile = profiles.first {
            profile.username = trimmedName
            profile.handle = normalizedHandle
            profile.profileImageData = photoData
            profile.updatedAt = .now
        } else {
            // No profile yet (e.g. the user skipped onboarding), so make one.
            modelContext.insert(Profile(
                username: trimmedName,
                handle: normalizedHandle,
                ageRange: nil,
                age: 0,
                profileImageData: photoData
            ))
        }

        do {
            try modelContext.save()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            isSaving = false
            saveError = "Your changes could not be saved. Please try again."
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

#Preview {
    ProfileOverViewEditProfile(onChangePassword: {})
        .modelContainer(for: Profile.self, inMemory: true)
}

// ==========================================================================
// MARK: - MokoCostume
// ==========================================================================


/// One outfit. `level` is the level needed to unlock it, and it is also the outfit's id.
struct MokoCostume: Identifiable, Hashable {
    let level: Int
    let name: String
    let assetName: String
    var id: Int { level }

    static let all: [MokoCostume] = [
        .init(level: 1, name: "Everyday Starter", assetName: "MokoCostume01"),
        .init(level: 2, name: "Cozy Cardigan", assetName: "MokoCostume02"),
        .init(level: 3, name: "Canteen Casual", assetName: "MokoCostume03"),
        .init(level: 4, name: "Garden Helper", assetName: "MokoCostume04"),
        .init(level: 5, name: "Campus Classic", assetName: "MokoCostume05"),
        .init(level: 6, name: "Thoughtful Scholar", assetName: "MokoCostume06"),
        .init(level: 8, name: "Confident Blazer", assetName: "MokoCostume07"),
        .init(level: 10, name: "Weekend Explorer", assetName: "MokoCostume08"),
        .init(level: 12, name: "Modern Kurta", assetName: "MokoCostume09"),
        .init(level: 14, name: "Studio Artist", assetName: "MokoCostume10"),
        .init(level: 16, name: "Mountain Guide", assetName: "MokoCostume11"),
        .init(level: 18, name: "Celebration Suit", assetName: "MokoCostume12"),
        .init(level: 20, name: "Heritage Waistcoat", assetName: "MokoCostume13"),
        .init(level: 24, name: "Mentor Look", assetName: "MokoCostume14"),
        .init(level: 30, name: "Level Master", assetName: "MokoCostume15")
    ]

    /// How many outfits the user has at this level.
    static func unlockedCount(for level: Int) -> Int {
        all.filter { $0.level <= level }.count
    }

    /// The outfit to show: the one the user picked if it is unlocked,
    /// otherwise the newest unlocked one, otherwise the first outfit (for level 0).
    static func selected(unlockedAt level: Int, selection: Int) -> MokoCostume {
        all.first(where: { $0.level == selection && $0.level <= level })
            ?? all.last(where: { $0.level <= level })
            ?? all[0]
    }
}

/// A round avatar. Shows the user's photo if they set one, otherwise Moko in the chosen outfit.
struct MokoCostumeAvatar: View {
    let level: Int
    let photoData: Data?
    var size: CGFloat
    /// Pass `.clear` when the avatar sits on a themed surface of its own.
    var background: Color = MokoScreenTheme.Colors.surfaceLavender
    var ring: Color? = MokoScreenTheme.Colors.ctaAccent.opacity(0.18)
    // @AppStorage saves the picked outfit in UserDefaults, so it is remembered after the app closes.
    // Every view that uses the same key updates together.
    @AppStorage("moko.selectedCostumeLevel") private var selectedLevel = 1

    private var costume: MokoCostume { .selected(unlockedAt: level, selection: selectedLevel) }

    var body: some View {
        Group {
            // Turn the saved photo bytes back into an image. If that fails, show Moko instead.
            if let photoData, let image = UIImage(data: photoData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(costume.assetName)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.035)
            }
        }
        .frame(width: size, height: size)
        .background(background, in: Circle())
        .clipShape(Circle())
        .overlay {
            if let ring {
                Circle().stroke(ring, lineWidth: 1)
            }
        }
        .accessibilityLabel(photoData == nil ? "Moko wearing \(costume.name)" : "Profile photo")
    }
}

/// Profile → Wardrobe: every outfit, with locked ones greyed out.
struct MokoWardrobeView: View {
    let level: Int
    // Same key as `MokoCostumeAvatar`, so tapping an outfit here changes the avatar everywhere.
    @AppStorage("moko.selectedCostumeLevel") private var selectedLevel = 1

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                VStack(spacing: 8) {
                    MokoCostumeAvatar(level: level, photoData: nil, size: 144)
                    Text(MokoCostume.selected(unlockedAt: level, selection: selectedLevel).name)
                        .font(.headline)
                        .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                    Text("Level \(level) · \(MokoCostume.unlockedCount(for: level)) of \(MokoCostume.all.count) unlocked")
                        .font(.subheadline)
                        .foregroundStyle(MokoScreenTheme.Colors.textBody)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)

                ForEach(Array(MokoCostume.all.enumerated()), id: \.element.id) { index, costume in
                    MokoWardrobeCostumeCard(
                        costume: costume,
                        index: index,
                        isUnlocked: level >= costume.level,
                        isSelected: selectedLevel == costume.level
                    ) {
                        guard level >= costume.level else { return }
                        selectedLevel = costume.level
                    }
                }

                Text("Keep practicing to unlock each new look. Costumes are never for sale.")
                    .font(.footnote)
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .padding(.vertical, 16)
        }
        .background(MokoBackdrop())
        .navigationTitle("Moko’s wardrobe")
        .navigationBarTitleDisplayMode(.large)
        .tint(MokoScreenTheme.Colors.ctaAccent)
    }
}

/// Costume card with alternating left/right entrance animation as it scrolls into view.
private struct MokoWardrobeCostumeCard: View {
    let costume: MokoCostume
    let index: Int
    let isUnlocked: Bool
    let isSelected: Bool
    let onSelect: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Tracks whether this row has played its one-time entrance.
    @State private var hasAppeared = false

    // Even rows enter from the left, odd rows from the right.
    private var fromLeft: Bool { index.isMultiple(of: 2) }

    var body: some View {
        let hidden = !hasAppeared && !reduceMotion
        let startOffset: CGFloat = hidden ? (fromLeft ? -48 : 48) : 0

        // Button lets the user pick an unlocked costume.
        Button {
            onSelect()
        } label: {
            cardContent
        }
        .buttonStyle(.plain)
        .disabled(!isUnlocked)
        // Slide and fade in once when the card first scrolls into view.
        .offset(x: startOffset)
        .opacity(hidden ? 0 : 1)
        .onAppear {
            // Trigger entrance once; skip movement for Reduce Motion.
            guard !hasAppeared else { return }
            if reduceMotion {
                hasAppeared = true
            } else {
                // Smooth spring gives a natural alternating entrance.
                withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
                    hasAppeared = true
                }
            }
        }
    }

    // Row content for one costume card.
    private var cardContent: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(MokoScreenTheme.Colors.surfaceLavender.opacity(isUnlocked ? 0.7 : 0.35))
                Image(costume.assetName)
                    .resizable()
                    .scaledToFit()
                    .padding(6)
            }
            .frame(width: 72, height: 72)
            .opacity(isUnlocked ? 1 : 0.55)

            VStack(alignment: .leading, spacing: 4) {
                Text(costume.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                Text(isUnlocked ? "Unlocked · Level \(costume.level)" : "Unlocks at Level \(costume.level)")
                    .font(.subheadline)
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
            }

            Spacer(minLength: 8)

            Group {
                if isSelected && isUnlocked {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(MokoScreenTheme.Colors.ctaAccent)
                        .accessibilityLabel("Selected")
                } else if !isUnlocked {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(MokoScreenTheme.Colors.textBody)
                        .accessibilityLabel("Locked")
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .padding(14)
        .mokoCard(fill: MokoScreenTheme.Colors.surfaceWhite)
    }
}

// ==========================================================================
// MARK: - AchievementsList
// ==========================================================================


// A short nickname so we can write `Theme.Colors` instead of `MokoScreenTheme.Colors`.

/// The outline of a badge: each family of badges has its own shape.
enum AchievementBadgeShapeKind: Hashable { case streak, quest, skill, calm }
/// Badge level. Tier 3 is the hardest and gets a gold rim.
enum AchievementTier: Int, Hashable {
    case one = 1, two, three
    var title: String { "Tier \(rawValue)" }
}

/// One badge: its text, icon, shape, tier and whether the user has earned it.
struct Achievement: Identifiable, Hashable {
    let id: Int
    let title: String
    let detail: String
    let symbol: String
    /// Small visual sub-element: a leaf, mock icon or subcomponent related to
    /// this achievement. Shown below the main badge symbol.
    let leafSymbol: String
    let shape: AchievementBadgeShapeKind
    let tier: AchievementTier
    let unlocked: Bool

    /// Builds all 60 badges and works out which ones are earned.
    /// It only reads data that is already saved, so it is safe to call from `body`.
    static func all(profile: Profile?, onboardingCompleted: Bool, quests: [Quest], calmDowns: [CalmDownModel], insights: [InsightsModel], now: Date = .now, calendar: Calendar = .current) -> [Achievement] {
        // Finished quests, oldest first.
        let completed = quests.filter(\.isCompleted).sorted { ($0.completedAt ?? $0.date) < ($1.completedAt ?? $1.date) }
        func activityDate(_ quest: Quest) -> Date { quest.completedAt ?? quest.date }
        let friendsFamily = completed.filter { $0.category == .friends || $0.category == .family }
        let friends = completed.filter { $0.category == .friends }
        let family = completed.filter { $0.category == .family }
        let work = completed.filter { $0.category == .work }
        let dating = completed.filter { $0.category == .dating }
        // The best score ever reached in each skill.
        let courage = insights.map(\.courage).max() ?? 0
        let clarity = insights.map(\.clarity).max() ?? 0
        let presence = insights.map(\.presence).max() ?? 0
        let warmth = insights.map(\.warmth).max() ?? 0
        let calmMinutes = calmDowns.reduce(0.0) { $0 + $1.exerciseTime } / 60
        let restUsed = hasRestDay(completed, calendar: calendar)
        let returned = hasReturnAfterBreak(completed, calendar: calendar)
        // True if any one calendar week has 5 or more finished quests.
        let fiveInWeek = Dictionary(grouping: completed) {
            calendar.dateInterval(of: .weekOfYear, for: activityDate($0))?.start ?? calendar.startOfDay(for: activityDate($0))
        }.values.contains { $0.count >= 5 }

        // Small helper rules used by the badge list below.
        func contains(_ rows: [Quest], any words: [String]) -> Bool {
            rows.contains { row in
                let text = "\(row.title) \(row.notes)".lowercased()
                return words.contains { word in text.contains(word) }
            }
        }
        func reached(_ score: Int, _ tier: AchievementTier) -> Bool {
            score >= (tier == .one ? 60 : tier == .two ? 75 : 90)
        }
        func hasWeeklySteadiness() -> Bool {
            let recent = insights.filter {
                guard let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: $0.date), to: calendar.startOfDay(for: now)).day else { return false }
                return (0..<7).contains(age)
            }
            guard Set(recent.map { calendar.startOfDay(for: $0.date) }).count == 7 else { return false }
            let dimensions = [recent.map(\.courage), recent.map(\.clarity), recent.map(\.presence), recent.map(\.warmth)]
            return dimensions.allSatisfy { scores in
                guard let low = scores.min(), let high = scores.max() else { return false }
                return high - low <= 1
            }
        }
        // Skill scores in date order: one list each for courage, clarity, presence, warmth.
        let chronological = insights.sorted { $0.date < $1.date }
        let skillSeries = [chronological.map(\.courage), chronological.map(\.clarity),
                           chronological.map(\.presence), chronological.map(\.warmth)]
        // True if a score ever beat its earlier best.
        func madePersonalBest() -> Bool {
            skillSeries.contains { values in
                var best = Int.min
                for value in values {
                    if best != Int.min && value > best { return true }
                    best = max(best, value)
                }
                return false
            }
        }
        // True if a score went down and then up again.
        func cameBackUp() -> Bool {
            skillSeries.contains { values in
                guard values.count >= 3 else { return false }
                return (2..<values.count).contains { i in values[i - 1] < values[i - 2] && values[i] > values[i - 1] }
            }
        }

        let completedCount = completed.count
        let longest = profile?.longestStreak ?? 0
        let calmTitles = calmDowns.map(\.exerciseTitle)
        // Badge number → earned? The numbers match the order of `catalog` below (1 = first row).
        // PDAM: rules are deliberately much harder so a few logins and a handful of
        // quests never unlock 5–10 badges. Each badge needs real repetition.
        let unlock: [Int: Bool] = [
            1: onboardingCompleted,
            2: completedCount >= 1,
            // Streak badges: PDAM — 3/7/14/30/50/100 days become much bigger numbers.
            3: longest >= 30, 4: longest >= 90, 5: longest >= 180, 6: longest >= 365,
            7: longest >= 730, 8: longest >= 1000,
            9: returned, 10: restUsed,
            // Quest-count badges: PDAM — 5/10/25/50/100 become much bigger numbers.
            11: completedCount >= 50, 12: completedCount >= 100, 13: completedCount >= 250,
            14: completedCount >= 500, 15: completedCount >= 1000,
            16: quests.contains { $0.xp == nil }, 17: completed.contains { $0.xp == nil },
            18: completed.contains { $0.isFromLibrary }, 19: completed.contains { $0.intensity == .hard },
            20: fiveInWeek,
            21: !friendsFamily.isEmpty,
            22: contains(friends, any: ["honest", "share", "tell", "open up"]),
            23: contains(friendsFamily, any: ["group"]),
            24: contains(friendsFamily, any: ["group"]) && contains(friendsFamily, any: ["speak", "spoke", "contribute", "first"]),
            25: contains(dating, any: ["ask", "out", "date"]),
            26: contains(family, any: ["boundary", "decline", "say no", "said no"]),
            27: !family.isEmpty, 28: contains(family, any: ["talk", "conversation", "difficult"]),
            29: contains(work, any: ["introduce", "introduction", "hello"]),
            30: contains(work, any: ["meeting"]) && contains(work, any: ["speak", "spoke", "contribute"]),
            31: reached(courage, .one), 32: reached(courage, .two), 33: reached(courage, .three),
            34: reached(clarity, .one), 35: reached(clarity, .two), 36: reached(clarity, .three),
            37: reached(presence, .one), 38: reached(presence, .two), 39: reached(presence, .three),
            40: reached(warmth, .one), 41: reached(warmth, .two), 42: reached(warmth, .three),
            // Voice reflections and insight visits are not recorded in the current data model.
            43: false, 44: false, 45: false, 46: false, 47: false, 48: false,
            49: calmDowns.count >= 1,
            50: calmTitles.contains { $0.localizedCaseInsensitiveContains("box") },
            51: calmTitles.contains { $0.localizedCaseInsensitiveContains("imagery") },
            52: calmTitles.contains { $0.localizedCaseInsensitiveContains("grounding") },
            53: calmTitles.contains { $0.localizedCaseInsensitiveContains("mirror") },
            54: calmDowns.contains { calm in completed.contains { activityDate($0) >= calm.date && activityDate($0).timeIntervalSince(calm.date) <= 30 * 60 } },
            55: calmDowns.count >= 25, 56: calmMinutes >= 300,
            57: false, 58: madePersonalBest(), 59: hasWeeklySteadiness(), 60: cameBackUp()
        ]

        // (title, description, SF Symbol, leaf sub-symbol, shape, tier) for every badge, in order.
        // The leaf symbol is a small mock/leaf/subcomponent related to the badge's theme.
        let catalog: [(String, String, String, String, AchievementBadgeShapeKind, AchievementTier)] = [
            ("First Step", "Finish onboarding.", "shoeprints.fill", "leaf", .quest, .one),
            ("Day One", "Complete your first quest.", "sunrise.fill", "leaf.fill", .quest, .one),
            ("Thirty Days", "Practise on thirty consecutive days.", "calendar", "leaf.fill", .streak, .two),
            ("Ninety Days", "Practise on ninety consecutive days.", "link", "leaf.fill", .streak, .two),
            ("Half Year", "Practise on one hundred eighty days.", "book.closed", "leaf.fill", .streak, .three),
            ("Full Year", "Practise on three hundred sixty-five days.", "laurel.leading", "leaf.fill", .streak, .three),
            ("Two Years", "Practise on seven hundred thirty days.", "figure.walk", "leaf.fill", .streak, .three),
            ("Thousand Days", "Practise on one thousand days.", "star.fill", "leaf.fill", .streak, .three),
            ("Back Again", "Return after three or more full days away.", "arrow.uturn.backward.circle", "arrow.uturn.backward", .streak, .one),
            ("Rest Is Part of It", "Take one rest day after every seven practice days without breaking your streak.", "moon", "moon.fill", .streak, .one),
            ("Fifty Quests", "Complete fifty quests.", "leaf", "leaf.fill", .quest, .two),
            ("Hundred Quests", "Complete one hundred quests.", "leaf.fill", "tree.fill", .quest, .two),
            ("Two Hundred Fifty Quests", "Complete two hundred fifty quests.", "tree", "tree.fill", .quest, .three),
            ("Five Hundred Quests", "Complete five hundred quests.", "tree.fill", "tree.fill", .quest, .three),
            ("Thousand Quests", "Complete one thousand quests.", "forest", "tree.fill", .quest, .three),
            ("Your Own Quest", "Create your first custom quest.", "flag", "flag.fill", .quest, .one),
            ("Event Day", "Finish a custom quest.", "flag.fill", "flag", .quest, .one),
            ("From the Library", "Complete a scenario from Explore.", "safari", "leaf.fill", .quest, .one),
            ("The Harder One", "Complete a top-difficulty quest.", "stairs", "stairs.fill", .quest, .one),
            ("Quest Week", "Complete fifty quests in one calendar week.", "circle.grid.2x2.fill", "leaf.fill", .quest, .two),
            ("Opened Up", "Finish a quest with friends or family.", "circle.circle", "person.2.fill", .quest, .one),
            ("Told a Friend", "Share something honest in a friend quest.", "bubble.left", "bubble.left.fill", .quest, .one),
            ("Joined a Group", "Take part in a group quest.", "person.3", "person.3.fill", .quest, .one),
            ("Spoke in a Group", "Speak or contribute first in a group quest.", "hand.raised", "hand.raised.fill", .quest, .one),
            ("Made the Ask", "Complete a dating quest about asking someone out.", "envelope", "envelope.fill", .quest, .one),
            ("Said No Kindly", "Set a kind boundary in a family quest.", "hand.raised.fill", "hand.raised", .quest, .one),
            ("Family Table", "Speak up in a family quest.", "cup.and.saucer", "cup.and.saucer.fill", .quest, .one),
            ("Hard Talk at Home", "Finish a difficult family conversation quest.", "chair.lounge", "chair.lounge.fill", .quest, .one),
            ("Work Hello", "Introduce yourself in a work quest.", "handshake", "handshake.fill", .quest, .one),
            ("Spoke in a Meeting", "Contribute in a work meeting quest.", "mic", "mic.fill", .quest, .one),
            ("Courage I", "Reach a Courage score of 60.", "flame", "flame.fill", .skill, .one),
            ("Courage II", "Reach a Courage score of 75.", "flame", "flame.fill", .skill, .two),
            ("Courage III", "Reach a Courage score of 90.", "flame", "flame.fill", .skill, .three),
            ("Clarity I", "Reach a Clarity score of 60.", "drop", "drop.fill", .skill, .one),
            ("Clarity II", "Reach a Clarity score of 75.", "drop", "drop.fill", .skill, .two),
            ("Clarity III", "Reach a Clarity score of 90.", "drop", "drop.fill", .skill, .three),
            ("Presence I", "Reach a Presence score of 60.", "eye", "eye.fill", .skill, .one),
            ("Presence II", "Reach a Presence score of 75.", "eye", "eye.fill", .skill, .two),
            ("Presence III", "Reach a Presence score of 90.", "eye", "eye.fill", .skill, .three),
            ("Warmth I", "Reach a Warmth score of 60.", "sun.max", "sun.max.fill", .skill, .one),
            ("Warmth II", "Reach a Warmth score of 75.", "sun.max", "sun.max.fill", .skill, .two),
            ("Warmth III", "Reach a Warmth score of 90.", "sun.max", "sun.max.fill", .skill, .three),
            ("First Reflection", "Record your first voice reflection. Reflection tracking is not connected yet.", "waveform", "waveform.circle", .skill, .one),
            ("Five Reflections", "Record five voice reflections. Reflection tracking is not connected yet.", "waveform", "waveform.circle", .skill, .one),
            ("Twenty-Five Reflections", "Record twenty-five voice reflections. Reflection tracking is not connected yet.", "waveform", "waveform.circle", .skill, .two),
            ("Spoke Freely", "Record a voice reflection longer than two minutes. Reflection tracking is not connected yet.", "waveform", "mic.fill", .skill, .one),
            ("Reflected Seven Days", "Record reflections on seven consecutive days. Reflection tracking is not connected yet.", "chart.bar", "chart.bar.fill", .skill, .two),
            ("Looked Back", "Open Insights after completing a quest. Insight-view tracking is not connected yet.", "arrow.uturn.backward", "arrow.uturn.backward.circle", .skill, .one),
            ("First Calm", "Finish your first calm session.", "water.waves", "drop.fill", .calm, .one),
            ("Box Breath", "Finish a box-breathing session.", "square", "square.fill", .calm, .one),
            ("Picture It", "Finish an imagery session.", "mountain.2", "mountain.2.fill", .calm, .one),
            ("Grounded", "Finish a 5-4-3-2-1 session.", "circle.grid.3x3", "circle.grid.3x3.fill", .calm, .one),
            ("Mirror Moment", "Finish a mirror session.", "mirror", "mirror.fill", .calm, .one),
            ("Calm Before", "Finish a calm session within thirty minutes before a quest.", "water.waves", "drop.fill", .calm, .two),
            ("Ten Calm Sessions", "Finish ten calm sessions.", "water.waves", "drop.fill", .calm, .two),
            ("Hundred Calm Minutes", "Spend one hundred minutes in calm sessions.", "hourglass", "hourglass.bottomhalf.fill", .calm, .three),
            ("First Insight", "View the first written insight. Written insight tracking is not connected yet.", "lightbulb", "lightbulb.fill", .skill, .one),
            ("Personal Best", "Beat a previous score in any skill.", "arrow.up.right", "arrow.up.right.circle.fill", .skill, .one),
            ("Steady Week", "Keep all four skill scores within one point for seven days.", "equal", "equal.fill", .skill, .two),
            ("Comeback", "Raise a skill score after it dipped.", "chart.line.uptrend.xyaxis", "chart.line.uptrend.xyaxis.circle", .skill, .one)
        ]
        return catalog.enumerated().map { offset, row in
            Achievement(id: offset + 1, title: row.0, detail: row.1, symbol: row.2, leafSymbol: row.3, shape: row.4, tier: row.5, unlocked: unlock[offset + 1] ?? false)
        }
    }

    /// Whole days between two dates (ignores the time of day).
    private static func dayGap(_ previous: Date, _ next: Date, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: previous), to: calendar.startOfDay(for: next)).day ?? 0
    }
    /// True if the user came back after 3+ full days away.
    private static func hasReturnAfterBreak(_ quests: [Quest], calendar: Calendar) -> Bool {
        guard quests.count > 1 else { return false }
        for index in 1..<quests.count where dayGap(quests[index - 1].completedAt ?? quests[index - 1].date, quests[index].completedAt ?? quests[index].date, calendar) >= 4 { return true }
        return false
    }
    /// True if the user skipped exactly one day right after a run of 7, 14, 21... days.
    private static func hasRestDay(_ quests: [Quest], calendar: Calendar) -> Bool {
        guard quests.count > 1 else { return false }
        var activeDays = 1
        for index in 1..<quests.count {
            let gap = dayGap(quests[index - 1].completedAt ?? quests[index - 1].date, quests[index].completedAt ?? quests[index].date, calendar)
            if gap == 1 { activeDays += 1 }
            else if gap == 2 && activeDays >= 7 && activeDays.isMultiple(of: 7) { return true }
            else { activeDays = 1 }
        }
        return false
    }
}

// MARK: - Flat vector badge artwork
/// Medal artwork. Every value resolves through the theme so the badges belong to
/// the same palette as the screen that shows them.
private enum BadgePalette {
    static let teal = Theme.Colors.forest
    static let lightTeal = Theme.Colors.sage
    static let white = Theme.Colors.surfaceWhite
    static let cream = Theme.Colors.cream
    static let brown = Theme.Colors.textTitle
    static let gold = Theme.Colors.medalGold
    static let silver = Theme.Colors.medalSilver
    static let locked = Theme.Colors.lockedInk
}

/// Draws the outline for each badge family with `Path` (a list of points and curves).
struct AchievementBadgeShape: Shape {
    var kind: AchievementBadgeShapeKind
    func path(in rect: CGRect) -> Path {
        switch kind {
        case .quest: return Circle().path(in: rect)
        case .calm: return RoundedRectangle(cornerRadius: rect.width * 0.22, style: .continuous).path(in: rect)
        case .skill:
            var path = Path()
            path.addLines([
                CGPoint(x: rect.midX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.24),
                CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.76), CGPoint(x: rect.midX, y: rect.maxY),
                CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.76), CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.24)
            ])
            path.closeSubpath()
            return path
        case .streak:
            var path = Path()
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.16), control: CGPoint(x: rect.maxX * 0.88, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.minY + rect.height * 0.56))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: CGPoint(x: rect.maxX - rect.width * 0.14, y: rect.maxY - rect.height * 0.1))
            path.addQuadCurve(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.56), control: CGPoint(x: rect.minX + rect.width * 0.14, y: rect.maxY - rect.height * 0.1))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.16))
            path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY))
            path.closeSubpath()
            return path
        }
    }
}

/// One badge picture. Earned badges are filled; locked ones are just an outline.
struct AchievementBadgeView: View {
    let achievement: Achievement
    var size: CGFloat = 74
    // The outer ring colour: teal, silver or gold by tier, grey when locked.
    private var rim: Color {
        guard achievement.unlocked else { return BadgePalette.locked }
        switch achievement.tier { case .one: return BadgePalette.lightTeal; case .two: return BadgePalette.silver; case .three: return BadgePalette.gold }
    }
    var body: some View {
        let artSize = size * 0.76 // leaves 12% clear space on every side
        ZStack {
            if achievement.unlocked {
                AchievementBadgeShape(kind: achievement.shape).fill(rim)
                AchievementBadgeShape(kind: achievement.shape).fill(BadgePalette.teal).padding(artSize * 0.075)
                AchievementBadgeShape(kind: achievement.shape).stroke(BadgePalette.brown.opacity(0.38), lineWidth: 1).padding(artSize * 0.12)
            } else {
                AchievementBadgeShape(kind: achievement.shape)
                    .stroke(BadgePalette.locked, style: StrokeStyle(lineWidth: max(1.4, size * 0.035), lineJoin: .round))
                    .padding(artSize * 0.10)
            }
            Image(systemName: achievement.symbol)
                .font(.system(size: artSize * 0.31, weight: .regular))
                .foregroundStyle(achievement.unlocked ? BadgePalette.white : BadgePalette.locked)
                .frame(width: artSize * 0.45, height: artSize * 0.45)

            // The leaf symbol is a small subcomponent that makes the badge unique.
            // It sits at the bottom right of the main symbol.
            Image(systemName: achievement.leafSymbol)
                .font(.system(size: artSize * 0.14, weight: .bold))
                .foregroundStyle(achievement.unlocked ? BadgePalette.white.opacity(0.8) : BadgePalette.locked.opacity(0.5))
                .offset(x: artSize * 0.12, y: artSize * 0.12)
        }
        .frame(width: artSize, height: artSize)
        .frame(width: size, height: size)
        // VoiceOver reads the whole badge as one sentence instead of its parts.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(achievement.title), \(achievement.unlocked ? "earned" : "locked"), \(achievement.tier.title)")
    }
}

/// The grid of all badges. Tapping one opens its detail sheet.
struct ProfileOverViewAchievementsList: View {
    // The badge the user tapped. Setting it opens the sheet; `nil` closes it.
    @State private var selectedAchievement: Achievement?
    // @Query loads saved SwiftData rows and refreshes the screen when they change.
    @Query private var profiles: [Profile]
    @Query private var quests: [Quest]
    @Query private var calmDowns: [CalmDownModel]
    @Query private var insights: [InsightsModel]
    @Query private var onboardingStates: [OnboardingState]

    // Only quests that belong to the person on this phone.
    private var localQuests: [Quest] { quests.filter { $0.ownerID == CurrentUser.localID } }
    private var achievements: [Achievement] {
        Achievement.all(profile: profiles.first, onboardingCompleted: onboardingStates.contains(where: \.isCompleted), quests: localQuests, calmDowns: calmDowns, insights: insights)
    }
    private var unlockedCount: Int { achievements.filter(\.unlocked).count }
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(unlockedCount) of \(achievements.count) earned")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(BadgePalette.brown)
                    Spacer()
                    Text("\(achievements.count) badges").font(.caption).foregroundStyle(BadgePalette.brown.opacity(0.7))
                }
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(achievements) { item in
                        Button { selectedAchievement = item } label: { card(item) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 24)
        }
        .background(MokoBackdrop())
        .navigationTitle("Achievements")
        .navigationBarTitleDisplayMode(.large)
        // `.sheet(item:)` opens when `selectedAchievement` gets a value, and passes it in.
        .sheet(item: $selectedAchievement) { achievement in
            NavigationStack {
                ProfileOverViewAchievementDetailUnlocked(achievement: achievement)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    /// One tile in the grid: badge, title and "Earned · Tier 1".
    private func card(_ item: Achievement) -> some View {
        VStack(spacing: 9) {
            AchievementBadgeView(achievement: item, size: 74)
            Text(item.title)
                .mokoText(Theme.Typeface.cardTitle)
                .foregroundStyle(Theme.Colors.textTitle)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(minHeight: 38)
            Text("\(item.unlocked ? "Earned" : "Locked") · \(item.tier.title)")
                .mokoText(Theme.Typeface.badge)
                .foregroundStyle(item.unlocked ? Theme.Colors.sage : Theme.Colors.lockedInk)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 152)
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .mokoCard(fill: Theme.Card.fill)
    }
}

#Preview {
    NavigationStack { ProfileOverViewAchievementsList() }
        .modelContainer(for: [Profile.self, Quest.self, CalmDownModel.self, InsightsModel.self, OnboardingState.self], inMemory: true)
}

// ==========================================================================
// MARK: - AchievementDetailUnlocked
// ==========================================================================



struct ProfileOverViewAchievementDetailUnlocked: View {
    let achievement: Achievement

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer(minLength: 24)

            if achievement.unlocked {
                BadgeUnlockAnimation(achievement: achievement)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity)
            } else {
                AchievementBadgeView(achievement: achievement, size: 180)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 12)
            }

            Text(achievement.title)
                .mokoText(Theme.Typeface.profileName)
                .foregroundStyle(Theme.Colors.textTitle)
                .multilineTextAlignment(.center)

            Text(achievement.unlocked ? "Earned · \(achievement.tier.title)" : "Locked · \(achievement.tier.title)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(achievement.unlocked ? ProfilePalette.accent : ProfilePalette.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(ProfilePalette.grouped, in: Capsule())

            Text(achievement.detail)
                .mokoText(Theme.Typeface.body)
                .foregroundStyle(Theme.Colors.textBody)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 28)

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .background(MokoBackdrop())
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The earned badge: it grows in once, and you can drag sideways to tilt it.
private struct BadgeUnlockAnimation: View {
    let achievement: Achievement

    // The phone setting "Reduce Motion". If it is on, no grow and no tilt.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // False at the start, true once the badge has popped in.
    @State private var appeared = false

    // How far the badge is turned, in degrees. Follows the finger while dragging.
    @State private var tilt = 0.0

    /// The badge never turns more than this, so it can't flip over.
    private let maxTilt = 25.0

    var body: some View {
        AchievementBadgeView(achievement: achievement, size: 244)
            // Starts slightly smaller (never from zero) and grows to full size.
            .scaleEffect(appeared || reduceMotion ? 1 : 0.94)
            .opacity(appeared ? 1 : 0)
            // rotation3DEffect turns the badge like a coin spinning on a table.
            .rotation3DEffect(.degrees(reduceMotion ? 0 : tilt), axis: (x: 0, y: 1, z: 0))
            .gesture(tiltGesture)
            // A little "success" buzz when the badge appears.
            .sensoryFeedback(.success, trigger: appeared)
            // .onAppear runs when the badge first shows. It starts the pop-in.
            .onAppear {
                withAnimation(reduceMotion ? Theme.Motion.crossfade : Theme.Motion.mascotEntrance) {
                    appeared = true
                }
            }
    }

    /// Drag left or right to tilt. Let go and it springs back flat.
    private var tiltGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard !reduceMotion else { return }
                tilt = min(maxTilt, max(-maxTilt, value.translation.width / 4))
            }
            .onEnded { _ in
                withAnimation(Theme.Motion.snapBack) { tilt = 0 }
            }
    }
}

#Preview {
    NavigationStack {
        ProfileOverViewAchievementDetailUnlocked(
            achievement: Achievement(
                id: 6,
                title: "One Month",
                detail: "Practise on thirty consecutive days.",
                symbol: "calendar",
                leafSymbol: "leaf.fill",
                shape: .streak,
                tier: .two,
                unlocked: true
            )
        )
    }
}

// ==========================================================================
// MARK: - StreakCalendarView
// ==========================================================================


struct StreakCalendarView: View {
    // The day the user tapped.
    @State private var selectedDate: Date = Date()
    // SwiftData rows — the single source of truth for streak data.
    @Query private var activityRecords: [ActivityRecord]

    // Active days computed from ActivityRecord rows via StreakService.
    private var activeDates: Set<Date> { StreakService.shared.stats(from: activityRecords).activeDates }

    @State private var currentMonth: Date = Date()
    @State private var showingMonthPicker = false

    private let calendar = Calendar.current
    private let columns = Array(repeating: GridItem(.flexible()), count: 7)

    var body: some View {
        VStack(spacing: 16) {
            monthHeader
            weekdayHeaders
            calendarGrid
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.card, style: .continuous)
                .fill(MokoScreenTheme.Colors.surfaceWhite)
        )
        .overlay(
            RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.card, style: .continuous)
                .stroke(MokoScreenTheme.Colors.borderSubtle, lineWidth: 1)
        )
        .sheet(isPresented: $showingMonthPicker) {
            monthPickerSheet
        }
    }

    // MARK: - Month Header

    private var monthHeader: some View {
        HStack {
            Button(action: previousMonth) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .foregroundStyle(MokoScreenTheme.Colors.ctaAccent)
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: { showingMonthPicker = true }) {
                Text(monthYearString(from: currentMonth))
                    .mokoText(MokoScreenTheme.Typeface.cardTitle)
                    .foregroundStyle(MokoScreenTheme.Colors.textTitle)
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: nextMonth) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .foregroundStyle(MokoScreenTheme.Colors.ctaAccent)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Weekday Headers

    private var weekdayHeaders: some View {
        HStack(spacing: 0) {
            ForEach(calendar.shortWeekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Calendar Grid

    private var calendarGrid: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(daysInMonth().enumerated()), id: \.offset) { _, date in
                if let date = date {
                    CalendarDayView(
                        date: date,
                        isSelected: calendar.isDate(date, inSameDayAs: selectedDate),
                        isActive: activeDates.contains(where: { calendar.isDate($0, inSameDayAs: date) }),
                        isToday: calendar.isDateInToday(date),
                        isInCurrentMonth: calendar.isDate(date, equalTo: currentMonth, toGranularity: .month)
                    )
                    .onTapGesture { selectedDate = date }
                } else {
                    Color.clear.frame(height: 40)
                }
            }
        }
    }

    // MARK: - Month Picker Sheet

    private var monthPickerSheet: some View {
        NavigationStack {
            List {
                ForEach(0..<12) { monthOffset in
                    let date = calendar.date(byAdding: .month, value: monthOffset - 6, to: Date()) ?? Date()
                    Button(action: {
                        currentMonth = startOfMonth(for: date)
                        showingMonthPicker = false
                    }) {
                        HStack {
                            Text(monthYearString(from: date))
                                .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                            Spacer()
                            if calendar.isDate(date, equalTo: currentMonth, toGranularity: .month) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(MokoScreenTheme.Colors.ctaAccent)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Select Month")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { showingMonthPicker = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Helper Methods

    private func daysInMonth() -> [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: currentMonth),
              let monthFirstWeek = calendar.dateInterval(of: .weekOfMonth, for: monthInterval.start) else {
            return []
        }

        var days: [Date?] = []
        let totalDays = 42 // 6 weeks × 7 days
        for offset in 0..<totalDays {
            if let date = calendar.date(byAdding: .day, value: offset, to: monthFirstWeek.start) {
                days.append(date)
            }
        }
        return days
    }

    private func startOfMonth(for date: Date) -> Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
    }

    private func monthYearString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: date)
    }

    private func previousMonth() {
        if let newMonth = calendar.date(byAdding: .month, value: -1, to: currentMonth) {
            currentMonth = newMonth
        }
    }

    private func nextMonth() {
        if let newMonth = calendar.date(byAdding: .month, value: 1, to: currentMonth) {
            currentMonth = newMonth
        }
    }
}

// MARK: - Calendar Day View

struct CalendarDayView: View {
    let date: Date
    let isSelected: Bool
    let isActive: Bool
    let isToday: Bool
    let isInCurrentMonth: Bool

    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 4) {
            Text("\(calendar.component(.day, from: date))")
                .mokoText(isToday ? MokoScreenTheme.Typeface.button : MokoScreenTheme.Typeface.body)
                .foregroundStyle(dayTextColor)
                .frame(width: 34, height: 34)
                .background(dayBackground)
                .clipShape(Circle())
        }
        .frame(height: 42)
        .opacity(isInCurrentMonth ? 1 : 0.25)
        .accessibilityLabel(accessibilityLabel)
    }

    private var dayTextColor: Color {
        if isSelected { return MokoScreenTheme.Colors.textOnBrand }
        if isToday { return MokoScreenTheme.Colors.ctaAccent }
        if isActive { return MokoScreenTheme.Colors.textTitle }
        return MokoScreenTheme.Colors.textMuted
    }

    private var dayBackground: some View {
        Group {
            if isSelected {
                Circle().fill(MokoScreenTheme.Colors.ctaAccent)
            } else if isToday {
                Circle()
                    .stroke(MokoScreenTheme.Colors.ctaAccent, lineWidth: 2)
                    .background(Circle().fill(MokoScreenTheme.Colors.surfaceWhite))
            } else if isActive {
                Circle().fill(MokoScreenTheme.Colors.ctaAccent.opacity(0.18))
            } else {
                Circle().fill(Color.clear)
            }
        }
    }

    private var accessibilityLabel: String {
        let day = calendar.component(.day, from: date)
        if isActive { return "Day \(day), active" }
        if isToday { return "Day \(day), today" }
        return "Day \(day)"
    }
}

#Preview {
    StreakCalendarView()
        .modelContainer(for: [ActivityRecord.self], inMemory: true)
}

// ==========================================================================
// MARK: - StreakDetailView
// ==========================================================================


struct StreakDetailView: View {
    // SwiftData rows — the single source of truth for streak data.
    @Query private var activityRecords: [ActivityRecord]

    private let milestones = [7, 14, 21, 30, 60, 90, 180, 365]

    // Streak stats computed from ActivityRecord rows via StreakService.
    private var stats: StreakStats {
        StreakService.shared.stats(from: activityRecords)
    }

    private var currentStreak: Int { stats.currentStreak }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                streakCountSection
                milestonesSection
                calendarSection
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .padding(.vertical, 20)
        }
        .background(MokoBackdrop())
        .navigationTitle("Streak")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 1) Streak count

    private var streakCountSection: some View {
        VStack(spacing: 10) {
            // Flame uses centralized Lottie asset (loops appropriately, respects Reduce Motion).
            MokoLottieView(animation: .streakFlame)
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)

            Text("\(currentStreak)")
                .font(.system(size: 56, weight: .bold, design: .rounded))
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                .monospacedDigit()

            Text(currentStreak == 1 ? "day streak" : "days streak")
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(MokoScreenTheme.Colors.textBody)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .mokoCard(fill: MokoScreenTheme.Colors.surfaceWhite)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(currentStreak) day streak")
    }

    // MARK: - 2) Streak milestones

    private var milestonesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Milestones")
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)

            VStack(spacing: 10) {
                ForEach(milestones, id: \.self) { milestone in
                    milestoneRow(milestone: milestone)
                }
            }
        }
        .padding(16)
        .mokoCard(fill: MokoScreenTheme.Colors.surfaceWhite)
    }

    private func milestoneRow(milestone: Int) -> some View {
        let isCompleted = currentStreak >= milestone
        let nextMilestone = milestones.first(where: { $0 > currentStreak })
        let isCurrent = nextMilestone == milestone

        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(isCompleted ? MokoScreenTheme.Colors.ctaAccent : MokoScreenTheme.Colors.surfaceLavender)
                    .frame(width: 28, height: 28)
                if isCompleted {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(MokoScreenTheme.Colors.textOnBrand)
                } else {
                    Circle()
                        .stroke(isCurrent ? MokoScreenTheme.Colors.ctaAccent : MokoScreenTheme.Colors.borderSubtle, lineWidth: 2)
                        .frame(width: 28, height: 28)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("\(milestone) days")
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(isCompleted || isCurrent ? MokoScreenTheme.Colors.textTitle : MokoScreenTheme.Colors.textMuted)
                Text(statusText(for: milestone, isCompleted: isCompleted, isCurrent: isCurrent))
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(isCurrent ? MokoScreenTheme.Colors.ctaAccent : MokoScreenTheme.Colors.textBody)
            }

            Spacer()

            // Simple height marker so milestones read as "heights".
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(isCompleted ? MokoScreenTheme.Colors.ctaAccent : (isCurrent ? MokoScreenTheme.Colors.chartTertiary : MokoScreenTheme.Colors.borderSubtle))
                .frame(width: 6, height: milestoneHeight(for: milestone))
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func statusText(for milestone: Int, isCompleted: Bool, isCurrent: Bool) -> String {
        if isCompleted { return "Completed" }
        if isCurrent { return "\(max(0, milestone - currentStreak)) days to go" }
        return "Upcoming"
    }

    private func milestoneHeight(for milestone: Int) -> CGFloat {
        switch milestone {
        case 7: return 14
        case 14: return 18
        case 21: return 22
        case 30: return 26
        case 60: return 30
        case 90: return 34
        case 180: return 38
        default: return 42
        }
    }

    // MARK: - 3) Calendar

    private var calendarSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Calendar")
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)

            // Monthly calendar with completed days, today, missed/active distinction, and month navigation.
            StreakCalendarView()
        }
    }
}

#Preview {
    NavigationStack {
        StreakDetailView()
            .modelContainer(for: [ActivityRecord.self], inMemory: true)
    }
}
