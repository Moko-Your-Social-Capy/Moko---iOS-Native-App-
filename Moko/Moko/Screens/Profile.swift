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
import LocalAuthentication
import PhotosUI
import SwiftData
import SwiftUI
import UserNotifications


// ==========================================================================
// MARK: - ProfileOverView
// ==========================================================================


extension Notification.Name {
    // Posted when a deep link asks the app to open the Streak screen.
    static let openStreakDetail = Notification.Name("moko.openStreakDetail")
    // Posted when a Home Screen widget asks the app to switch tabs.
    static let openMokoTabFromWidget = Notification.Name("moko.openMokoTabFromWidget")
}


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
    @Query private var observations: [DebriefStatObservation]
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
            insights: insights,
            observations: observations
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

                        VStack(spacing: MokoLayout.Space.gapCard) {
                            identityBlock
                            levelProgressCard
                            statsRow
                            journeyCard
                            achievementsSection
                            settingsSection
                        }
                        .padding(.horizontal, MokoLayout.Space.profilePage)
                        // Clearance for the bigger avatar, which overlaps the hero seam.
                        .padding(.top, MokoLayout.Size.avatarExtraLarge / 2 + MokoLayout.Space.s4)
                        .padding(.bottom, MokoLayout.Space.s8)
                    }
                }
                .scrollIndicators(.hidden)
            }
            .toolbar(.hidden, for: .navigationBar)
            .tint(ProfilePalette.accent)
            // `.task` runs when the screen appears: start the count-up animation.
            .task { animateNumbersOnce() }
            // One full-screen page for every Profile screen: the `switch` picks which one to show.
            .fullScreenCover(item: $activeSheet) { sheet in
                switch sheet {
                case .editProfile:
                    ProfileOverViewEditProfile()
                case .badge(let achievement):
                    NavigationStack {
                        ProfileOverViewAchievementDetailUnlocked(achievement: achievement)
                    }
                case .streakDetail:
                    NavigationStack {
                        StreakDetailView()
                    }
                }
            }
        }
        // Open Streak Detail when a widget/deep link asks for it.
        .onReceive(NotificationCenter.default.publisher(for: .openStreakDetail)) { _ in
            openStreakDetail()
        }
    }

    /// Bigger avatar for the brighter profile section.
    private var avatar: some View {
        MokoProfileAvatar(level: level, photoData: profile?.profileImageData, size: MokoLayout.Size.avatarExtraLarge)
    }

    // MARK: - §3 Hero

    private var hero: some View {
        MokoProfileHero(title: "Profile",
                        onClose: { dismiss() },
                        onOverflow: { activeSheet = .editProfile },
                        height: MokoLayout.Size.heroLarge,
                        avatarSize: MokoLayout.Size.avatarExtraLarge) {
            avatar
        }
    }

    // MARK: - §4 Identity

    private var identityBlock: some View {
        VStack(spacing: 0) {
            Text(displayName)
                .mokoText(MokoFont.Typeface.profileName)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            // The handle sits under the name; the XP card below now owns the progress story.
            Text(handle.map { "@\($0)" } ?? "Moko member")
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.nightMuted)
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
                     plate: MokoColor.tangerine.opacity(0.14),
                     tint: MokoColor.tangerine,
                     fill: MokoColor.surface,
                     action: { openStreakDetail() }),
            MokoStat(id: 1,
                     symbol: "checkmark.seal.fill",
                     value: "\(animated(questsDone))",
                     label: "Quests done",
                     plate: MokoColor.skyTint,
                     tint: MokoColor.nightMuted,
                     fill: MokoColor.surface),
            MokoStat(id: 2,
                     symbol: "calendar",
                     value: "\(animated(totalActiveDays))",
                     label: "Active days",
                     plate: MokoColor.sunshineTint,
                     tint: MokoColor.sunshine,
                     fill: MokoColor.skyTint)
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
            VStack(alignment: .leading, spacing: MokoLayout.Space.s3) {
                Text("My Journey")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(MokoColor.night)

                MokoSegmented(titles: JourneyRange.allCases.map(\.title),
                              selection: $journeySelection)
            }

            HStack(alignment: .firstTextBaseline, spacing: Nudge.journeyValueGap) {
                Text("\(Int(total).formatted()) XP")
                    .mokoText(MokoFont.Typeface.journeyValue)
                    .foregroundStyle(MokoColor.tangerine)
                    .contentTransition(.numericText())

                Text(journeyRange.caption)
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                    .lineLimit(1)
            }
            .padding(.top, Nudge.journeyValueTop)

            // Clear Y-axis context for actual XP values.
            HStack {
                Text("XP earned")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MokoColor.night)
                Spacer()
                Text("Peak \(Int(buckets.map(\.xp).max() ?? 0).formatted()) XP")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MokoColor.nightMuted)
            }
            .padding(.top, 12)

            MokoWeekBars(values: buckets.map { $0.xp / tallest }, peak: peak, barHeight: 148)
                .padding(.top, 8)

            HStack(spacing: MokoWeekBars.spacing) {
                ForEach(buckets) { bucket in
                    Text(axisLabel(for: bucket.start))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MokoColor.night.opacity(0.9))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 8)
            .accessibilityHidden(true)
        }
        .padding(MokoLayout.Space.profileCard)
        .mokoCard(fill: MokoColor.surface)
        .animation(reduceMotion ? nil : MokoMotion.tap, value: journeySelection)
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
            : [GridItem(.adaptive(minimum: 140), spacing: MokoLayout.Space.s3)]
    }

    private var achievementsSection: some View {
        VStack(alignment: .leading, spacing: Nudge.sectionHeadGap) {
            HStack(spacing: MokoLayout.Space.s2) {
                Text("Achievements")
                    .mokoText(MokoFont.Typeface.section)
                    .foregroundStyle(MokoColor.night)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: MokoLayout.Space.s2)

                NavigationLink {
                    ProfileOverViewAchievementsList()
                        .toolbar(.hidden, for: .tabBar)
                } label: {
                    Text("View all")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.tangerine)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                }
                .accessibilityLabel("View all achievements")
            }

            // Let larger cards wrap instead of squeezing four badge names into one row.
            LazyVGrid(columns: badgeColumns, spacing: MokoLayout.Space.s3) {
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
        let plates = [MokoColor.skyTint,
                      MokoColor.skyTint,
                      MokoColor.sunshineTint,
                      MokoColor.skyTint]
        let tints = [MokoColor.sky,
                     MokoColor.nightMuted,
                     MokoColor.sky,
                     MokoColor.sky]
        return picked.enumerated().map { index, achievement in
            AchievementChipItem(achievement: achievement,
                                plate: plates[index % plates.count],
                                tint: tints[index % tints.count])
        }
    }

    // MARK: - §9 Settings

    private var settingsSection: some View {
        VStack(spacing: MokoLayout.Space.s3) {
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
                .mokoCard(fill: MokoLayout.Card.fill, radius: MokoLayout.Radius.chip)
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
        withAnimation(MokoMotion.tap) { countProgress = 1 }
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

/// The full-screen pages Profile can open. `Identifiable` is needed for `.fullScreenCover(item:)`.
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
    static let background = MokoColor.surface
    static let grouped = MokoColor.sunshineTint
    static let text = MokoColor.night
    static let secondary = MokoColor.nightMuted
    static let accent = MokoColor.skyTint
    static let lime = MokoColor.sunshineTint
    static let success = MokoColor.sky
    static let error = MokoColor.error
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

            // Signing out without an account would lock the user out of their own
            // progress, so it only shows when there is an account to sign out of.
            if AuthService().hasSavedAccount {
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
            }

            NavigationLink {
                ProfileOverViewDeleteAccountConfirm()
            } label: {
                Label("Delete Account", systemImage: "trash")
                    .labelStyle(MokoSettingsLabelStyle(isDestructive: true))
            }
        }
        .listRowBackground(MokoColor.surface)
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
        .listRowBackground(MokoColor.surface)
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
        .listRowBackground(MokoColor.surface)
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
            .foregroundStyle(MokoColor.night)
            .scrollContentBackground(.hidden)
            .background(MokoBackdrop())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar(.visible, for: .navigationBar)
            .tint(MokoColor.tangerine)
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

                // Lets the user change their onboarding life stage and relationship.
                NavigationLink {
                    PersonaSettingsView()
                } label: {
                    Label("Your life", systemImage: "person.2.fill")
                }

                NavigationLink {
                    AboutAndLegalSettingsView()
                } label: {
                    Label("About & Legal", systemImage: "info.circle")
                }
            }
            .listRowBackground(MokoColor.surface)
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

    // SwiftUI only: this is how the user leaves the app to Settings.
    @Environment(\.openURL) private var openURL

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
        // Deep link straight into this app's Settings page.
        if let url = URL(string: "app-settings:") { openURL(url) }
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
            .listRowBackground(MokoColor.surface)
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

    var body: some View {
        List {
            // Appearance: pick theme and light/dark mode (saved on device).
            Section {
                NavigationLink {
                    AppearanceSettingsView()
                } label: {
                    Label("Theme & Appearance", systemImage: "paintpalette")
                }
                NavigationLink {
                    WidgetTestLabView()
                } label: {
                    Label("Widgets & Lab", systemImage: "square.grid.2x2")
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
            .listRowBackground(MokoColor.surface)

            Section {
                NavigationLink {
                    ProfileOverViewNotifications()
                } label: {
                    Label("Reminders & Notifications", systemImage: "bell")
                }
            } header: {
                sectionTitle("Reminders")
            }
            .listRowBackground(MokoColor.surface)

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
                    .foregroundStyle(MokoColor.nightMuted)
            }
            .listRowBackground(MokoColor.surface)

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
            .listRowBackground(MokoColor.surface)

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
            .listRowBackground(MokoColor.surface)
        }
        .listStyle(.insetGrouped)
        .labelStyle(MokoSettingsLabelStyle())
        .foregroundStyle(MokoColor.night)
        // Larger rows stay easy to find and grow further when text needs to wrap.
        .environment(\.defaultMinListRowHeight, 72)
        .scrollContentBackground(.hidden)
        .background(MokoBackdrop())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .tint(MokoColor.tangerine)
    }

    private func sectionTitle(_ text: String) -> some View {
        // Section titles must stay readable in dark mode.
        Text(text)
            .foregroundStyle(MokoColor.nightMuted)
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
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Moko's look")
                    .mokoText(MokoFont.Typeface.title2)
                    .foregroundStyle(MokoColor.night)

                Text("Moko follows the Stitch design in every lighting condition.")
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(MokoColor.night.opacity(0.75))

                HStack(spacing: 16) {
                    colorSwatch("Sky", color: MokoColor.sky)
                    colorSwatch("Sunshine", color: MokoColor.sunshine)
                    colorSwatch("Night", color: MokoColor.night)
                    colorSwatch("Tangerine", color: MokoColor.tangerine)
                }
            }
            .padding(.horizontal, MokoLayout.Space.page)
            .padding(.vertical, 20)
        }
        .background(MokoBackdrop())
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
    }

    private func colorSwatch(_ title: String, color: Color) -> some View {
        VStack(spacing: 8) {
            Circle()
                .fill(color)
                .frame(width: 32, height: 32)
            Text(title)
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.night)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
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
    // False for someone who skipped the account step; they see "Create an account" instead of "Sign Out".
    @State private var hasAccount = AuthService().hasSavedAccount
    // Pushes the account screen for someone who skipped it during onboarding.
    @State private var showCreateAccount = false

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
                if !hasAccount {
                    Button {
                        showCreateAccount = true
                    } label: {
                        Label("Create an account", systemImage: "person.badge.plus")
                    }
                }
                Button {
                    showEditProfile = true
                } label: {
                    Label("Edit Profile", systemImage: "person")
                }
            }
            .listRowBackground(MokoColor.surface)
            Section {
                // ShareLink opens Apple's share sheet (AirDrop, Files, Mail…) with the JSON text.
                ShareLink(item: exportJSON) {
                    Label("Export my data", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("Your export contains your profile, quests, scores, calm sessions and onboarding answers.")
            }
            .listRowBackground(MokoColor.surface)
            Section {
                if hasAccount {
                    Button(role: .destructive) { showSignOut = true } label: {
                        Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                            .labelStyle(MokoSettingsLabelStyle(isDestructive: true))
                    }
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
            .listRowBackground(MokoColor.surface)
        }
        .listStyle(.insetGrouped)
        .labelStyle(MokoSettingsLabelStyle())
        // Keep account actions as easy to read and tap as the main Settings rows.
        .environment(\.defaultMinListRowHeight, 72)
        .foregroundStyle(MokoColor.night)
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
                SignInMethod.remember(provider: user.appMetadata["provider"]?.stringValue, email: user.email)
            }
            let method = SignInMethod.current()
            switch method {
            case .unknown: email = "On this device"
            case .email(let address): email = address ?? method.title
            default: email = method.title
            }
        }
        // Edit profile opens as a full page, like every other Profile screen.
        .fullScreenCover(isPresented: $showEditProfile) {
            ProfileOverViewEditProfile()
        }
        // The same account screen onboarding uses, without "Skip for now".
        .navigationDestination(isPresented: $showCreateAccount) {
            OnboardingEmailSignUpView { address in
                hasAccount = true
                email = address
                showCreateAccount = false
                // Save which provider was used, so this row shows Apple / Google / the email.
                Task {
                    if let user = try? await AuthService().getCurrentUser() {
                        SignInMethod.remember(provider: user.appMetadata["provider"]?.stringValue, email: user.email)
                    }
                }
            }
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
        .tint(MokoColor.tangerine)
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
                                         ? MokoColor.sky
                                         : MokoColor.error)
                }

                if let delivery = deliveryLabel {
                    LabeledContent("Delivery") {
                        Text(delivery)
                            .foregroundStyle(settings.notificationsDeliverNormally
                                             ? MokoColor.sky
                                             : MokoColor.error)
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
                            .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                    }
                }
                .buttonStyle(.plain)

                if settings.hasPendingReminder {
                    Label("Reminder scheduled", systemImage: "checkmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(MokoColor.sky)
                }
            } header: {
                Text("Daily reminder")
            } footer: {
                Text("Moko asks for notification access only when you turn on a reminder or tap Allow.")
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListRowHeight, 60)
        .tint(MokoColor.tangerine)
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
                    .foregroundStyle(MokoColor.nightMuted)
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
                .tint(MokoColor.tangerine)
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
        // Deep link into the app's notification settings page.
        if let url = URL(string: "app-settings:notifications") { openURL(url) }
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
    static let screenBg = MokoColor.skyTint
    static let deepGreen = MokoColor.tangerine
    static let cream = MokoColor.skyTint
    static let ink = MokoColor.night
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
                    .foregroundStyle(MokoColor.night)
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
                    ProfileOverViewDeleteFinalConfirmation()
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
        .tint(MokoColor.tangerine)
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
                Text("Face ID, Touch ID, or your device passcode works with Apple, Google, and email accounts.")
                    .foregroundStyle(ProfilePalette.text)
                if let error {
                    Text(error).foregroundStyle(ProfilePalette.error)
                }
            } footer: {
                Text("This action cannot be undone. Confirm with Face ID or your device passcode before deletion.")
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

        // LocalAuthentication checks the device owner with biometrics or the device passcode.
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else {
            error = "Set a device passcode in iPhone Settings before deleting your account."
            return
        }

        do {
            let verified = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Confirm your identity to delete your Moko account."
            )
            guard verified else {
                error = "Identity could not be verified. Your account has not been deleted."
                return
            }
        } catch {
            self.error = "Identity verification was cancelled or failed. Your account has not been deleted."
            return
        }

        do {
            // 1. Server first. If this throws we jump to `catch` and keep the local data.
            // Someone who never made an account has nothing on the server to delete.
            if AuthService().hasSavedAccount {
                try await AuthService().deleteAccount()
            }

            // 2. Remove every kind of SwiftData record from the phone.
            try modelContext.delete(model: Quest.self)
            try modelContext.delete(model: CalmDownModel.self)
            try modelContext.delete(model: InsightsModel.self)
            try modelContext.delete(model: DebriefStatObservation.self)
            try modelContext.delete(model: Profile.self)
            try modelContext.delete(model: OnboardingResponse.self)
            try modelContext.delete(model: OnboardingQuestion.self)
            try modelContext.delete(model: OnboardingState.self)
            try modelContext.save()

            // 3. Clear the small things saved outside SwiftData (drafts and settings).
            PendingDebriefStore.clear()
            DebriefDraftStore.clearAll()
            // Briefings are stored outside SwiftData too; remove them with the account.
            QuestBriefStore.clearAll()
            CurrentUser.reset()
            ["userName", "userAge", "moko.selectedCostumeLevel", "moko.hasCompletedOnboarding", "notifyDaily", "notifyStreak", "notifyQuests", "notifyCooldown"]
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

    /// Saves how the signed-in Supabase user logged in ("apple", "google" or "email"),
    /// so the Account and Edit Profile rows can show it.
    static func remember(provider: String?, email: String?) {
        guard let provider, ["apple", "google", "email"].contains(provider) else { return }
        let defaults = UserDefaults.standard
        defaults.set(provider, forKey: "moko.signInMethod")
        defaults.set(email, forKey: "moko.signInEmail")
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

    // SwiftUI only: this is how the user leaves the app to Settings.
    @Environment(\.openURL) private var openURL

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
    // Counters that drive the save outcome haptics.
    @State private var successTick = 0
    @State private var errorTick = 0
    @State private var warningTick = 0

    private let signInMethod = SignInMethod.current()
    /// false: no banner, the photo sits centred with a "Change photo" button.
    /// true:  a light-green banner behind the title, with the photo straddling its edge.
    private let showsBanner = false
    private let bannerHeight: CGFloat = 150
    private let avatarSize: CGFloat = 96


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
                    VStack(spacing: MokoLayout.Space.gapCard) {
                        if !showsBanner { photoBlock }
                        detailsCard
                        accountCard
                        if let saveError {
                            Text(saveError)
                                .mokoText(MokoFont.Typeface.caption)
                                .foregroundStyle(MokoColor.error)
                        }
                    }
                    .padding(.horizontal, MokoLayout.Space.page)
                    .padding(.top, showsBanner ? avatarSize / 2 + MokoLayout.Space.s7   // clears the avatar
                                               : MokoLayout.Space.s2)
                    .padding(.bottom, MokoLayout.Space.s6)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
            }
        }
        .onAppear(perform: loadProfile)
        // Each runs again whenever its picker changes, i.e. after the user picks an image.
        .task(id: photoItem) { await loadPhoto() }
        .interactiveDismissDisabled(isSaving)
        .tint(MokoColor.nightMuted)
        // Haptics: a small buzz for bad input, a pop for a saved change.
        .sensoryFeedback(.warning, trigger: warningTick)
        .sensoryFeedback(.success, trigger: successTick)
        .sensoryFeedback(.error, trigger: errorTick)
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
        MokoColor.skyTint
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 0,
                                          bottomLeadingRadius: MokoLayout.Radius.hero,
                                          bottomTrailingRadius: MokoLayout.Radius.hero,
                                          topTrailingRadius: 0,
                                          style: .continuous))
    }

    private var headerBar: some View {
        HStack {
            Text("Edit profile")
                .mokoText(MokoFont.Typeface.title2)
                .foregroundStyle(MokoColor.night)

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(MokoColor.surface.opacity(0.85)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, MokoLayout.Space.page)
        .padding(.top, MokoLayout.Space.s4)
        .padding(.bottom, showsBanner ? 0 : MokoLayout.Space.s2)
        .frame(maxHeight: showsBanner ? .infinity : nil, alignment: .top)
    }

    /// No-banner layout: centred photo plus an explicit button to change it.
    private var photoBlock: some View {
        VStack(spacing: MokoLayout.Space.s3) {
            avatarButton

            PhotosPicker(selection: $photoItem, matching: .images) {
                HStack(spacing: MokoLayout.Space.s1) {
                    Image(systemName: "photo")
                        .font(.system(size: 13, weight: .semibold))
                    Text(photoData == nil ? "Add photo" : "Change photo")
                        .mokoText(MokoFont.Typeface.button)
                }
                .foregroundStyle(MokoColor.nightMuted)
                .padding(.horizontal, MokoLayout.Space.s5)
                .frame(minHeight: 44)
                .background(Capsule().fill(MokoColor.skyTint))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, MokoLayout.Space.s2)
    }

    /// Tapping the avatar opens the photo library.
    private var avatarButton: some View {
        PhotosPicker(selection: $photoItem, matching: .images) {
            ZStack(alignment: .bottomTrailing) {
                avatarImage
                    .frame(width: avatarSize, height: avatarSize)
                    .clipShape(Circle())
                    .padding(5)
                    .background(Circle().fill(MokoColor.surface))

                Image(systemName: "camera.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(MokoColor.nightMuted))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(photoData == nil ? "Choose profile photo" : "Change profile photo")
    }

    @ViewBuilder
    private var avatarImage: some View {
        // Turn the saved photo bytes back into a picture. If that fails, show Moko instead.
        if let photoData, let image = MokoImageDecoder.image(from: photoData) {
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
        } else {
            MokoMascot(mood: .idle, size: avatarSize - 20)
                .padding(10)
                .background(MokoColor.skyTint)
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
                HStack(spacing: MokoLayout.Space.s1) {
                    Text("@")
                        .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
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
        VStack(alignment: .leading, spacing: MokoLayout.Space.s5) {
            content()
        }
        .padding(MokoLayout.Space.cardHorizontal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: MokoLayout.Radius.card, style: .continuous)
                .fill(MokoColor.surface)
        )
    }

    private func removeLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.error)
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
        VStack(alignment: .leading, spacing: MokoLayout.Space.s2) {
            Text(title)
                .mokoText(MokoFont.Typeface.fieldLabel)
                .foregroundStyle(MokoColor.nightMuted.opacity(0.75))

            content()
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(MokoColor.night)
                .padding(.horizontal, MokoLayout.Space.s4)
                .frame(minHeight: 52)
                .background(
                    RoundedRectangle(cornerRadius: MokoLayout.Radius.chip, style: .continuous)
                        .fill(error == nil ? MokoColor.skyTint
                                           : MokoColor.error.opacity(0.10))
                )

            if let error {
                Text(error)
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.error)
                    .padding(.horizontal, MokoLayout.Space.s1)
            }
        }
    }

    // MARK: Read-only rows

    private func readOnlyRow(title: String, value: String, symbol: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.s2) {
            Text(title)
                .mokoText(MokoFont.Typeface.fieldLabel)
                .foregroundStyle(MokoColor.nightMuted.opacity(0.75))

            HStack {
                Text(value)
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(MokoColor.nightMuted)
                Spacer()
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MokoColor.nightMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, MokoLayout.Space.s4)
            .frame(minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: MokoLayout.Radius.chip, style: .continuous)
                    .fill(MokoColor.skyTint)
            )

            Text(note)
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                .padding(.horizontal, MokoLayout.Space.s1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title) \(value), not editable")
    }

    private var signInRow: some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.s2) {
            Text("Sign-in method")
                .mokoText(MokoFont.Typeface.fieldLabel)
                .foregroundStyle(MokoColor.nightMuted.opacity(0.75))

            HStack(spacing: MokoLayout.Space.s3) {
                Image(systemName: signInMethod.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(MokoColor.nightMuted)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(MokoColor.sky.opacity(0.2).opacity(0.55)))

                VStack(alignment: .leading, spacing: 2) {
                    Text(signInMethod.title)
                        .mokoText(MokoFont.Typeface.cardTitle)
                        .foregroundStyle(MokoColor.night)
                    if let detail = signInMethod.detail {
                        Text(detail)
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 0)

                if case .unknown = signInMethod {} else {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(MokoColor.nightMuted)
                        .accessibilityHidden(true)
                }
            }
            .padding(MokoLayout.Space.s3)
            .background(
                RoundedRectangle(cornerRadius: MokoLayout.Radius.chip, style: .continuous)
                    .fill(MokoColor.skyTint)
            )
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Signed in with \(signInMethod.title)")
        }
    }

    // MARK: Pinned buttons

    private var actionBar: some View {
        VStack(spacing: MokoLayout.Space.s2) {
            Button(action: save) {
                Group {
                    if isSaving {
                        MokoInlineLoader(size: 20, tint: MokoColor.night)
                    } else {
                        Text("Save")
                            .mokoText(MokoFont.Typeface.button)
                    }
                }
                .foregroundStyle(MokoColor.night)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background {
                    MokoPrimaryButtonBackground(fill: MokoColor.tangerine)
                }
                .opacity(isValidForm ? 1 : 0.5)
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
            .accessibilityLabel("Save profile")

            // Only email accounts have a password to change.
            if signInMethod.isEmail, let onChangePassword {
                Button(action: onChangePassword) {
                    Text("Change password")
                        .mokoText(MokoFont.Typeface.button)
                        .foregroundStyle(MokoColor.nightMuted)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(MokoColor.skyTint))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, MokoLayout.Space.page)
        .padding(.top, MokoLayout.Space.s3)
        .padding(.bottom, MokoLayout.Space.s3)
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
        guard let raw = try? await photoItem?.loadTransferable(type: Data.self) else { return }
        // Re-encode through CoreGraphics so the database only keeps a small square JPEG.
        photoData = Self.centeredJPEG(raw, size: CGSize(width: 512, height: 512))
    }

    /// Crops the middle of a photo to `size` and saves it as a JPEG, which keeps the database small.
    private static func centeredJPEG(_ data: Data, size: CGSize) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let width = Int(size.width)
        let height = Int(size.height)
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        // Stretch the photo (keeping its aspect) into the square box, centred.
        let scale = max(CGFloat(width) / CGFloat(cgImage.width), CGFloat(height) / CGFloat(cgImage.height))
        let drawWidth = CGFloat(cgImage.width) * scale
        let drawHeight = CGFloat(cgImage.height) * scale
        context.interpolationQuality = .high
        context.draw(
            cgImage,
            in: CGRect(
                x: (CGFloat(width) - drawWidth) / 2,
                y: (CGFloat(height) - drawHeight) / 2,
                width: drawWidth,
                height: drawHeight
            )
        )
        guard let result = context.makeImage() else { return nil }
        let outData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(outData, "public.jpeg" as CFString, 1, nil) else { return nil }
        // The destination is created as a JPEG, so the drawn image is written out as one.
        CGImageDestinationAddImage(destination, result, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return outData as Data
    }

    /// Checks the form, updates (or creates) the Profile, then saves to disk.
    /// Age is never written here: it is read-only.
    private func save() {
        showValidation = true
        guard isValidForm else {
            warningTick += 1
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
            successTick += 1
            dismiss()
        } catch {
            errorTick += 1
            isSaving = false
            saveError = "Your changes could not be saved. Please try again."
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
    var background: Color = MokoColor.skyTint
    var ring: Color? = MokoColor.tangerine.opacity(0.18)
    // @AppStorage saves the picked outfit in UserDefaults, so it is remembered after the app closes.
    // Every view that uses the same key updates together.
    @AppStorage("moko.selectedCostumeLevel") private var selectedLevel = 1

    private var costume: MokoCostume { .selected(unlockedAt: level, selection: selectedLevel) }

    var body: some View {
        Group {
            // Turn the saved photo bytes back into a picture. If that fails, show Moko instead.
            if let photoData, let image = MokoImageDecoder.image(from: photoData) {
                Image(decorative: image, scale: 1)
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
                        .foregroundStyle(MokoColor.night)
                    Text("Level \(level) · \(MokoCostume.unlockedCount(for: level)) of \(MokoCostume.all.count) unlocked")
                        .font(.subheadline)
                        .foregroundStyle(MokoColor.nightMuted)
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
                    .foregroundStyle(MokoColor.nightMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            }
            .padding(.horizontal, MokoLayout.Space.page)
            .padding(.vertical, 16)
        }
        .background(MokoBackdrop())
        .navigationTitle("Moko’s wardrobe")
        .navigationBarTitleDisplayMode(.large)
        .tint(MokoColor.tangerine)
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
                    .fill(MokoColor.skyTint.opacity(isUnlocked ? 0.7 : 0.35))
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
                    .foregroundStyle(MokoColor.night)
                Text(isUnlocked ? "Unlocked · Level \(costume.level)" : "Unlocks at Level \(costume.level)")
                    .font(.subheadline)
                    .foregroundStyle(MokoColor.nightMuted)
            }

            Spacer(minLength: 8)

            Group {
                if isSelected && isUnlocked {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(MokoColor.tangerine)
                        .accessibilityLabel("Selected")
                } else if !isUnlocked {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(MokoColor.nightMuted)
                        .accessibilityLabel("Locked")
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
        .padding(14)
        .mokoCard(fill: MokoColor.surface)
    }
}

// ==========================================================================
// MARK: - AchievementsList
// ==========================================================================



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
    static func all(profile: Profile?, onboardingCompleted: Bool, quests: [Quest], calmDowns: [CalmDownModel], insights: [InsightsModel], observations: [DebriefStatObservation] = [], now: Date = .now, calendar: Calendar = .current) -> [Achievement] {
        // Finished quests, oldest first.
        let completed = quests.filter(\.isCompleted).sorted { ($0.completedAt ?? $0.date) < ($1.completedAt ?? $1.date) }
        func activityDate(_ quest: Quest) -> Date { quest.completedAt ?? quest.date }
        let friendsFamily = completed.filter { $0.category == .friends || $0.category == .family }
        let friends = completed.filter { $0.category == .friends }
        let family = completed.filter { $0.category == .family }
        let work = completed.filter { $0.category == .work }
        let dating = completed.filter { $0.category == .dating }
        // Only validated model-debrief observations count toward skill badges (Spec §18).
        let modelObs = observations.filter { $0.source == .modelDebrief && $0.applicable }
        func peakScore(for stat: Stat) -> Int {
            modelObs.filter { $0.skill == stat }.map(\.score).max() ?? 0
        }
        let courage = peakScore(for: .courage)
        let clarity = peakScore(for: .clarity)
        let presence = peakScore(for: .presence)
        let warmth = peakScore(for: .warmth)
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
            let recent = modelObs.filter {
                guard let age = calendar.dateComponents([.day], from: calendar.startOfDay(for: $0.date), to: calendar.startOfDay(for: now)).day else { return false }
                return (0..<7).contains(age)
            }
            guard Set(recent.map { calendar.startOfDay(for: $0.date) }).count == 7 else { return false }
            return Stat.allCases.allSatisfy { stat in
                let scores = recent.filter { $0.skill == stat }.map(\.score)
                guard let low = scores.min(), let high = scores.max(), !scores.isEmpty else { return false }
                return high - low <= 1
            }
        }
        // Skill scores in date order from modelDebrief observations only.
        let chronological = modelObs.sorted { $0.date < $1.date }
        let skillSeries = Stat.allCases.map { stat in
            chronological.filter { $0.skill == stat }.map(\.score)
        }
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
        func isCustom(_ quest: Quest) -> Bool { !quest.isFromLibrary && !DailyMissionService.isDailyMission(quest) }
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
            // Custom = written by the user: not from the Library and not an auto-made daily mission.
            16: quests.contains(where: isCustom), 17: completed.contains(where: isCustom),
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
            // Keep these numbers in step with the badge text in `catalog` (55, 56 and 20).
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
            ("Quest Week", "Complete five quests in one calendar week.", "circle.grid.2x2.fill", "leaf.fill", .quest, .two),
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
            ("Twenty-Five Calm Sessions", "Finish twenty-five calm sessions.", "water.waves", "drop.fill", .calm, .two),
            ("Three Hundred Calm Minutes", "Spend three hundred minutes in calm sessions.", "hourglass", "hourglass.bottomhalf.fill", .calm, .three),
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
    static let teal = MokoColor.sky
    static let lightTeal = MokoColor.skyTint
    static let white = MokoColor.surface
    static let cream = MokoColor.sunshineTint
    static let brown = MokoColor.night
    static let gold = MokoColor.sunshine
    static let silver = MokoColor.skyTint
    static let locked = MokoColor.nightMuted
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
    @Query private var observations: [DebriefStatObservation]
    @Query private var onboardingStates: [OnboardingState]

    // Only quests that belong to the person on this phone.
    private var localQuests: [Quest] { quests.filter { $0.ownerID == CurrentUser.localID } }
    private var achievements: [Achievement] {
        Achievement.all(profile: profiles.first, onboardingCompleted: onboardingStates.contains(where: \.isCompleted), quests: localQuests, calmDowns: calmDowns, insights: insights, observations: observations)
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
        // Opens a full page when `selectedAchievement` gets a value, and passes it in.
        .fullScreenCover(item: $selectedAchievement) { achievement in
            NavigationStack {
                ProfileOverViewAchievementDetailUnlocked(achievement: achievement)
            }
        }
    }

    /// One tile in the grid: badge, title and "Earned · Tier 1".
    private func card(_ item: Achievement) -> some View {
        VStack(spacing: 9) {
            AchievementBadgeView(achievement: item, size: 74)
            Text(item.title)
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .frame(minHeight: 38)
            Text("\(item.unlocked ? "Earned" : "Locked") · \(item.tier.title)")
                .mokoText(MokoFont.Typeface.badge)
                .foregroundStyle(item.unlocked ? MokoColor.sky : MokoColor.nightMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 152)
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .mokoCard(fill: MokoLayout.Card.fill)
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
    // Closes this page; it always opens as a full-screen page.
    @Environment(\.dismiss) private var dismiss
    // True while the one-time capybara unlock card is on screen.
    @State private var showCapyCard = false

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
                .mokoText(MokoFont.Typeface.profileName)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)

            Text(achievement.unlocked ? "Earned · \(achievement.tier.title)" : "Locked · \(achievement.tier.title)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(achievement.unlocked ? ProfilePalette.accent : ProfilePalette.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background(ProfilePalette.grouped, in: Capsule())

            Text(achievement.detail)
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(MokoColor.nightMuted)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(.horizontal, 28)

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .background(MokoBackdrop())
        // Show the capybara card once for each unlocked achievement.
        .overlay {
            if showCapyCard {
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    AchievementCard(title: achievement.title)
                        .padding(24)
                }
                .onTapGesture { showCapyCard = false }
            }
        }
        // Remember that this unlock card was already shown, so it appears only once.
        .task {
            let key = "moko.capy.achievement.\(achievement.id)"
            guard achievement.unlocked, !UserDefaults.standard.bool(forKey: key) else { return }
            UserDefaults.standard.set(true, forKey: key)
            showCapyCard = true
        }
        .navigationBarTitleDisplayMode(.inline)
        // Full-screen pages cannot be swiped away, so give them a close cross.
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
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
                withAnimation(reduceMotion ? MokoMotion.crossfade : MokoMotion.mascotEntrance) {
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
                withAnimation(MokoMotion.snapBack) { tilt = 0 }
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
    // SwiftData rows — the single source of truth for streak data.
    @Query private var activityRecords: [ActivityRecord]

    // Active days computed from ActivityRecord rows via StreakService.
    private var activeDates: Set<Date> { StreakService.shared.stats(from: activityRecords).activeDates }

    @State private var currentMonth: Date = Date()
    @State private var showingMonthPicker = false

    private let calendar = Calendar.current

    var body: some View {
        VStack(spacing: 16) {
            monthHeader
            weekdayHeaders
            weekRows
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: MokoLayout.Radius.card, style: .continuous)
                .fill(MokoColor.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: MokoLayout.Radius.card, style: .continuous)
                .stroke(MokoColor.night.opacity(0.08), lineWidth: 1)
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
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 36, height: 36)
                    .foregroundStyle(MokoColor.night)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous month")

            Spacer()

            Button(action: { showingMonthPicker = true }) {
                Text(monthYearString(from: currentMonth))
                    .mokoText(MokoFont.Typeface.cardTitle)
                    .foregroundStyle(MokoColor.night)
            }
            .buttonStyle(.plain)

            Spacer()

            Button(action: nextMonth) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 36, height: 36)
                    .foregroundStyle(MokoColor.night)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next month")
        }
    }

    // MARK: - Weekday Headers

    private var weekdayHeaders: some View {
        HStack(spacing: 0) {
            ForEach(Array(calendar.shortWeekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(String(symbol.prefix(2)))
                    .mokoText(MokoFont.Typeface.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(MokoColor.nightMuted)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Week Rows with Connected Streak Pills

    private var weekRows: some View {
        let weeks = weeksInMonth()

        return VStack(spacing: 10) {
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                weekRowView(week: week)
            }
        }
    }

    private func weekRowView(week: [Date]) -> some View {
        let runs = activeRuns(in: week)

        return GeometryReader { geo in
            let cellWidth = geo.size.width / 7

            ZStack(alignment: .leading) {
                // Continuous warm capsule behind each run of active days in this week.
                ForEach(runs, id: \.lowerBound) { run in
                    let count = CGFloat(run.count)
                    let width = count * cellWidth - 6
                    let offsetX = CGFloat(run.lowerBound) * cellWidth + 3

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [MokoColor.tangerine, MokoColor.tangerineEdge],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: max(36, width), height: 38)
                        .offset(x: offsetX)
                }

                // Day numbers drawn above the streak pills.
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, date in
                        let inMonth = calendar.isDate(date, equalTo: currentMonth, toGranularity: .month)
                        let active = inMonth && isActive(date)
                        let today = calendar.isDateInToday(date)

                        CalendarDayView(
                            date: date,
                            isSelected: false,
                            isActive: active,
                            isToday: today,
                            isInCurrentMonth: inMonth
                        )
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .frame(height: 40)
    }

    /// Finds contiguous column index ranges of active days inside the current month.
    private func activeRuns(in week: [Date]) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        var runStart: Int?

        for (index, date) in week.enumerated() {
            let inMonth = calendar.isDate(date, equalTo: currentMonth, toGranularity: .month)
            let active = inMonth && isActive(date)

            if active {
                if runStart == nil { runStart = index }
            } else if let start = runStart {
                runs.append(start..<index)
                runStart = nil
            }
        }
        if let start = runStart {
            runs.append(start..<week.count)
        }
        return runs
    }

    private func isActive(_ date: Date) -> Bool {
        activeDates.contains(where: { calendar.isDate($0, inSameDayAs: date) })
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
                                .foregroundStyle(MokoColor.night)
                            Spacer()
                            if calendar.isDate(date, equalTo: currentMonth, toGranularity: .month) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(MokoColor.tangerine)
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

    private func weeksInMonth() -> [[Date]] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: currentMonth),
              let firstWeek = calendar.dateInterval(of: .weekOfMonth, for: monthInterval.start) else {
            return []
        }

        var weeks: [[Date]] = []
        var weekStart = firstWeek.start

        while weekStart < monthInterval.end {
            var week: [Date] = []
            for dayOffset in 0..<7 {
                if let date = calendar.date(byAdding: .day, value: dayOffset, to: weekStart) {
                    week.append(date)
                }
            }
            weeks.append(week)
            guard let nextWeek = calendar.date(byAdding: .day, value: 7, to: weekStart) else { break }
            weekStart = nextWeek
        }
        return weeks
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
        Group {
            if isInCurrentMonth {
                Text("\(calendar.component(.day, from: date))")
                    .mokoText(isActive || isToday ? MokoFont.Typeface.button : MokoFont.Typeface.body)
                    .fontWeight(isActive || isToday ? .bold : .medium)
                    .foregroundStyle(dayTextColor)
                    .frame(width: 34, height: 34)
                    .background(dayBackground)
            } else {
                Color.clear
                    .frame(width: 34, height: 34)
            }
        }
        .frame(height: 38)
        .accessibilityLabel(accessibilityLabel)
    }

    private var dayTextColor: Color {
        if isActive { return MokoColor.surface }
        if isToday { return MokoColor.tangerineEdge }
        return MokoColor.nightMuted
    }

    private var dayBackground: some View {
        Group {
            if isToday && !isActive {
                Circle()
                    .stroke(MokoColor.tangerine, lineWidth: 2)
                    .background(Circle().fill(MokoColor.tangerine.opacity(0.12)))
            } else if isToday && isActive {
                Circle()
                    .stroke(MokoColor.surface.opacity(0.85), lineWidth: 2)
            } else {
                Color.clear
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

    private let allMilestones = [7, 14, 30, 60, 90, 180, 365]
    // Closes this page; it always opens as a full-screen page.
    @Environment(\.dismiss) private var dismiss

    // Streak stats computed from ActivityRecord rows via StreakService.
    private var stats: StreakStats {
        StreakService.shared.stats(from: activityRecords)
    }

    private var currentStreak: Int { stats.currentStreak }

    /// Shows 4 goal checkpoints: one completed milestone (when available) plus upcoming goals.
    private var goalMilestones: [Int] {
        if let firstUpcomingIndex = allMilestones.firstIndex(where: { $0 > currentStreak }) {
            let start = max(0, firstUpcomingIndex - 1)
            let end = min(allMilestones.count, start + 4)
            return Array(allMilestones[start..<end])
        }
        return Array(allMilestones.suffix(4))
    }

    private var targetGoal: Int {
        goalMilestones.last ?? 30
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                streakHeroSection
                calendarSection
                streakGoalSection
            }
            .padding(.horizontal, MokoLayout.Space.page)
            .padding(.vertical, 16)
        }
        .background(MokoColor.skyTint.ignoresSafeArea())
        .navigationTitle("Streak")
        .navigationBarTitleDisplayMode(.inline)
        // Full-screen pages cannot be swiped away, so give them a close cross.
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
    }

    // MARK: - 1) Current Streak Hero

    private var streakHeroSection: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(currentStreak)")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundStyle(MokoColor.tangerineEdge)
                    .monospacedDigit()

                Text(currentStreak == 1 ? "day streak!" : "day streak!")
                    .mokoText(MokoFont.Typeface.title2)
                    .foregroundStyle(MokoColor.night)

                if currentStreak == 0 {
                    Text("Complete a quest today to begin.")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.nightMuted)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 8)

            // Flame uses centralized Lottie asset (respects Reduce Motion).
            MokoLottieView(animation: .streakFlame)
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(currentStreak) day streak")
    }

    // MARK: - 2) Streak Calendar

    private var calendarSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Streak Calendar")
                .mokoText(MokoFont.Typeface.title2)
                .foregroundStyle(MokoColor.night)

            StreakCalendarView()
        }
    }

    // MARK: - 3) Streak Goal

    private var streakGoalSection: some View {
        let milestones = goalMilestones
        let target = max(targetGoal, 1)
        let progress = min(max(Double(currentStreak) / Double(target), 0), 1)

        return VStack(alignment: .leading, spacing: 12) {
            Text("Streak Goal")
                .mokoText(MokoFont.Typeface.title2)
                .foregroundStyle(MokoColor.night)

            VStack(alignment: .leading, spacing: 16) {
                // Shared progress bar with the streak number below it.
                ProgressHeader(progress: progress, streak: currentStreak)

                HStack {
                    ForEach(Array(milestones.enumerated()), id: \.element) { index, milestone in
                        if index > 0 { Spacer() }
                        goalBadge(milestone: milestone, isCompleted: currentStreak >= milestone)
                    }
                }

                Text("\(currentStreak) / \(targetGoal) DAYS")
                    .mokoText(MokoFont.Typeface.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(MokoColor.nightMuted)
                    .monospacedDigit()
            }
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: MokoLayout.Radius.card, style: .continuous)
                    .fill(MokoColor.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MokoLayout.Radius.card, style: .continuous)
                    .stroke(MokoColor.night.opacity(0.08), lineWidth: 1)
            )
        }
    }

    private func goalBadge(milestone: Int, isCompleted: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isCompleted ? MokoColor.tangerine : MokoColor.surface)
                .frame(width: 40, height: 38)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isCompleted ? MokoColor.tangerineEdge : MokoColor.tangerine.opacity(0.65),
                            lineWidth: 2
                        )
                )

            if isCompleted {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(MokoColor.surface)
            } else {
                Text("\(milestone)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(MokoColor.night)
                    .monospacedDigit()
            }
        }
        .accessibilityLabel("\(milestone) day goal, \(isCompleted ? "completed" : "upcoming")")
    }
}

#Preview {
    NavigationStack {
        StreakDetailView()
            .modelContainer(for: [ActivityRecord.self], inMemory: true)
    }
}
