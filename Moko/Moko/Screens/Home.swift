//
//  Home.swift
//  Moko
//
//  The signed-in home: the four tabs, the three Overview states and the
//  insights/calm-down summaries. Merged from MokoRootView and the homeScreens
//  files.
//

import Charts
import Foundation
import Lottie
import SwiftData
import SwiftUI


// ==========================================================================
// MARK: - MokoRootView
// ==========================================================================

private struct OpenMokoTabKey: EnvironmentKey {
    static let defaultValue: ((MokoTab) -> Void)? = nil
}

extension EnvironmentValues {
    var openMokoTab: ((MokoTab) -> Void)? {
        get { self[OpenMokoTabKey.self] }
        set { self[OpenMokoTabKey.self] = newValue }
    }
}


struct MokoRootView: View {

    // SwiftData's "save box", passed to the daily mission service.
    @Environment(\.modelContext) private var modelContext
    // Every saved quest, newest first. Redraws when a quest is added or changed.
    @Query(sort: \Quest.date, order: .reverse) private var quests: [Quest]

    // Which tab is showing.
    @State private var selectedTab: MokoTab = .overview
    // Which version of the Overview tab is showing.
    @State private var overviewMode: OverviewMode = .todo
    // Setting this opens the debrief full screen; nil closes it.
    @State private var debriefQuest: Quest?

    var body: some View {

        TabView(selection: $selectedTab) {

            // MARK: - Overview

            Tab(
                "Overview",
                systemImage: "square.grid.2x2.fill",
                value: .overview
            ) {
                overviewContent
            }

            // MARK: - Relax

            Tab(
                "Relax",
                systemImage: "figure.mind.and.body",
                value: .relax
            ) {
                RelaxScreen()
            }

            // MARK: - Simulate

            Tab(
                "Simulate",
                systemImage: "bubble.left.and.bubble.right",
                value: .simulate
            ) {
                SimulationTabView()
            }
        }

        // Native iOS tab bar minimization
        .tabBarMinimizeBehavior(.onScrollDown)
        .foregroundStyle(MokoColor.night)

        // Colour of the selected tab icon.
        .tint(MokoColor.sky)

        // Lets the quest debrief send the user back to a specific Overview state
        .environment(\.openOverview) { mode in
            selectedTab = .overview
            overviewMode = mode
        }
        .environment(\.openMokoTab) { tab in
            selectedTab = tab
        }
        // Opens the debrief over everything whenever `debriefQuest` is set.
        .fullScreenCover(item: $debriefQuest) { quest in
            QuestDebriefScreen(quest: quest) { outcome in
                handleDebriefOutcome(outcome, for: quest)
            }
        }
        .onChange(of: customQuestCount) { oldCount, newCount in
            // A new custom quest resets the Overview back to today's mission.
            // Library scenarios are started from Explore and must not affect it.
            if newCount > oldCount {
                overviewMode = .todo
            }
        }
        // `.task` runs once when the tabs first appear.
        .task {
            // 1. Pick up a debrief that was left unfinished in an earlier session.
            if let id = PendingDebriefStore.questID {
                if quests.contains(where: { $0.id == id }) {
                    overviewMode = .resume
                } else {
                    PendingDebriefStore.clear()   // that quest no longer exists
                }
            } else if quests.contains(where: { Calendar.current.isDateInToday($0.date) && $0.isCompleted }) &&
                      !quests.contains(where: { Calendar.current.isDateInToday($0.date) && !$0.isCompleted }) {
                // If all of today's missions are completed, show the countdown to tomorrow's quest.
                overviewMode = .debriefDone
            }

            // 2. Create today's daily mission (Apple Intelligence or the Mission Bank).
            await DailyMissionService.ensureDailyMission(in: modelContext, existingQuests: quests)
        }
    }

    // MARK: - Overview versions

    @ViewBuilder
    private var overviewContent: some View {
        switch overviewMode {
        case .todo:
            Overview(mission: Quest.todaysMission(from: quests))
        case .resume:
            OverviewResumeScreen(
                quest: pendingDebriefQuest,
                onSlideResume: presentPendingDebrief
            )
        case .debriefDone:
            OverviewDebriefDone()
        }
    }

    /// Custom quests only. Library scenarios live in Explore and never enter
    /// the Quests tab or the Overview mission.
    private var customQuestCount: Int {
        quests.filter { !$0.isFromLibrary }.count
    }

    /// The quest whose debrief was saved for later.
    private var pendingDebriefQuest: Quest? {
        guard let id = PendingDebriefStore.questID else { return nil }
        return quests.first(where: { $0.id == id })
    }

    /// Reopens the debrief for the quest that was left unfinished.
    private func presentPendingDebrief() {
        guard let quest = pendingDebriefQuest else { return }
        debriefQuest = quest
    }

    /// A debrief opened from the Overview tab sends the user to the matching version.
    private func handleDebriefOutcome(_ outcome: DebriefOutcome, for quest: Quest) {
        switch outcome {
        case .completed:
            PendingDebriefStore.clear()
            overviewMode = .debriefDone
        case .finishLater:
            PendingDebriefStore.save(quest)
            overviewMode = .resume
        case .leave:
            PendingDebriefStore.clear()
            overviewMode = .todo
        }
        debriefQuest = nil
    }
}

// MARK: - Preview

#Preview {
    MokoRootView()
        .modelContainer(
            for: [
                OnboardingState.self,
                OnboardingQuestion.self,
                OnboardingResponse.self,
                Profile.self,
                CalmDownModel.self,
                Quest.self,
                ActivityRecord.self,
                InsightsModel.self
            ],
            inMemory: true
        )
}

// ==========================================================================
// MARK: - Overview
// ==========================================================================


// Short name so the code below reads `MokoColor...` instead of `MokoColor...`.

struct Overview: View {
    /// The real quest shown as today's mission. Nil (previews only) means work it out here.
    let mission: Quest?

    init(mission: Quest? = nil) {
        self.mission = mission
    }

    // MARK: - State Properties

    // Every saved quest, newest first. Only used when no `mission` is passed in.
    @Query(sort: \Quest.date, order: .reverse) private var allQuests: [Quest]

    // This remembers only the quest skipped for today; it never deletes or edits the quest.
    @AppStorage("moko.skippedOverviewMission") private var skippedMissionKey = ""

    /// The quest on the mission card.
    private var activeMission: Quest {
        mission ?? Quest.todaysMission(from: allQuests)
    }

    private var skippedKeyForToday: String {
        "\(CurrentUser.localID)-\(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)"
    }

    var body: some View {
        OverviewScaffold {
            if skippedMissionKey == skippedKeyForToday {
                skippedMissionCard
            } else {
                missionCard(for: activeMission)
            }
        }
    }

    // MARK: - Mission

    /// Title, description, and actions for today's quest.
    private func missionCard(for quest: Quest) -> some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.gapInner) {
            Text(quest.title)
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)
                .fixedSize(horizontal: false, vertical: true)

            Text(missionDescription(for: quest))
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 16) {
                NavigationLink {
                    QuestDetailScreen(quest: quest)
                } label: {
                    Text("Start")
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                        .frame(maxWidth: .infinity)
                        .frame(height: MokoLayout.primaryButtonHeight)
                        .background {
                            MokoPrimaryButtonBackground(fill: MokoColor.tangerine)
                        }
                }
                .buttonStyle(.plain)

                Button("Skip for today") {
                    skippedMissionKey = skippedKeyForToday
                }
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.sky)
            }
            .padding(.top, MokoLayout.Space.gapSection)
        }
    }

    private var skippedMissionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Taking a pause is okay.")
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)
            Text("Your quest will still be here whenever you're ready.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.75))
            Button("Show today's quest") {
                skippedMissionKey = ""
            }
            .font(MokoFont.bodyBold)
            .foregroundStyle(MokoColor.sky)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoFlatCard()
    }

    /// A description built from the quest's notes or category and intensity.
    private func missionDescription(for quest: Quest) -> String {
        let trimmed = quest.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return "A \(quest.intensity.rawValue.lowercased()) \(quest.category.rawValue.lowercased()) quest. Take your time and go at your pace."
    }
}

#Preview {
    Overview()
        .modelContainer(
            for: [Profile.self, Quest.self, ActivityRecord.self, InsightsModel.self, CalmDownModel.self],
            inMemory: true
        )
}

// ==========================================================================
// MARK: - OverviewScaffold
// ==========================================================================


// Short name so the code below reads `MokoColor...` instead of `MokoColor...`.

struct OverviewScaffold<MissionCard: View>: View {
    private struct WeekDot: Identifiable {
        let date: Date
        let hasActivity: Bool
        var id: Date { date }
    }

    private struct LibraryPrompt: Identifiable {
        let title: String
        let category: QuestCategory
        let questTitle: String
        let notes: String
        var id: String { title }
    }

    private struct BadgeItem: Identifiable {
        let title: String
        let symbol: String
        let isUnlocked: Bool
        var id: String { title }
    }

    /// The content of the Mission card. The scaffold adds the card's padding and background.
    private let missionCard: MissionCard

    init(@ViewBuilder missionCard: () -> MissionCard) {
        self.missionCard = missionCard()
    }

    // `@Query` reads saved data and redraws this screen when it changes.
    @Query private var profiles: [Profile]
    @Query private var insights: [InsightsModel]
    @Query private var calmDowns: [CalmDownModel]
    @Query private var quests: [Quest]
    @Query private var activityRecords: [ActivityRecord]

    @State private var showRadarInfo: Bool = false      // "How your radar chart works" sheet
    @State private var openInsights: Bool = false       // set by the sheet's Continue button
    @State private var showInsights: Bool = false       // pushes InsightsView
    @State private var showProfile: Bool = false        // profile sheet
    // This opens the custom quest form from the Overview header.
    @State private var showNewQuest = false
    // These sheets keep the extra destinations reachable without more tabs.
    @State private var showQuestList = false
    @State private var showQuestLibrary = false
    // Shows placeholder cards while the mission / growth data are loading.
    @State private var isLoading = true

    // SwiftData saves library prompts added from this screen.
    @Environment(\.modelContext) private var modelContext
    // The shortcut buttons switch to the matching root tab.
    @Environment(\.openMokoTab) private var openMokoTab

    // Reads the session-end closure set by ContentView so we can dismiss the
    // profile sheet before the root screen transitions away.
    @Environment(\.endSession) private var endSession

    /// Today's numbers for the two Growth cards.
    private var data: OverviewData {
        OverviewData(insights: insights, calmDowns: calmDowns)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                MokoColor.surface

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        headerSection

                        if isLoading {
                            missionSkeleton
                                .padding(.top, MokoLayout.Space.s7)

                            progressSkeleton
                                .padding(.top, MokoLayout.Space.s7)
                        } else {
                            mokoCard
                                .padding(.top, MokoLayout.Space.s7)

                            xpAndStreakSection
                                .padding(.top, MokoLayout.Space.s4)

                            missionSection
                                .padding(.top, MokoLayout.Space.s7)

                            customQuestSection
                                .padding(.top, MokoLayout.Space.s7)

                            progressSection
                                .padding(.top, MokoLayout.Space.s7)

                            exploreSection
                                .padding(.top, MokoLayout.Space.s7)

                            quickLinksSection
                                .padding(.top, MokoLayout.Space.s7)

                            badgesSection
                                .padding(.top, MokoLayout.Space.s7)
                        }
                    }
                    .padding(.horizontal, MokoLayout.Space.page)
                    .padding(.bottom, MokoLayout.Space.tabBand)
                }
            }
            .task {
                isLoading = false
            }
            // Overview keeps its own header; pushed screens get the default bar and back button.
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showInsights) {
                InsightsView()
            }
            .sheet(isPresented: $showRadarInfo, onDismiss: {
                // Push Insights only after the sheet has fully closed,
                // otherwise the push and the sheet animation clash.
                if openInsights {
                    openInsights = false
                    showInsights = true
                }
            }) {
                RadarInfoSheet(onViewInsights: { openInsights = true })
            }
            .sheet(isPresented: $showProfile) {
                ProfileOverView()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
                    // Intercept endSession: dismiss this sheet first, then let
                    // ContentView switch the root screen once the sheet is gone.
                    .environment(\.endSession) { reason in
                        showProfile = false
                        // Give the sheet dismiss animation a beat before the root
                        // screen transitions, so there is no visual overlap.
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 350_000_000)
                            endSession?(reason)
                        }
                    }
            }
            .sheet(isPresented: $showNewQuest) {
                NewQuestScreen()
            }
            .sheet(isPresented: $showQuestList) {
                QuestsScreen()
            }
            .sheet(isPresented: $showQuestLibrary) {
                QuestLibraryView()
            }
        }
    }

    // MARK: - Skeletons

    /// Placeholder Mission card while the real mission is being prepared.
    private var missionSkeleton: some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.gapSection) {
            Text("Mission")
                .mokoText(MokoFont.Typeface.section)
                .foregroundStyle(MokoColor.night)

            VStack(alignment: .leading, spacing: MokoLayout.Space.gapCard) {
                MokoSkeletonView(style: MokoFont.Typeface.body, lines: 2)
                    .padding(.horizontal, MokoLayout.Space.cardHorizontal)
                    .padding(.vertical, MokoLayout.Space.cardVertical)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mokoFlatCard()
            }
        }
    }

    /// Placeholder Growth cards while insights / calm-down data are loading.
    private var progressSkeleton: some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.gapSection) {
            Text("Growth")
                .mokoText(MokoFont.Typeface.section)
                .foregroundStyle(MokoColor.night)

            VStack(alignment: .leading, spacing: MokoLayout.Space.gapCard) {
                MokoSkeletonView(style: MokoFont.Typeface.body, lines: 2)
                    .padding(.horizontal, MokoLayout.Space.cardHorizontal)
                    .padding(.vertical, MokoLayout.Space.cardVertical)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mokoFlatCard()
            }

            VStack(alignment: .leading, spacing: MokoLayout.Space.gapCard) {
                MokoSkeletonView(style: MokoFont.Typeface.body, lines: 2)
                    .padding(.horizontal, MokoLayout.Space.cardHorizontal)
                    .padding(.vertical, MokoLayout.Space.cardVertical)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mokoFlatCard()
            }
        }
    }

    // MARK: - Header

    /// Profile stays at the leading edge and the plus stays easy to reach.
    private var headerSection: some View {
        HStack(alignment: .center, spacing: MokoLayout.Space.s4) {
            avatarButton

            Text("Overview")
                .font(MokoFont.wordmark)
                .foregroundStyle(MokoColor.night)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 0)

            Button {
                showNewQuest = true
            } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 48, height: 48)
                    .background(MokoColor.skyTint, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Create a custom quest")
        }
        .padding(.top, MokoLayout.Space.s2)
    }

    private var avatarButton: some View {
        Button {
            showProfile = true
        } label: {
            avatarGlyph
                .frame(width: 48, height: 48)
                .background(MokoColor.sunshineTint, in: Circle())
                .overlay { Circle().strokeBorder(MokoColor.night, lineWidth: 2) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open profile")
    }

    /// The user's first two letters, or a person icon if there is no name yet.
    @ViewBuilder
    private var avatarGlyph: some View {
        if let name = profiles.first?.username, !name.isEmpty {
            Text(String(name.prefix(2)).uppercased())
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(MokoColor.night)
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: MokoLayout.Glyph.avatar, weight: .semibold))
                .foregroundStyle(MokoColor.night)
        }
    }

    // MARK: - Moko and progress

    private var mokoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Moko says")
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)

            Text("A little practice is enough for today.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night)
                .fixedSize(horizontal: false, vertical: true)

            Text("Costume \(costumeNumber) of 12")
                .font(.caption.weight(.semibold))
                .foregroundStyle(MokoColor.night)
                .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .leading)
        .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 24))
        .overlay(alignment: .bottomTrailing) {
            MokoMascot(mood: .wave, size: 106)
                .accessibilityHidden(true)
                .offset(x: 8, y: 12)
        }
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
    }

    private var xpAndStreakSection: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Costume progress")
                    Spacer()
                    Text("\(xpProgress) / 400 XP")
                        .monospacedDigit()
                }
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)

                // This bar fills toward the next costume as XP is earned.
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(MokoColor.skyTint)
                        Capsule()
                            .fill(MokoColor.sky)
                            .frame(width: geometry.size.width * CGFloat(xpProgress) / 400)
                    }
                }
                    .frame(height: 12)
                    .accessibilityLabel("Costume progress")
                    .accessibilityValue("\(xpProgress) of 400 XP")
            }
            .padding(16)
            .mokoFlatCard()

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Streak")
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                    Spacer()
                    Text("\(profiles.first?.currentStreak ?? 0) days")
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                }

                HStack(spacing: 0) {
                    ForEach(weekDots) { dot in
                        VStack(spacing: 6) {
                            Circle()
                                .fill(dot.hasActivity ? MokoColor.sky : MokoColor.skyTint)
                                .frame(width: 28, height: 28)
                                .overlay {
                                    if dot.hasActivity {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(MokoColor.night)
                                    }
                                }
                            Text(dot.date.formatted(.dateTime.weekday(.narrow)))
                                .font(.caption2)
                                .foregroundStyle(MokoColor.night)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            "\(dot.date.formatted(.dateTime.weekday(.wide))), \(dot.hasActivity ? "practice completed" : "no practice")"
                        )
                    }
                }
            }
            .padding(16)
            .mokoFlatCard()
        }
    }

    private var xp: Int {
        max(0, profiles.first?.xp ?? 0)
    }

    private var costumeNumber: Int {
        min(12, xp / 400 + 1)
    }

    private var xpProgress: Int {
        costumeNumber == 12 ? 400 : xp % 400
    }

    private var weekDots: [WeekDot] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let mondayOffset = (calendar.component(.weekday, from: today) + 5) % 7
        guard let monday = calendar.date(byAdding: .day, value: -mondayOffset, to: today) else {
            return []
        }

        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: monday) else {
                return nil
            }
            let completed = activityRecords.contains {
                $0.isCompleted && calendar.isDate($0.activityDate, inSameDayAs: date)
            }
            return WeekDot(date: date, hasActivity: completed)
        }
    }

    // MARK: - Quests and discovery

    private var customQuestSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Your quests")
                    .font(MokoFont.wordmark)
                    .foregroundStyle(MokoColor.night)
                Spacer()
                Button("See all") {
                    showQuestList = true
                }
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.sky)
            }

            let customQuests = quests
                .filter { $0.ownerID == CurrentUser.localID && !$0.isFromLibrary }
                .sorted { $0.date < $1.date }
                .prefix(3)

            if customQuests.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No custom quests yet")
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                    Text("Add a small step that feels right for you.")
                        .font(MokoFont.bodyMD)
                        .foregroundStyle(MokoColor.night.opacity(0.75))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .mokoFlatCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(customQuests)) { quest in
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .stroke(MokoColor.skyTint, lineWidth: 4)
                                Circle()
                                    .trim(from: 0, to: quest.isCompleted ? 1 : 0)
                                    .stroke(
                                        MokoColor.sky,
                                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                                    )
                                    .rotationEffect(.degrees(-90))
                                if quest.isCompleted {
                                    Image(systemName: "checkmark")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(MokoColor.night)
                                }
                            }
                            .frame(width: 30, height: 30)
                            .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(quest.title)
                                    .font(MokoFont.bodyBold)
                                    .foregroundStyle(MokoColor.night)
                                    .lineLimit(1)
                                Text(quest.isCompleted ? "Completed" : quest.category.rawValue)
                                    .font(.caption)
                                    .foregroundStyle(MokoColor.night.opacity(0.7))
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)

                        if quest.id != customQuests.last?.id {
                            Rectangle()
                                .fill(MokoColor.skyTint)
                                .frame(height: 1)
                        }
                    }
                }
                .mokoFlatCard()
            }
        }
    }

    private var exploreSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Explore")
                    .font(MokoFont.wordmark)
                    .foregroundStyle(MokoColor.night)
                Spacer()
                Button("Full library") {
                    showQuestLibrary = true
                }
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.sky)
            }

            ForEach(libraryPrompts) { prompt in
                HStack(spacing: 12) {
                    Image(systemName: prompt.category.symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(MokoColor.night)
                        .frame(width: 44, height: 44)
                        .background(MokoColor.sunshineTint, in: Circle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text(prompt.title)
                            .font(MokoFont.bodyBold)
                            .foregroundStyle(MokoColor.night)
                        Text(prompt.questTitle)
                            .font(.caption)
                            .foregroundStyle(MokoColor.night.opacity(0.7))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    Button(isPromptAdded(prompt) ? "Added" : "Add to quests") {
                        addLibraryPrompt(prompt)
                    }
                    .font(.caption.weight(.bold))
                    .foregroundStyle(MokoColor.night)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(MokoColor.skyTint, in: Capsule())
                    .disabled(isPromptAdded(prompt))
                }
                .padding(14)
                .mokoFlatCard()
            }
        }
    }

    private var libraryPrompts: [LibraryPrompt] {
        [
            LibraryPrompt(
                title: "College",
                category: .friends,
                questTitle: "Say hello after class",
                notes: "Choose a low-pressure moment to greet someone after class."
            ),
            LibraryPrompt(
                title: "Job",
                category: .work,
                questTitle: "Ask a coworker how their day is going",
                notes: "Try a short, friendly check-in with someone at work."
            ),
            LibraryPrompt(
                title: "Family",
                category: .family,
                questTitle: "Share one thing about your day",
                notes: "Tell a family member one small thing about your day."
            ),
            LibraryPrompt(
                title: "Dating",
                category: .dating,
                questTitle: "Ask one curious question",
                notes: "Ask someone you are getting to know a kind, open question."
            )
        ]
    }

    private func isPromptAdded(_ prompt: LibraryPrompt) -> Bool {
        quests.contains {
            $0.ownerID == CurrentUser.localID &&
            $0.isFromLibrary &&
            $0.title == prompt.questTitle
        }
    }

    private func addLibraryPrompt(_ prompt: LibraryPrompt) {
        guard !isPromptAdded(prompt) else { return }
        modelContext.insert(
            Quest(
                ownerID: CurrentUser.localID,
                title: prompt.questTitle,
                notes: prompt.notes,
                intensity: .easy,
                category: prompt.category,
                date: .now,
                xp: QuestIntensity.easy.xp
            )
        )
        modelContext.saveOrLog("add overview library quest")
    }

    private var quickLinksSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Quick practice")
                .font(MokoFont.wordmark)
                .foregroundStyle(MokoColor.night)

            HStack(spacing: 12) {
                quickLink(title: "Relax", symbol: "wind") {
                    openMokoTab?(.relax)
                }
                quickLink(title: "Simulate", symbol: "bubble.left.and.bubble.right") {
                    openMokoTab?(.simulate)
                }
            }
        }
    }

    private func quickLink(
        title: String,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: symbol)
                    .font(.title2.weight(.semibold))
                Text(title)
                    .font(MokoFont.bodyBold)
            }
            .foregroundStyle(MokoColor.night)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .padding(16)
            .mokoFlatCard()
        }
        .buttonStyle(.plain)
    }

    private var badgesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Badges")
                .font(MokoFont.wordmark)
                .foregroundStyle(MokoColor.night)

            HStack(spacing: 8) {
                ForEach(badges) { badge in
                    VStack(spacing: 8) {
                        Image(systemName: badge.symbol)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(MokoColor.night)
                            .frame(width: 42, height: 42)
                            .background(
                                badge.isUnlocked ? MokoColor.sunshineTint : MokoColor.skyTint,
                                in: Circle()
                            )
                        Text(badge.title)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(MokoColor.night)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .opacity(badge.isUnlocked ? 1 : 0.6)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(badge.isUnlocked ? "Unlocked" : "Locked")
                }
            }
            .padding(14)
            .mokoFlatCard()
        }
    }

    private var badges: [BadgeItem] {
        let completed = quests.filter {
            $0.ownerID == CurrentUser.localID && $0.isCompleted
        }.count
        let streak = profiles.first?.currentStreak ?? 0
        return [
            BadgeItem(title: "First quest", symbol: "star.fill", isUnlocked: completed >= 1),
            BadgeItem(title: "3-day streak", symbol: "flame.fill", isUnlocked: streak >= 3),
            BadgeItem(title: "10 quests", symbol: "rosette", isUnlocked: completed >= 10)
        ]
    }

    // MARK: - Mission

    private var missionSection: some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.gapSection) {
            HStack {
                Text("Today's quest")
                    .font(MokoFont.wordmark)
                    .foregroundStyle(MokoColor.night)
                Spacer()
                Button("See all") {
                    showQuestList = true
                }
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.sky)
            }

            missionCard
                .padding(.horizontal, MokoLayout.Space.cardHorizontal)
                .padding(.vertical, MokoLayout.Space.cardVertical)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mokoFlatCard()
        }
    }

    // MARK: - Growth

    private var progressSection: some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.gapSection) {
            Text("Your patterns")
                .font(MokoFont.wordmark)
                .foregroundStyle(MokoColor.night)

            // Insights card (opens the radar chart info sheet).
            // A Button (not onTapGesture) so VoiceOver reads it as tappable.
            Button {
                showRadarInfo = true
            } label: {
                insightsCard
            }
            .buttonStyle(.plain)

            Button {
                showInsights = true
            } label: {
                HStack(spacing: 8) {
                    Text("See your patterns")
                    Image(systemName: "arrow.right")
                        .accessibilityHidden(true)
                }
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.sky)
            }
            .buttonStyle(.plain)

            // Calm Down card (pushes the Summary screen).
            NavigationLink {
                SummaryView()
            } label: {
                calmDownCard
            }
            .buttonStyle(.plain)
        }
    }

    /// Today's overall score (the average of all four parameters) next to a small radar chart.
    private var insightsCard: some View {
        progressCard {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    cardHeader(title: "Insights")

                    Spacer(minLength: MokoLayout.Space.gapInner)

                    insightsDelta

                    Spacer(minLength: MokoLayout.Space.gapInner)

                    metric(value: "\(Int(data.insights.overall.rounded()))", unit: "overall")
                }

                MokoRadarChart(scores: data.insights)
                    .frame(width: MokoLayout.Size.radar, height: MokoLayout.Size.radar)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Change indicator between the last two debrief records.
    /// Green + arrow-up if improved, brown + arrow-down if declined, gray prompt if < 2 records.
    // A @ViewBuilder property lets the branches read like normal ifs.
    @ViewBuilder
    private var insightsDelta: some View {
        let sorted = insights.sorted { $0.date < $1.date }

        if sorted.count < 2 {
            // Not enough data yet
            Text("Try out one quest.")
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            let prev    = InsightsScores(records: [sorted[sorted.count - 2]])
            let current = InsightsScores(records: [sorted[sorted.count - 1]])

            if prev.overall > 0 {
                let diff   = current.overall - prev.overall
                let isUp   = diff >= 0
                let symbol = isUp ? "arrow.up.right" : "arrow.down.right"
                let color: Color = isUp ? MokoColor.sky : MokoColor.error

                HStack(spacing: 4) {
                    Image(systemName: symbol)
                        .font(.system(size: 24, weight: .semibold))
                    Text("\(abs(Int(diff.rounded())))")
                        .font(.system(size: 30, weight: .bold))
                }
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text("Try out one quest.")
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// Today's relax minutes next to a bar chart of the last six days.
    private var calmDownCard: some View {
        progressCard {
            ZStack(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 0) {
                    cardHeader(title: "Calm Down")

                    Spacer(minLength: MokoLayout.Space.gapInner)

                    calmDownLastExercise

                    Spacer(minLength: MokoLayout.Space.gapInner)

                    metric(value: "\(data.calmDownMinutes)", unit: "min")
                }

                MokoBarChart(values: data.calmDownBars)
                    .frame(width: MokoLayout.Size.barChart.width, height: MokoLayout.Size.barChart.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .accessibilityHidden(true)
            }
        }
    }

    /// Most recent exercise name, or a nudge if nothing has been done yet.
    private var calmDownLastExercise: some View {
        let title = calmDowns.max(by: { $0.date < $1.date })?.exerciseTitle

        return Text(title ?? "Try Relax")
            .mokoText(MokoFont.Typeface.body)
            .foregroundStyle(title != nil ? MokoColor.sky : MokoColor.nightMuted.opacity(0.75))
            .frame(maxWidth: .infinity, alignment: .leading)
            .lineLimit(1)
    }

    /// Shared shell for the two growth cards: elevated surface, full height, 18/20 insets.
    private func progressCard<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .padding(.horizontal, MokoLayout.Space.cardHorizontal)
            .padding(.vertical, MokoLayout.Space.cardVertical)
            .frame(maxWidth: .infinity, minHeight: MokoLayout.Size.progressCard, alignment: .leading)
            .mokoFlatCard()
    }

    /// Card title on the left, today's date and a chevron on the right.
    private func cardHeader(title: String) -> some View {
        HStack(alignment: .center, spacing: MokoLayout.Space.s2) {
            Text(title)
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(MokoColor.night)

            Spacer(minLength: 0)

            HStack(spacing: MokoLayout.Space.s1) {
                Text(Date.now.formatted(.dateTime.month(.abbreviated).day()))
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))

                Image(systemName: "chevron.right")
                    .font(.system(size: MokoLayout.Glyph.disclosure, weight: .semibold))
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                    .accessibilityHidden(true)
            }
        }
    }

    /// A big number with a small unit after it, e.g. "12 min".
    private func metric(value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: MokoLayout.Space.s1) {
            Text(value)
                .mokoText(MokoFont.Typeface.numeral)
                .foregroundStyle(MokoColor.night)

            Text(unit)
                .mokoText(MokoFont.Typeface.unit)
                .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
        }
    }
}

#Preview {
    OverviewScaffold {
        Text("Mission card content goes here")
    }
    .modelContainer(
        for: [Profile.self, Quest.self, ActivityRecord.self, InsightsModel.self, CalmDownModel.self],
        inMemory: true
    )
}

// ==========================================================================
// MARK: - OverviewDebriefDone
// ==========================================================================



struct OverviewDebriefDone: View {
    @State private var showConfetti = false
    @State private var hasAppeared = false

    var body: some View {
        OverviewScaffold {
            VStack(spacing: 0) {
                Text("No Active Quest")
                    .mokoText(MokoFont.Typeface.cardTitle)
                    .foregroundStyle(MokoColor.night)
                    .frame(maxWidth: .infinity, alignment: .leading)

                // Completion icon (decoration only, so VoiceOver skips it).
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 42, weight: .regular))
                    .foregroundStyle(MokoColor.nightMuted)
                    .padding(12)
                    .background(MokoColor.nightMuted.opacity(0.10), in: Circle())
                    .padding(.top, 24)
                    .accessibilityHidden(true)

                Text("All quests completed!")
                    .mokoText(MokoFont.Typeface.section)
                    .foregroundStyle(MokoColor.night)
                    .multilineTextAlignment(.center)
                    .padding(.top, 16)

                Text("You've finished today's quests. Discover more interesting challenges in the quest library.")
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(MokoColor.nightMuted)
                    .lineSpacing(4)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                countdown
                    .padding(.top, 26)
            }
        }
        .celebration($showConfetti, style: .confetti, duration: 3.5)
        .onAppear {
            if !hasAppeared {
                showConfetti = true
                hasAppeared = true
            }
        }
    }

    // MARK: - Countdown

    /// Dynamic countdown to midnight when the next daily quest drops.
    /// `TimelineView(.everyMinute)` recalculates the remaining time every minute.
    private var countdown: some View {
        TimelineView(.everyMinute) { context in
            HStack(spacing: 7) {
                Image(systemName: "clock")
                    .font(.system(size: 14, weight: .medium))
                    .accessibilityHidden(true)

                Text("New quest in")
                    .mokoText(MokoFont.Typeface.body)

                Text(Self.timeUntilTomorrow(from: context.date))
                    .mokoText(MokoFont.Typeface.slider)
                    .foregroundStyle(MokoColor.tangerine)
            }
            .foregroundStyle(MokoColor.nightMuted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(
                MokoColor.skyTint,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .accessibilityElement(children: .combine)
        }
    }

    /// Actual time left until midnight (next daily mission boundary), e.g. "12 hrs 48 mins" or "45 mins".
    static func timeUntilTomorrow(from now: Date) -> String {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let seconds = max(0, Int(tomorrow.timeIntervalSince(now)))
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60

        if hours > 0 {
            return "\(hours) hr\(hours == 1 ? "" : "s") \(minutes) min\(minutes == 1 ? "" : "s")"
        } else {
            return "\(max(1, minutes)) min\(minutes == 1 ? "" : "s")"
        }
    }
}

#Preview {
    OverviewDebriefDone()
        .modelContainer(
            for: [Profile.self, Quest.self, InsightsModel.self, CalmDownModel.self],
            inMemory: true
        )
}

// ==========================================================================
// MARK: - OverviewResumeScreen
// ==========================================================================



struct OverviewResumeScreen: View {
    /// The quest whose debrief is waiting to be finished.
    var quest: Quest? = nil

    /// Opens the debrief that was left unfinished.
    var onSlideResume: (() -> Void)? = nil

    /// Where the saved conversation stopped, so the user knows nothing was lost.
    private var resumeDescription: String {
        guard let quest, let draft = DebriefDraftStore.load(for: quest.id) else {
            return "Pick up where you left off and share how it went."
        }

        // Only accepted answers count; rejected gibberish never looks like completed coverage.
        let answered = draft.answers.count
        if answered == 0 {
            return "Your debrief is saved. Slide to answer the first question."
        }
        let label = answered == 1 ? "answer" : "answers"
        return "\(answered) \(label) saved. Slide to pick up where you left off."
    }

    var body: some View {
        OverviewScaffold {
            VStack(alignment: .leading, spacing: MokoLayout.Space.gapInner) {
                Text(quest?.title ?? "Unfinished Debrief")
                    .mokoText(MokoFont.Typeface.cardTitle)
                    .foregroundStyle(MokoColor.night)
                    .fixedSize(horizontal: false, vertical: true)

                Text(resumeDescription)
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(MokoColor.nightMuted)
                    .fixedSize(horizontal: false, vertical: true)

                // The pill opens the unfinished debrief straight away — no second button.
                MokoSlideControl(label: "Slide to Resume") {
                    onSlideResume?()
                }
                .padding(.top, MokoLayout.Space.gapSection)
            }
        }
    }
}

#Preview {
    OverviewResumeScreen()
        .modelContainer(
            for: [Profile.self, Quest.self, InsightsModel.self, CalmDownModel.self],
            inMemory: true
        )
}

// ==========================================================================
// MARK: - Radarinfosheet
// ==========================================================================


struct RadarInfoSheet: View {
    /// Called when "Continue" is tapped (the sheet then closes itself).
    var onViewInsights: () -> Void = {}

    // Closes this sheet.
    @Environment(\.dismiss) private var dismiss

    private let accent    = MokoColor.nightMuted
    private let soft      = MokoColor.skyTint
    private let titleDark = MokoColor.night
    private let gray      = MokoColor.nightMuted

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("How your radar chart works")
                        .mokoText(MokoFont.Typeface.title1)
                        .foregroundStyle(titleDark)

                    Text("Four scores, one shape. Here’s how to read it.")
                        .mokoText(MokoFont.Typeface.body)
                        .foregroundStyle(gray)
                }

                radar

                row(icon: "diamond",
                    title: "Four Corners",
                    text: "Each corner is one parameter: Clarity, Courage, Warmth and Presence.")

                row(icon: "diamond.inset.filled",
                    title: "Score Pattern",
                    text: "The further a point sits from the center, the higher that score. The outer ring represents 100.")

                row(icon: "text.alignleft",
                    title: "Closer Look",
                    text: "Under the chart, each parameter explains what shaped its score.")

                Button {
                    onViewInsights()
                    dismiss()
                } label: {
                    Text("Continue")
                        .mokoText(MokoFont.Typeface.cardTitle)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 25)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .controlSize(.large)
                .padding(.top, 4)
            }
            .padding(.horizontal, MokoLayout.Space.page)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .background { MokoBackdrop() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: Illustration

    /// A sample radar chart with fixed scores, labelled on all four sides.
    private var radar: some View {
        VStack(spacing: 8) {
            Text("Courage")

            HStack {
                Text("Clarity")

                MokoRadarChart(scores: InsightsScores(clarity: 65, courage: 85, presence: 72, warmth: 90))
                    .aspectRatio(1, contentMode: .fit)
                    .accessibilityHidden(true)

                Text("Presence")
            }

            Text("Warmth")
        }
        .mokoText(MokoFont.Typeface.caption)
        .foregroundStyle(gray)
        .frame(maxWidth: .infinity)
        .padding(MokoLayout.Space.cardHorizontal)
        .mokoCard()
    }

    // MARK: Row

    /// Icon tile on the left, title and explanation on the right.
    private func row(icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(accent)
                .frame(width: 44, height: 44)
                .background(soft, in: RoundedRectangle(cornerRadius: MokoLayout.Radius.inner, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .mokoText(MokoFont.Typeface.cardTitle)
                    .foregroundStyle(titleDark)
                Text(text)
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(gray)
            }
        }
    }
}

#Preview {
    Text("Overview")
        .sheet(isPresented: .constant(true)) {
            RadarInfoSheet()
        }
}

// ==========================================================================
// MARK: - Insightsview
// ==========================================================================


// MARK: - Model



enum InsightsRange: String, CaseIterable, Identifiable {
    case day = "Day"
    case week = "Week"
    case month = "Month"
    case year = "Year"

    var id: String { rawValue }

    /// Calendar unit used to find "today", "this week" or "this month"
    var component: Calendar.Component {
        switch self {
        case .day:   return .day
        case .week:  return .weekOfYear
        case .month: return .month
        case .year:  return .year
        }
    }
}

/// Average score of each parameter over a set of records.
struct InsightsScores {
    let clarity: Double
    let courage: Double
    let presence: Double
    let warmth: Double
        
    /// No saved entries
    static let zero = InsightsScores(clarity: 0, courage: 0, presence: 0, warmth: 0)

    /// Average of the four parameter averages
    var overall: Double { (clarity + courage + presence + warmth) / 4 }

    init(clarity: Double, courage: Double, presence: Double, warmth: Double) {
        self.clarity = clarity
        self.courage = courage
        self.presence = presence
        self.warmth = warmth
    }

    /// Each parameter = (sum of its scores) / (number of records). No records = 0.
    init(records: [InsightsModel]) {
        guard !records.isEmpty else {
            self = .zero
            return
        }

        let count = Double(records.count)
        clarity  = Double(records.reduce(0) { $0 + $1.clarity })  / count
        courage  = Double(records.reduce(0) { $0 + $1.courage })  / count
        presence = Double(records.reduce(0) { $0 + $1.presence }) / count
        warmth   = Double(records.reduce(0) { $0 + $1.warmth })   / count
    }
    
}

/// Everything one parameter card shows.
struct InsightsParameter: Identifiable {
    let name: String
    let score: Double
    /// "Core Strength", "Grounded & Steady" or "Growth Focus".
    let bandTitle: String
    let badgeColor: Color
    /// What the parameter means, in one line.
    let detail: String
    /// Advice for the user's current band.
    let analysis: String
    /// The relax exercise that helps this parameter.
    let supportedBy: String

    // The name never changes, so SwiftUI can animate the same card when the range changes.
    var id: String { name }
}

// MARK: - Screen

struct InsightsView: View {
    /// Every saved record, newest first. The selected range is filtered below.
    @Query(sort: \InsightsModel.date, order: .reverse) private var records: [InsightsModel]

    // Which segment is picked: Day, Week, Month or Year.
    @State private var range: InsightsRange = .day
    @State private var showOverallSparkles = false
    @State private var overallSparklesVersion = 0
    // Dynamic AFM parameter analysis store
    @State private var analysisStore = DynamicParameterAnalysisStore.shared


    private var accent: Color { MokoColor.sky }
    private var soft: Color { MokoColor.skyTint }
    private var titleColor: Color { MokoColor.night }
    private var bodyColor: Color { MokoColor.night }
    private var mutedColor: Color { MokoColor.night.opacity(0.7) }

    /// Records that fall in today / this week / this month / this year.
    private var rangeRecords: [InsightsModel] {
        guard let interval = Calendar.current.dateInterval(of: range.component, for: Date()) else {
            return []
        }
        return records.filter { interval.contains($0.date) }
    }

    /// Scores for the chosen range. If that range has no records yet, the all-time
    /// average is shown instead, so the screen isn't empty (the note explains this).
    private var scores: InsightsScores {
        if !rangeRecords.isEmpty {
            return InsightsScores(records: rangeRecords)
        }
        if !records.isEmpty {
            return InsightsScores(records: records)
        }
        return .zero
    }

    private var parameters: [InsightsParameter] {
        [
            parameterData(for: .courage, score: scores.courage),
            parameterData(for: .clarity, score: scores.clarity),
            parameterData(for: .presence, score: scores.presence),
            parameterData(for: .warmth, score: scores.warmth)
        ]
    }

    /// Builds one card's text and colours from the parameter and its score.
    private func parameterData(for stat: Stat, score: Double) -> InsightsParameter {
        let rounded = Int(score.rounded())
        let band = Band(score: rounded)

        let bandTitle: String
        switch band {
        case .strength: bandTitle = "Core Strength"
        case .steady:   bandTitle = "Grounded & Steady"
        case .growth:   bandTitle = "Growth Focus"
        }
        // Use score-based color (yellow/red/green logic)
        let badgeColor = colorForScore(score)

        let detail: String
        let supportedBy: String

        switch stat {
        case .courage:
            detail = "Moving toward social moments instead of stepping back."
            supportedBy = "Reflection & Debrief"
        case .clarity:
            detail = "Saying what you mean, directly, without hedging or over-explaining."
            supportedBy = "Grounding Exercise"
        case .presence:
            detail = "Being fully with the other person, not rehearsing or replaying in your head."
            supportedBy = "Box Breathing"
        case .warmth:
            detail = "Genuine engagement — taking in the other person's world and sharing your own."
            supportedBy = "Mirror Reflection"
        }

        // Dynamically generated by AFM based on actual scores (no hardcoding)
        let analysis = analysisStore.analysis(for: stat, score: score, band: band)

        return InsightsParameter(
            name: stat.title,
            score: score,
            bandTitle: bandTitle,
            badgeColor: badgeColor,
            detail: detail,
            analysis: analysis,
            supportedBy: supportedBy
        )
    }

    var body: some View {
        ZStack {
            MokoBackdrop()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // MARK: - Range Picker (theme-aware, readable in dark mode)
                    Picker("Range", selection: $range) {
                        ForEach(InsightsRange.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .tint(MokoColor.sky)
                    .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                    if records.isEmpty {
                        VStack(spacing: 12) {
                            MokoLottieView(animation: .empty, loopMode: .loop)
                                .frame(width: 140, height: 140)

                            Text("Your insights will appear here")
                                .mokoText(MokoFont.Typeface.cardTitle)
                                .foregroundStyle(titleColor)

                            Text("Complete your first quest and debrief to start tracking your growth.")
                                .mokoText(MokoFont.Typeface.body)
                                .foregroundStyle(bodyColor)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    } else {
                        radar
                        overallCard

                        // Keep your existing Social Pulse heading and parameter cards here.
                    }

                    Text("Social Pulse")
                        .mokoText(MokoFont.Typeface.section)
                        .foregroundStyle(titleColor)
                        .padding(.top, 8)

                    ForEach(parameters.enumerated(), id: \.element.id) { index, parameter in
                        parameterCard(parameter)
                            .mokoReveal(index: index)
                    }
                }
                .padding(.horizontal, MokoLayout.Space.page)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("Insights")
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(MokoColor.tangerine)
        .animation(.easeInOut, value: range)
        .onChange(of: scores.overall) { oldValue, newValue in
            guard newValue > oldValue, !records.isEmpty else {
                return
            }

            overallSparklesVersion += 1
            showOverallSparkles = true

            Task {
                try? await Task.sleep(for: .seconds(2))
                showOverallSparkles = false
            }
        }
        .task(id: scores.overall) {
            await analysisStore.refreshAnalysisIfNeeded(scores: scores)
        }
    }

    // MARK: Radar chart

    /// Radar chart with its four labels at the axis ends:
    /// top Courage, bottom Clarity, left Presence, right Warmth.
    private var radar: some View {
        InsightsAxisRadar(courage: scores.courage,
                          warmth: scores.warmth,
                          clarity: scores.clarity,
                          presence: scores.presence)
            .frame(maxWidth: 420)
            .aspectRatio(1.0, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .padding(MokoLayout.Space.cardHorizontal)
            .mokoCard()
    }

    // MARK: Overall

    private var overallCard: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading) {
                Text("Overall")
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(bodyColor)
                Text("\(Int(scores.overall.rounded()))")
                    .mokoText(MokoFont.Typeface.numeral)
                    .foregroundStyle(overallColor)
                    .contentTransition(.numericText())
            }

            Text(overallNote)
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(bodyColor)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoCard()
    }

    /// Red below 40, yellow below 70, green from 70 up.
    private var overallColor: Color {
        colorForScore(scores.overall)
    }

    /// The sentence next to the overall score. Explains where the number comes from.
    private var overallNote: String {
        let count = rangeRecords.count
        if count == 0 {
            if !records.isEmpty {
                return "Showing your all-time average across \(records.count) \(records.count == 1 ? "session" : "sessions"). Complete more quests to populate \(range.rawValue.lowercased()) data."
            }
            return "Complete your first quest and debrief to see your scores here."
        }
        let overall = Int(scores.overall.rounded())
        let rangeLabel = range == .day ? "today" : "this \(range.rawValue.lowercased())"
        let summaryLine: String
        switch overall {
        case 80...100: summaryLine = "Excellent across the board."
        case 65...79:  summaryLine = "Consistently strong performance."
        case 50...64:  summaryLine = "Solid foundation with clear growth areas."
        default:       summaryLine = "Early stages — every session builds momentum."
        }
        return "\(summaryLine) Average of \(count) \(count == 1 ? "entry" : "entries") for \(rangeLabel)."
    }

    // MARK: Parameter card

    private func parameterCard(_ parameter: InsightsParameter) -> some View {
        let parameterColor = colorForParameter(parameter.name)
        let scoreColor = colorForScore(parameter.score)
        
        return VStack(alignment: .leading, spacing: 14) {
            // Header: name + score + band badge
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    // Color-coded title based on parameter
                    Text(parameter.name)
                        .mokoText(MokoFont.Typeface.section)
                        .foregroundStyle(parameterColor)
                    Text(parameter.bandTitle)
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(scoreColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(soft, in: Capsule())
                }
                Spacer()
                Text("\(Int(parameter.score.rounded()))")
                    .mokoText(MokoFont.Typeface.numeral)
                    .foregroundStyle(scoreColor)
            }

            // Progress bar with parameter-specific color
            ProgressView(value: parameter.score, total: 100)
                .tint(parameterColor)
                .background(parameterColor.opacity(0.2))

            // What this parameter means
            Text(parameter.detail)
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(bodyColor)
                .fixedSize(horizontal: false, vertical: true)

            // Personalised analysis
            VStack(alignment: .leading, spacing: 6) {
                Label("Analysis", systemImage: "brain.head.profile")
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(parameterColor)
                Text(parameter.analysis)
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(bodyColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(20)
        .mokoCard()
    }
    
    /// Returns the matching Moko color for each parameter.
    private func colorForParameter(_ name: String) -> Color {
        switch name {
        case "Courage":
            return MokoColor.tangerine
        case "Clarity":
            return MokoColor.sky
        case "Presence":
            return MokoColor.sunshine
        case "Warmth":
            return MokoColor.sky
        default:
            return accent
        }
    }
    
    /// Returns a Moko palette color for the score range.
    private func colorForScore(_ score: Double) -> Color {
        if score < 40 {
            return MokoColor.tangerine
        } else if score < 70 {
            return MokoColor.sunshine
        } else {
            return MokoColor.sky
        }
    }
}

// MARK: - Preview with sample records

/// In-memory database preview so the sample data never touches the real app data.
private struct InsightsPreview: View {
    var body: some View {
        // An in-memory database, so preview data never touches the real app data.
        if let container = try? ModelContainer(
            for: InsightsModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        ) {
            InsightsPreviewScreen(container: container)
        } else {
            Text("Preview database could not be created")
        }
    }
}

/// Fills the in-memory database with sample rows, then shows the radar screen.
private struct InsightsPreviewScreen: View {
    let container: ModelContainer

    var body: some View {
        // Two entries today (average: clarity 56, courage 32, presence 42, warmth 78)
        // plus earlier entries so Week and Month differ from Day.
        InsightsPreviewScreen.seed(container)

        return NavigationStack {
            InsightsView()
        }
        .modelContainer(container)
    }

    /// Fills the in-memory database with sample rows, so the preview shows data.
    private static func seed(_ container: ModelContainer) {
        let calendar = Calendar.current
        let samples: [(daysAgo: Int, clarity: Int, courage: Int, presence: Int, warmth: Int)] = [
            (0, 50, 30, 40, 74),
            (0, 62, 34, 44, 82),
            (2, 70, 50, 62, 84),
            (4, 78, 58, 74, 90),
            (12, 85, 76, 80, 92)
        ]
        for sample in samples {
            let date = calendar.date(byAdding: .day, value: -sample.daysAgo, to: Date()) ?? Date()
            container.mainContext.insert(
                InsightsModel(courage: sample.courage,
                              clarity: sample.clarity,
                              presence: sample.presence,
                              warmth: sample.warmth,
                              date: date)
            )
        }
    }
}

#Preview {
    InsightsPreview()
}


// MARK: - Radar chart with labels at the axes

/// Four-axis radar. Vertex order is top, right, bottom, left:
///   top Courage, right Warmth, bottom Clarity, left Presence.
/// Scores are 0–100 and are clamped, so the shape never leaves the outer ring.
/// The four names sit outside the chart at the end of their axis, and the radius
/// is worked out from the available size so nothing is clipped on any device.
private struct InsightsAxisRadar: View {
    let courage: Double
    let warmth: Double
    let clarity: Double
    let presence: Double
    
    @Environment(\.colorScheme) private var colorScheme
    
    private var isDarkMode: Bool { colorScheme == .dark }

    private let levels: [Double] = [25, 50, 75, 100]
    private let sideLabelWidth: CGFloat = 66
    private let endLabelHeight: CGFloat = 44
    private let labelGap: CGFloat = 8

    private var grid: Color {
        isDarkMode ? MokoColor.tangerineEdge.opacity(0.2) : MokoColor.tangerine.opacity(0.25)
    }
    
    private var fillColor: Color {
        isDarkMode ? MokoColor.tangerineEdge.opacity(0.15) : MokoColor.tangerine.opacity(0.22)
    }
    
    private var strokeColor: Color {
        isDarkMode ? MokoColor.tangerineEdge : MokoColor.tangerine
    }

    /// 0...1 per axis, in the order top, right, bottom, left.
    private var fractions: [Double] {
        [courage, warmth, clarity, presence].map { min(max($0 / 100, 0), 1) }
    }

    var body: some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = max(30, min(geo.size.width / 2 - sideLabelWidth - labelGap,
                                     geo.size.height / 2 - endLabelHeight - labelGap))

            ZStack {
                // Rings: 25 / 50 / 75 dashed, 100 solid
                ForEach(levels, id: \.self) { level in
                    InsightsRadarShape(fractions: Array(repeating: level / 100, count: 4))
                        .stroke(grid, style: StrokeStyle(lineWidth: 1,
                                                         dash: level == 100 ? [] : [3, 3]))
                        .frame(width: radius * 2, height: radius * 2)
                        .position(center)
                }

                // Axes
                Path { path in
                    path.move(to: CGPoint(x: center.x, y: center.y - radius))
                    path.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                    path.move(to: CGPoint(x: center.x - radius, y: center.y))
                    path.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                }
                .stroke(grid, lineWidth: 1)

                // Level numbers beside the upper half of the vertical axis
                ForEach(levels, id: \.self) { level in
                    Text("\(Int(level))")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                        .position(x: center.x + 12, y: center.y - radius * level / 100 + 7)
                }

                // Value polygon
                InsightsRadarShape(fractions: fractions)
                    .fill(fillColor)
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)
                InsightsRadarShape(fractions: fractions)
                    .stroke(strokeColor,
                            style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    .frame(width: radius * 2, height: radius * 2)
                    .position(center)

                // Dots where each score meets its axis
                ForEach(0..<4, id: \.self) { index in
                    Circle()
                        .fill(strokeColor)
                        .frame(width: 8, height: 8)
                        .position(dot(index, center, radius))
                }

                // Names + scores outside the chart, at the end of each axis
                endLabel("Courage", courage)
                    .position(x: center.x,
                              y: center.y - radius - labelGap - endLabelHeight / 2)
                endLabel("Clarity", clarity)
                    .position(x: center.x,
                              y: center.y + radius + labelGap + endLabelHeight / 2)
                sideLabel("Presence", presence, alignment: .trailing)
                    .position(x: center.x - radius - labelGap - sideLabelWidth / 2,
                              y: center.y)
                sideLabel("Warmth", warmth, alignment: .leading)
                    .position(x: center.x + radius + labelGap + sideLabelWidth / 2,
                              y: center.y)
            }
        }
        // Smooth, subtle polygon update when the range (Day / Week / Month / Year) changes.
        .animation(.smooth(duration: 0.6), value: fractions)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Courage \(Int(courage.rounded())), Warmth \(Int(warmth.rounded())), Clarity \(Int(clarity.rounded())), Presence \(Int(presence.rounded()))")
    }

    private func endLabel(_ name: String, _ score: Double) -> some View {
        labelContent(name, score, textAlignment: .center)
            .frame(width: 110, height: endLabelHeight)
    }

    private func sideLabel(_ name: String, _ score: Double, alignment: Alignment) -> some View {
        labelContent(name, score, textAlignment: alignment == .trailing ? .trailing : .leading)
            .frame(width: sideLabelWidth, height: endLabelHeight, alignment: alignment)
    }

    private func labelContent(_ name: String, _ score: Double, textAlignment: HorizontalAlignment) -> some View {
        VStack(alignment: textAlignment, spacing: 1) {
            Text(name)
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(colorForParameterName(name))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text("\(Int(score.rounded()))")
                .mokoText(MokoFont.Typeface.body)
                .fontWeight(.semibold)
                .foregroundStyle(colorForScore(score))
                .contentTransition(.numericText())
        }
    }
    
    private func colorForParameterName(_ name: String) -> Color {
        switch name {
        case "Courage":
            return isDarkMode ? MokoColor.tangerineEdge : MokoColor.tangerine
        case "Clarity":
            return isDarkMode ? MokoColor.nightMuted : MokoColor.sky
        case "Presence":
            return isDarkMode ? MokoColor.tangerine : MokoColor.sunshine
        case "Warmth":
            return isDarkMode ? MokoColor.nightMuted : MokoColor.sky
        default:
            return isDarkMode ? MokoColor.tangerineEdge : MokoColor.tangerine
        }
    }
    
    private func colorForScore(_ score: Double) -> Color {
        if score < 40 {
            return isDarkMode ? MokoColor.tangerineEdge : MokoColor.tangerine
        } else if score < 70 {
            return isDarkMode ? MokoColor.tangerine : MokoColor.sunshine
        } else {
            return isDarkMode ? MokoColor.nightMuted : MokoColor.sky
        }
    }

    /// Point on axis `index` (0 top, 1 right, 2 bottom, 3 left) at the score's distance.
    private func dot(_ index: Int, _ center: CGPoint, _ radius: CGFloat) -> CGPoint {
        let d = CGFloat(fractions[index]) * radius
        switch index {
        case 0:  return CGPoint(x: center.x, y: center.y - d)
        case 1:  return CGPoint(x: center.x + d, y: center.y)
        case 2:  return CGPoint(x: center.x, y: center.y + d)
        default: return CGPoint(x: center.x - d, y: center.y)
        }
    }
}

/// Diamond with one vertex per axis (top, right, bottom, left) at the given 0–1 fractions.
/// Conforms to Animatable so the polygon morphs smoothly between two score sets.
private struct InsightsRadarShape: Shape {
    var fractions: [Double]

    var animatableData: InsightsAnimatableVector {
        get { InsightsAnimatableVector(values: fractions) }
        set { fractions = newValue.values }
    }

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let f = fractions + Array(repeating: 0, count: max(0, 4 - fractions.count))
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - r * f[0]))
        path.addLine(to: CGPoint(x: c.x + r * f[1], y: c.y))
        path.addLine(to: CGPoint(x: c.x, y: c.y + r * f[2]))
        path.addLine(to: CGPoint(x: c.x - r * f[3], y: c.y))
        path.closeSubpath()
        return path
    }
}

/// Lets SwiftUI animate an array of numbers.
private struct InsightsAnimatableVector: VectorArithmetic {
    var values: [Double]

    static var zero: InsightsAnimatableVector { InsightsAnimatableVector(values: []) }

    static func + (l: InsightsAnimatableVector, r: InsightsAnimatableVector) -> InsightsAnimatableVector {
        combine(l, r, +)
    }
    static func - (l: InsightsAnimatableVector, r: InsightsAnimatableVector) -> InsightsAnimatableVector {
        combine(l, r, -)
    }
    private static func combine(_ l: InsightsAnimatableVector, _ r: InsightsAnimatableVector,
                                _ op: (Double, Double) -> Double) -> InsightsAnimatableVector {
        let n = max(l.values.count, r.values.count)
        return InsightsAnimatableVector(values: (0..<n).map {
            op($0 < l.values.count ? l.values[$0] : 0, $0 < r.values.count ? r.values[$0] : 0)
        })
    }
    mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
}

// ==========================================================================
// MARK: - Summaryview
// ==========================================================================


// MARK: - Model

/// The segmented control options at the top of the screen.
enum SummaryRange: String, CaseIterable, Identifiable {
    case day = "Day"
    case week = "Week"
    case month = "Month"
    case year = "Year"

    var id: String { rawValue }
}

// MARK: - Chart Scale

/// The unit used on the chart's vertical axis.
enum SummaryChartUnit: String, Equatable {
    case seconds
    case minutes
    case hours

    /// How many seconds one unit is worth.
    var secondsPerUnit: Double {
        switch self {
        case .seconds: return 1
        case .minutes: return 60
        case .hours: return 3_600
        }
    }

    /// The short word drawn after an axis number ("20 sec", "5 min", "2 hr").
    var suffix: String {
        switch self {
        case .seconds: return "sec"
        case .minutes: return "min"
        case .hours: return "hr"
        }
    }

    /// Picks the unit from the tallest bar. Short sessions get a seconds scale
    /// and long ones get an hours scale, so the bars never look almost empty.
    static func best(forPeakSeconds peak: Double) -> SummaryChartUnit {
        if peak < 120 {
            return .seconds
        }

        if peak < 3_600 {
            return .minutes
        }

        return .hours
    }

    /// Turns saved seconds into the number the chart draws.
    func value(fromSeconds seconds: Double) -> Double {
        seconds / secondsPerUnit
    }
}

/// The vertical scale of the chart: unit, top value and gridline ticks.
/// Everything comes from the tallest bar, so the graph changes shape when the
/// user logs 20 seconds instead of 3 hours.
struct SummaryChartScale: Equatable {
    let unit: SummaryChartUnit
    let maxValue: Double
    let ticks: [Double]

    init(peakSeconds: Double) {
        let unit = SummaryChartUnit.best(forPeakSeconds: peakSeconds)
        self.unit = unit

        let peak = unit.value(fromSeconds: max(0, peakSeconds))

        guard peak > 0 else {
            maxValue = 1
            ticks = [0, 1]
            return
        }

        // A little room above the tallest bar keeps it off the top gridline.
        let target = peak * 1.1
        let step = Self.step(for: target / 3, unit: unit)
        let maxValue = max(step, (target / step).rounded(.up) * step)

        self.maxValue = maxValue
        ticks = Self.makeTicks(max: maxValue, step: step)
    }

    /// Round step sizes (1, 2, 5, 10 ...) so the labels stay easy to read.
    private static func step(for raw: Double, unit: SummaryChartUnit) -> Double {
        let candidates: [Double]

        switch unit {
        case .seconds, .minutes:
            candidates = [1, 2, 5, 10, 15, 30, 60]
        case .hours:
            candidates = [1, 2, 3, 4, 6, 12, 24]
        }

        if let candidate = candidates.first(where: { $0 >= raw }) {
            return candidate
        }

        // Very large totals (for example a whole year of sessions) need a
        // bigger step, so grow the next round number by powers of ten.
        let magnitude = pow(10, floor(log10(max(raw, 1))))
        let fraction = raw / magnitude

        let niceFraction: Double

        switch fraction {
        case ...1: niceFraction = 1
        case ...2: niceFraction = 2
        case ...5: niceFraction = 5
        default: niceFraction = 10
        }

        return niceFraction * magnitude
    }

    /// Builds ticks at 0, step, 2 × step ... up to the top value.
    private static func makeTicks(max: Double, step: Double) -> [Double] {
        guard step > 0 else {
            return [0, max]
        }

        var ticks: [Double] = []
        var value = 0.0

        // The tiny tolerance stops floating-point drift from adding a fifth tick.
        while value <= max + step * 0.0001 {
            ticks.append(value)
            value += step
        }

        return ticks
    }
}

/// One exercise's share of a chart bar. A bar can hold several of these when
/// the user did more than one exercise in the same hour, day, week or month.
struct SummaryBarSegment: Identifiable {
    let exerciseTitle: String
    let seconds: Double

    var id: String { exerciseTitle }
}

/// One bar in the chart (one hour, day, week or month).
struct SummaryBar: Identifiable {
    /// Where the bar sits on the time axis.
    let date: Date
    let label: String
    /// The exercises inside this bar. The chart stacks them so each exercise
    /// keeps its own colour.
    let segments: [SummaryBarSegment]
    /// True for the current hour/day/week/month. Drawn a little stronger.
    let isSelected: Bool

    /// Time saved for this bar, in seconds. The chart converts it to the picked unit.
    var seconds: Double {
        segments.reduce(0) { $0 + $1.seconds }
    }

    var id: Date { date }
}

/// One calm-down exercise colour for the chart. Every bar segment uses the
/// exercise's own light colour, and the activities list uses the same one.
enum CalmDownExercisePalette {
    /// A pale fill for bars and icon plates, plus a deeper ink so small icons
    /// and legend dots stay readable on a white card.
    private struct ExerciseColor {
        let fill: Color
        let ink: Color
    }

    // Clear, separate hues so exercises never blend together.
    private static let colors: [ExerciseColor] = [
        ExerciseColor(
            fill: MokoColor.skyTint,
            ink: MokoColor.nightMuted
        ),
        ExerciseColor(
            fill: MokoColor.sunshineTint,
            ink: MokoColor.tangerine
        ),
        ExerciseColor(
            fill: MokoColor.skyTint,
            ink: MokoColor.sky
        ),
        ExerciseColor(
            fill: MokoColor.skyTint,
            ink: MokoColor.nightMuted
        ),
        ExerciseColor(
            fill: MokoColor.tangerine.opacity(0.18),
            ink: MokoColor.tangerineEdge
        ),
        ExerciseColor(
            fill: MokoColor.skyTint,
            ink: MokoColor.sky
        ),
        ExerciseColor(
            fill: MokoColor.tangerine.opacity(0.18),
            ink: MokoColor.error
        )
    ]

    /// The light fill used in the chart and the activity icon plate.
    static func color(for exercise: String) -> Color {
        entry(for: exercise).fill
    }

    /// The deeper version of the same hue, used for the small icon glyph.
    static func ink(for exercise: String) -> Color {
        entry(for: exercise).ink
    }

    /// Known exercises keep the same colour every time; a new exercise gets a
    /// stable fallback colour.
    private static func entry(for exercise: String) -> ExerciseColor {
        switch exercise {
        case "Box Breathing":
            return colors[0]
        case "Grounding Exercise":
            return colors[1]
        case "Gentle Breathing":
            return colors[2]
        case "Imagery Guide":
            return colors[3]
        case "Mirror Reflection":
            return colors[4]
        default:
            // Add the letters together instead of using hashValue, because
            // hashValue changes on every app launch and the colour would jump.
            let seed = exercise.unicodeScalars.reduce(0) { $0 + Int($1.value) }
            return colors[seed % colors.count]
        }
    }
}

/// One row in the "All Activities" list.
struct SummaryActivity: Identifiable {
    let id = UUID()
    let name: String
    let icon: String
    let duration: String
}

/// A snapshot of the chart's shape. When it changes, the bars and gridlines animate.
struct SummaryChartAnimationKey: Equatable {
    let unit: SummaryChartUnit
    let maxValue: Double
    let values: [Double]
}

// MARK: - Summary Data

/// Everything the screen shows for one range, worked out from the saved sessions.
/// Plain maths only, so it is easy to test without the UI.
struct SummaryData {

    let totalText: String
    let bars: [SummaryBar]
    let chartStart: Date
    let chartEnd: Date
    /// Unit, top value and gridlines, all based on the tallest bar.
    let scale: SummaryChartScale
    /// The x-axis labels. The day chart drops some hours so the text never overlaps.
    let axisDates: [Date]
    let listTitle: String
    let sessionCount: Int
    let activities: [SummaryActivity]

    /// Short way to write `data.scale.unit` in the view.
    var unit: SummaryChartUnit { scale.unit }

    /// Top of the chart's y-axis in the picked unit.
    var maxValue: Double { scale.maxValue }

    /// Gridline values in the picked unit.
    var axisTicks: [Double] { scale.ticks }

    /// A small snapshot used to animate the chart when the numbers change.
    var animationKey: SummaryChartAnimationKey {
        SummaryChartAnimationKey(
            unit: scale.unit,
            maxValue: scale.maxValue,
            values: bars.map(\.seconds)
        )
    }

    /// Every exercise that appears in the current chart, in a stable order.
    /// The legend and the colour scale are built from this list.
    var exerciseTitles: [String] {
        Set(bars.flatMap { $0.segments.map(\.exerciseTitle) })
            .sorted()
    }

    var isEmpty: Bool {
        sessionCount == 0
    }

    init(
        range: SummaryRange,
        records: [CalmDownModel],
        now: Date = Date()
    ) {
        var calendar = Calendar.current

        // Monday is the first day of the week.
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4

        let interval = Self.period(Self.component(for: range), containing: now, in: calendar)

        // Only the sessions inside today / this week / this month / this year.
        let inRange = records.filter {
            interval.contains($0.date)
        }

        sessionCount = inRange.count

        totalText = Self.durationText(
            inRange.reduce(0) {
                $0 + $1.exerciseTime
            }
        )

        let chart = Self.makeBars(
            for: range,
            records: records,
            calendar: calendar,
            now: now
        )

        bars = chart.bars
        chartStart = chart.start
        chartEnd = chart.end

        let peakSeconds = chart.bars.map(\.seconds).max() ?? 0
        scale = SummaryChartScale(peakSeconds: peakSeconds)
        axisDates = Self.axisDates(
            for: range,
            bars: chart.bars,
            start: chart.start,
            end: chart.end
        )

        listTitle = Self.listTitle(for: range)

        switch range {

        case .day:
            // Today: one row per session, newest first.
            activities = inRange
                .sorted { $0.date > $1.date }
                .map {
                    SummaryActivity(
                        name: $0.exerciseTitle,
                        icon: Self.icon(for: $0.exerciseTitle),
                        duration: Self.durationText($0.exerciseTime)
                    )
                }

        case .week, .month, .year:
            // Longer ranges: one row per exercise, with its time added up.
            let totals = Dictionary(
                grouping: inRange,
                by: \.exerciseTitle
            )
            .mapValues {
                $0.reduce(0) {
                    $0 + $1.exerciseTime
                }
            }

            activities = totals
                .sorted {
                    $0.value > $1.value
                }
                .map {
                    SummaryActivity(
                        name: $0.key,
                        icon: Self.icon(for: $0.key),
                        duration: Self.durationText($0.value)
                    )
                }
        }
    }

    // MARK: Chart Axis Text

    /// Draws an axis number in the chart's current unit ("30 sec", "5 min", "2 hr").
    func axisText(_ value: Double) -> String {

        if value == 0 {
            return "0"
        }

        let rounded = value.rounded()

        if abs(value - rounded) < 0.0001 {
            return "\(Int(rounded)) \(scale.unit.suffix)"
        }

        // One decimal is enough for the rare in-between value.
        return String(format: "%.1f", value) + " \(scale.unit.suffix)"
    }

    // MARK: Helpers

    private static func listTitle(for range: SummaryRange) -> String {
        switch range {
        case .day:   return "Completed Today"
        case .week:  return "Completed This Week"
        case .month: return "Completed This Month"
        case .year:  return "Completed This Year"
        }
    }

    /// The whole day / week / month / year that contains `date`.
    /// `dateInterval` can return nil in theory, so this falls back to that single day
    /// instead of force unwrapping (`!`) and crashing.
    private static func period(
        _ component: Calendar.Component,
        containing date: Date,
        in calendar: Calendar
    ) -> DateInterval {
        calendar.dateInterval(of: component, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 24 * 60 * 60)
    }

    private static func component(
        for range: SummaryRange
    ) -> Calendar.Component {

        switch range {
        case .day:
            return .day

        case .week:
            return .weekOfYear

        case .month:
            return .month

        case .year:
            return .year
        }
    }

    // MARK: Generate Chart Bars

    /// Builds the bars for one range, and tells the chart which slice of time to draw.
    private static func makeBars(
        for range: SummaryRange,
        records: [CalmDownModel],
        calendar: Calendar,
        now: Date
    ) -> (
        bars: [SummaryBar],
        start: Date,
        end: Date
    ) {

        // Sessions between two dates, grouped by exercise so one bar can stack
        // every exercise done in that hour, day, week or month.
        func segments(
            from start: Date,
            to end: Date
        ) -> [SummaryBarSegment] {

            let inRange = records.filter {
                $0.date >= start && $0.date < end
            }

            let byExercise = Dictionary(
                grouping: inRange,
                by: \.exerciseTitle
            )

            return byExercise.map { title, sessions in
                SummaryBarSegment(
                    exerciseTitle: title,
                    seconds: sessions.reduce(0) {
                        $0 + $1.exerciseTime
                    }
                )
            }
            // A stable order keeps the stacked colours in the same order
            // from one bar to the next.
            .sorted {
                $0.exerciseTitle < $1.exerciseTitle
            }
        }

        // MARK: DAY - 24 Hourly Bars

        if range == .day {

            let interval = period(.day, containing: now, in: calendar)

            let bars = (0..<24).compactMap { hour -> SummaryBar? in

                guard let hourStart = calendar.date(
                    byAdding: .hour,
                    value: hour,
                    to: interval.start
                ),
                let hourEnd = calendar.date(
                    byAdding: .hour,
                    value: 1,
                    to: hourStart
                ) else {
                    return nil
                }

                let isSelected = calendar.component(
                    .hour,
                    from: now
                ) == hour

                let label = hourStart.formatted(
                    .dateTime.hour(.defaultDigits(amPM: .abbreviated))
                )

                return SummaryBar(
                    date: hourStart,
                    label: label,
                    segments: segments(
                        from: hourStart,
                        to: hourEnd
                    ),
                    isSelected: isSelected
                )
            }

            // Only draw the hours around the sessions, so the bars are not lost
            // among empty hours.
            let window = dayWindow(
                bars: bars,
                day: interval
            )

            // Keep just the bars inside the window. Every session is inside it,
            // so no saved time is hidden.
            let visibleBars = bars.filter {
                $0.date >= window.start && $0.date < window.end
            }

            return (
                visibleBars,
                window.start,
                window.end
            )
        }

        // MARK: WEEK - Monday to Sunday

        if range == .week {

            let interval = period(.weekOfYear, containing: now, in: calendar)

            let bars = (0..<7).compactMap { offset -> SummaryBar? in

                guard let dayStart = calendar.date(
                    byAdding: .day,
                    value: offset,
                    to: interval.start
                ),
                let dayEnd = calendar.date(
                    byAdding: .day,
                    value: 1,
                    to: dayStart
                ) else {
                    return nil
                }

                let isSelected = calendar.isDate(
                    dayStart,
                    inSameDayAs: now
                )

                // Short weekday name (e.g. Mon, Tue, Wed).
                let label = dayStart.formatted(
                    .dateTime.weekday(.abbreviated)
                )

                return SummaryBar(
                    date: dayStart,
                    label: label,
                    segments: segments(
                        from: dayStart,
                        to: dayEnd
                    ),
                    isSelected: isSelected
                )
            }

            return (
                bars,
                interval.start,
                interval.end
            )
        }

        // MARK: MONTH - Week 1, Week 2, Week 3...

        if range == .month {

            let monthInterval = period(.month, containing: now, in: calendar)
            // The week the month starts in (it may begin in the previous month).
            let firstWeek = period(.weekOfYear, containing: monthInterval.start, in: calendar)

            var cursor = firstWeek.start
            var weekNumber = 1

            var bars: [SummaryBar] = []

            while cursor < monthInterval.end {

                guard let nextWeek = calendar.date(
                    byAdding: .weekOfYear,
                    value: 1,
                    to: cursor
                ) else {
                    break
                }

                // Only count sessions inside the selected month.
                let effectiveStart = max(
                    cursor,
                    monthInterval.start
                )

                let effectiveEnd = min(
                    nextWeek,
                    monthInterval.end
                )

                let isSelected = now >= effectiveStart
                    && now < effectiveEnd

                // Short "W1" fits under a bar; the full "Week 1" was clipping.
                let label = "W\(weekNumber)"

                let axisDate = calendar.date(
                    byAdding: .day,
                    value: 3,
                    to: cursor
                ) ?? cursor

                bars.append(
                    SummaryBar(
                        date: axisDate,
                        label: label,
                        segments: segments(
                            from: effectiveStart,
                            to: effectiveEnd
                        ),
                        isSelected: isSelected
                    )
                )

                cursor = nextWeek
                weekNumber += 1
            }

            return (
                bars,
                firstWeek.start,
                cursor
            )
        }

        // MARK: YEAR - January to December

        let yearInterval = period(.year, containing: now, in: calendar)

        let bars = (1...12).compactMap { month -> SummaryBar? in

            guard let monthStart = calendar.date(
                from: DateComponents(
                    year: calendar.component(.year, from: now),
                    month: month,
                    day: 1
                )
            ),
            let nextMonth = calendar.date(
                byAdding: .month,
                value: 1,
                to: monthStart
            ) else {
                return nil
            }

            let isSelected = calendar.component(
                .month,
                from: now
            ) == month

            let label = monthStart.formatted(
                .dateTime.month(.abbreviated)
            )

            // Position the month label near the middle of the month.
            let axisDate = calendar.date(
                byAdding: .day,
                value: 14,
                to: monthStart
            ) ?? monthStart

            return SummaryBar(
                date: axisDate,
                label: label,
                segments: segments(
                    from: monthStart,
                    to: nextMonth
                ),
                isSelected: isSelected
            )
        }

        return (
            bars,
            yearInterval.start,
            yearInterval.end
        )
    }

    // MARK: Focus The Day Chart

    /// Picks the part of the day the chart should draw. It covers every hour
    /// with a session, one hour of breathing room on each side, and never less
    /// than four hours. Empty days show the whole day.
    private static func dayWindow(
        bars: [SummaryBar],
        day: DateInterval
    ) -> (start: Date, end: Date) {

        // The Day chart groups sessions into one-hour bars, so a bar is one hour wide.
        let hour: TimeInterval = 60 * 60

        // Four hours stops one short session from looking like a thin needle.
        // A clock-change day can be shorter, so never ask for more than one day.
        let minimumWindow = min(4 * hour, day.duration)

        // Hours that hold saved time.
        let activeBars = bars.filter { $0.seconds > 0 }
        let activeDates = activeBars.map(\.date)

        guard let firstActive = activeDates.min(),
              let lastActive = activeDates.max() else {
            // Nothing saved: there is no chart to draw, so show the whole day.
            return (day.start, day.end)
        }

        // The last active bar covers its own full hour.
        let dataEnd = min(lastActive + hour, day.end)

        // One empty hour on each side keeps the bars away from the card edges.
        var start = firstActive - hour
        var end = dataEnd + hour

        // Some days do not have four hours of data, so grow the window evenly.
        let span = end.timeIntervalSince(start)
        if span < minimumWindow {
            let extra = (minimumWindow - span) / 2
            start -= extra
            end += extra
        }

        // Keep the window inside the day. When one side hits midnight, move the
        // extra room to the other side so the window keeps its length.
        if start < day.start {
            end += day.start.timeIntervalSince(start)
            start = day.start
        }

        if end > day.end {
            start -= end.timeIntervalSince(day.end)
            end = day.end
        }

        start = max(start, day.start)
        end = min(end, day.end)

        // Half an hour of blank space beside the first and last bar stops the
        // chart edge from cutting a bar in half.
        let edgeRoom = hour / 2

        return (
            max(day.start, start - edgeRoom),
            min(day.end, end + edgeRoom)
        )
    }

    // MARK: X-Axis Labels

    /// The dates that get a label under the chart. The day view thins them out
    /// when many hours are visible, and the year view skips every other month,
    /// so the labels never overlap.
    private static func axisDates(
        for range: SummaryRange,
        bars: [SummaryBar],
        start: Date,
        end: Date
    ) -> [Date] {

        guard range == .day else {

            guard range == .year else {
                return bars.map(\.date)
            }

            // Twelve month names are too wide for a phone, so show six.
            return bars.enumerated().compactMap { index, bar in
                index.isMultiple(of: 2) ? bar.date : nil
            }
        }

        let visibleHours = max(end.timeIntervalSince(start) / 3_600, 1)
        let labelStride = max(1, Int((visibleHours / 6).rounded(.up)))

        // Labels need room on both sides, or the chart clips the first and last
        // one. Twenty minutes is about the width of a short hour label.
        let edgeGap: TimeInterval = 20 * 60

        return bars.enumerated().compactMap { index, bar in

            guard index.isMultiple(of: labelStride) else {
                return nil
            }

            let before = bar.date.timeIntervalSince(start)
            let after = end.timeIntervalSince(bar.date)

            return before >= edgeGap && after >= edgeGap ? bar.date : nil
        }
    }

    // MARK: Duration Formatting

    static func durationText(
        _ seconds: TimeInterval
    ) -> String {

        let totalSeconds = Int(max(0, seconds).rounded())

        if totalSeconds < 60 {
            return "\(totalSeconds) sec"
        }

        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let remainingSeconds = totalSeconds % 60

        if hours > 0 {
            return minutes == 0
                ? "\(hours) hr"
                : "\(hours) hr \(minutes) min"
        }

        if remainingSeconds == 0 {
            return "\(minutes) min"
        }

        // A short minute count keeps its seconds ("1 min 30 sec"), so it never lies.
        if minutes == 0 {
            return "\(remainingSeconds) sec"
        }

        return "\(minutes) min \(remainingSeconds) sec"
    }

    // MARK: Exercise Icons

    private static func icon(for title: String) -> String {

        switch title {

        case "Box Breathing":
            return "cube.fill"

        case "Mirror Reflection":
            return "person.crop.square"

        case "Gentle Breathing":
            return "wind"

        case "Imagery Guide":
            return "photo.on.rectangle"

        case "Grounding Exercise":
            return "hand.raised.fill"

        default:
            return "leaf.fill"
        }
    }
}

// MARK: - Screen

struct SummaryView: View {

    // `@Query` reads every saved calm-down session from SwiftData and redraws
    // this screen automatically when a new one is saved.
    @Query(sort: \CalmDownModel.date, order: .reverse)
    private var records: [CalmDownModel]

    // Which segment is picked: Day, Week, Month or Year.
    @State private var range: SummaryRange = .day

    // The phone's "Reduce Motion" setting. When on, the chart changes without sliding.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let titleDark = MokoColor.night
    private let subtextGray = MokoColor.nightMuted

    // MARK: Body

    var body: some View {

        // Recalculated on every redraw. Cheap, because it is only simple maths.
        let data = SummaryData(
            range: range,
            records: records
        )

        ZStack {

            MokoBackdrop()

            ScrollView {

                VStack(alignment: .leading, spacing: 16) {

                    // Day / Week / Month / Year
                    Picker("Range", selection: $range) {

                        ForEach(SummaryRange.allCases) { item in
                            Text(item.rawValue)
                                .tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

                    if data.isEmpty {
                        emptyCard
                    } else {
                        chartCard(data)
                        activitiesCard(data)
                    }
                }
                .padding(.horizontal, MokoLayout.Space.page)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("Calm Down")
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(.hidden, for: .navigationBar)
        .tint(MokoColor.nightMuted)
        // Smoothly changes the chart when another range is picked.
        .animation(.easeInOut, value: range)
    }

    // MARK: Empty State

    private var emptyCard: some View {

        VStack(spacing: 16) {

            // Use Lottie empty animation instead of SF Symbol
            MokoLottieView(animation: .empty, loopMode: .loop)
                .frame(width: 100, height: 100)
                .accessibilityHidden(true)

            Text("No exercise logged yet")
                .mokoText(MokoFont.Typeface.section)
                .foregroundStyle(titleDark)

            Text(
                "Try some calm down exercises. The time you spend on each one shows up here."
            )
            .mokoText(MokoFont.Typeface.body)
            .foregroundStyle(subtextGray)
            .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .mokoCard()
    }

    // MARK: Total Time + Chart

    private func chartCard(
        _ data: SummaryData
    ) -> some View {

        // Every exercise in this range gets its own colour. The bars and the
        // legend use this same list, so a colour always means one exercise.
        let exerciseTitles = data.exerciseTitles
        // Work out the colours once before the chart reads them.
        let exerciseColors = exerciseTitles.map { exercise in
            CalmDownExercisePalette.color(for: exercise)
        }

        return VStack(alignment: .leading, spacing: 4) {

            Text("Total time")
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(subtextGray)

            Text(data.totalText)
                .mokoText(MokoFont.Typeface.title1)
                .foregroundStyle(MokoColor.night)
                // When the total changes, the number rolls to its new value.
                .contentTransition(.numericText())
                .animation(
                    reduceMotion ? nil : .easeInOut(duration: 0.35),
                    value: data.totalText
                )

            Chart(data.bars) { bar in

                // One mark per exercise. When an hour, day, week or month holds
                // more than one exercise, the marks stack into one bar.
                ForEach(bar.segments) { segment in

                    // Saved seconds are turned into the chart's current unit
                    // (seconds, minutes or hours), so a 20-second session and a
                    // 3-hour session both get readable bars.
                    BarMark(
                        x: .value("Period", bar.date),
                        y: .value("Time", data.unit.value(fromSeconds: segment.seconds))
                    )
                    .foregroundStyle(
                        by: .value("Exercise", segment.exerciseTitle)
                    )
                    // The current bar stays a little stronger than the rest.
                    .opacity(bar.isSelected ? 1 : 0.9)
                    .clipShape(.rect(cornerRadius: 3))
                }
            }
            // Replace the default chart colours with one distinct colour per exercise.
            .chartForegroundStyleScale(
                domain: exerciseTitles,
                range: exerciseColors
            )
            // The custom key under the chart replaces Charts' default legend,
            // so the labels match the app's type styles.
            .chartLegend(.hidden)
            // The day chart shows only the hours that hold sessions, so its bars
            // fill the card. The other ranges show their whole period.
            .chartXScale(
                domain: data.chartStart...data.chartEnd
            )
            // The top of the chart comes from the tallest bar, so the bars always
            // use the full height instead of sitting on a fixed minute ceiling.
            .chartYScale(
                domain: 0...data.maxValue
            )
            .chartYAxis {

                // Gridlines and labels use the same seconds / minutes / hours scale.
                AxisMarks(
                    position: .trailing,
                    values: data.axisTicks
                ) { value in

                    AxisGridLine()
                        .foregroundStyle(MokoColor.skyTint)

                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(data.axisText(number))
                                .mokoText(MokoFont.Typeface.caption)
                        }
                    }
                }
            }
            // One label per bar, using the bar's own text ("9 AM", "Mon", "W2", "Jan").
            // The day chart thins the hours and the year chart skips every other month.
            .chartXAxis {

                AxisMarks(
                    preset: .aligned,
                    values: data.axisDates
                ) { value in

                    AxisValueLabel {

                        if let date = value.as(Date.self),
                           let bar = data.bars.first(
                               where: {
                                   abs(
                                       $0.date.timeIntervalSince(date)
                                   ) < 1
                               }
                           ) {

                            // Short labels stay centred under their bar instead of clipping.
                            Text(bar.label)
                                .mokoText(MokoFont.Typeface.caption)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(subtextGray)
                        }
                    }
                }
            }
            // Extra height leaves room for the x-axis labels.
            .frame(height: 170)
            .padding(.top, 12)
            // Bars slide to their new height when a session arrives or the range changes.
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 0.45),
                value: data.animationKey
            )
            .accessibilityLabel("Calm down chart")
            .accessibilityValue(
                "\(data.totalText) in this period from \(exerciseTitles.joined(separator: ", "))"
            )

            // Names the colours under the chart so each colour has a meaning.
            exerciseLegend(exerciseTitles)
                .padding(.top, 10)
        }
        .padding(MokoLayout.Space.cardHorizontal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoCard()
    }

    /// A small key under the chart: one colour dot and name per exercise.
    private func exerciseLegend(
        _ titles: [String]
    ) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 136), alignment: .leading)],
            alignment: .leading,
            spacing: 8
        ) {
            ForEach(titles, id: \.self) { title in
                HStack(spacing: 6) {
                    Circle()
                        .fill(CalmDownExercisePalette.color(for: title))
                        .frame(width: 8, height: 8)

                    Text(title)
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(subtextGray)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                // VoiceOver reads the dot and name as one item.
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Activities

    private func activitiesCard(
        _ data: SummaryData
    ) -> some View {

        VStack(alignment: .leading, spacing: 0) {

            HStack(alignment: .top) {

                VStack(alignment: .leading, spacing: 2) {

                    Text("All Activities")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(subtextGray)

                    Text(data.listTitle)
                        .mokoText(MokoFont.Typeface.slider)
                        .foregroundStyle(titleDark)
                }

                Spacer()

                Text(
                    "\(data.sessionCount) \(data.sessionCount == 1 ? "Session" : "Sessions")"
                )
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(subtextGray)
            }
            .padding(.bottom, 12)

            ForEach(data.activities) { activity in

                // Same light fill as the chart, with a deeper ink so the icon reads.
                let exerciseColor = CalmDownExercisePalette.color(for: activity.name)
                let exerciseInk = CalmDownExercisePalette.ink(for: activity.name)

                Divider()

                HStack(spacing: 12) {

                    Image(systemName: activity.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(exerciseInk)
                        .frame(width: 36, height: 36)
                        .background(
                            exerciseColor,
                            in: RoundedRectangle(
                                cornerRadius: 12,
                                style: .continuous
                            )
                        )

                    Text(activity.name)
                        .mokoText(MokoFont.Typeface.body)
                        .foregroundStyle(CalmDownExercisePalette.ink(for: activity.name))

                    Spacer()

                    Text(activity.duration)
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(subtextGray)
                }
                .padding(.vertical, 12)
            }
        }
        .padding(MokoLayout.Space.cardHorizontal)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoCard()
    }
}

// MARK: - Previews

#Preview("Empty") {
    NavigationStack {
        SummaryView()
    }
    .modelContainer(
        for: CalmDownModel.self,
        inMemory: true
    )
}

#Preview("With Sessions") {
    // An in-memory database, so preview data never touches the real app data.
    guard let container = try? ModelContainer(
        for: CalmDownModel.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    ) else {
        return Text("Preview database could not be created")
    }

    let calendar = Calendar.current

    let samples: [(String, TimeInterval, Int)] = [
        ("Box Breathing", 240, 0),
        ("Mirror Reflection", 120, 0),
        ("Gentle Breathing", 300, 1),
        ("Imagery Guide", 120, 3),
        ("Grounding Exercise", 180, 10)
    ]

    for (title, seconds, daysAgo) in samples {

        let date = calendar.date(
            byAdding: .day,
            value: -daysAgo,
            to: Date()
        ) ?? Date()

        container.mainContext.insert(
            CalmDownModel(
                exerciseTitle: title,
                exerciseTime: seconds,
                date: date
            )
        )
    }

    return NavigationStack {
        SummaryView()
    }
    .modelContainer(container)
}

// ==========================================================================
// MARK: - EnhancedInsightsRadar
// ==========================================================================


/// 4-point radar polygon that scales from 0 to 1.
/// Values should be 0...1 normalized.
struct StatPolygon: Shape {
    var values: [Double]       // [courage, clarity, presence, warmth] – each 0...1
    var progress: Double = 1.0 // animates 0→1 to grow the shape from center

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        let count = values.count

        var path = Path()

        for (i, v) in values.enumerated() {
            // Angle: -π/2 (top) + 2π/count per step, counterclockwise
            let angle = -Double.pi / 2 + Double(i) * 2 * Double.pi / Double(count)
            let r = radius * v * progress

            let point = CGPoint(
                x: center.x + cos(angle) * r,
                y: center.y + sin(angle) * r
            )

            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        path.closeSubpath()
        return path
    }
}

/// Axis lines radiating from center to each vertex.
struct RadarAxes: Shape {
    let count: Int = 4  // courage, clarity, presence, warmth

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2

        var path = Path()

        for i in 0..<count {
            let angle = -Double.pi / 2 + Double(i) * 2 * Double.pi / Double(count)
            let point = CGPoint(
                x: center.x + cos(angle) * radius,
                y: center.y + sin(angle) * radius
            )
            path.move(to: center)
            path.addLine(to: point)
        }

        return path
    }
}

/// High-visibility insights radar chart with reference rings, axes, and colored nodes.
struct EnhancedInsightsRadar: View {
    let values: [Double]  // [courage, clarity, presence, warmth] – normalized 0...1
    let labels: [String] = ["Courage", "Clarity", "Presence", "Warmth"]
    let colors: [Color] = [
        MokoColor.sky,
        MokoColor.sunshine,
        MokoColor.night,
        MokoColor.skyTint,
    ]

    @State private var progress = 0.0
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        ZStack {
            // Reference rings (25%, 50%, 75%, 100%)
            ForEach([0.25, 0.5, 0.75, 1.0], id: \.self) { ringValue in
                StatPolygon(values: [ringValue, ringValue, ringValue, ringValue])
                    .stroke(Color.black.opacity(0.08), lineWidth: 1)
            }

            // Axis spokes
            RadarAxes()
                .stroke(Color.black.opacity(0.06), lineWidth: 1)

            // Outer boundary frame
            StatPolygon(values: [1, 1, 1, 1])
                .stroke(MokoColor.sky.opacity(0.2), lineWidth: 2)

            // User's data shape - solid fill (no gradient)
            StatPolygon(values: values, progress: progress)
                .fill(MokoColor.sky.opacity(0.2))

            StatPolygon(values: values, progress: progress)
                .stroke(MokoColor.nightMuted, lineWidth: 2)

            // Color-coded vertex nodes and directional axis labels
            Canvas { ctx, size in
                let rect = CGRect(origin: .zero, size: size)
                let center = CGPoint(x: rect.midX, y: rect.midY)
                let radius = min(size.width, size.height) / 2

                for (i, color) in colors.enumerated() {
                    let angle = -Double.pi / 2 + Double(i) * 2 * Double.pi / 4
                    let nodeRadius = radius * values[i] * progress

                    // Draw colored node
                    let nodePoint = CGPoint(
                        x: center.x + cos(angle) * nodeRadius,
                        y: center.y + sin(angle) * nodeRadius
                    )

                    var circlePath = Path()
                    circlePath.addEllipse(in: CGRect(
                        x: nodePoint.x - 6,
                        y: nodePoint.y - 6,
                        width: 12,
                        height: 12
                    ))

                    ctx.fill(circlePath, with: .color(color))

                    // Draw axis labels - larger, bolder, more prominent (like directional labels)
                    let labelDist = radius + 40
                    let labelPoint = CGPoint(
                        x: center.x + cos(angle) * labelDist,
                        y: center.y + sin(angle) * labelDist
                    )

                    let text = Text(labels[i])
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(color)

                    ctx.draw(text, at: labelPoint, anchor: .center)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)  // Always square and centered
        .padding(24)
        .onAppear {
            if !reduceMotion {
                withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.2)) {
                    progress = 1
                }
            } else {
                progress = 1
            }
        }
    }
}

#Preview {
    EnhancedInsightsRadar(values: [0.78, 0.85, 0.72, 0.88])
        .padding()
        .frame(maxWidth: 400, maxHeight: 400)
        .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 22))
        .padding()
        .background(MokoColor.surface)
}
