//
//  Quests.swift
//  Moko
//
//  The quest flow: the quest list, a quest detail, creating a quest, the
//  guided simulation and the debrief afterwards. Merged from the former
//  UIScreens/Quests files.
//

import AVFoundation
import Foundation
import Lottie
import OSLog
import Observation
import Speech
import SwiftData
import SwiftUI


// ==========================================================================
// MARK: - Mokonavigation
// ==========================================================================


/// Which version of the Overview tab to show.
enum OverviewMode: String {
    case todo          // Overview: today's mission
    case resume        // OverviewResumeScreen: pick up an unfinished debrief
    case debriefDone   // OverviewDebriefDone: debrief finished
}

/// Why the signed-in session ended.
enum SessionEndReason {
    case signOut
    case deleteAccount
}

// An `EnvironmentKey` is the "slot" a value lives in. `defaultValue` is used
// when no parent view has filled the slot (for example in a #Preview).
private struct EndSessionKey: EnvironmentKey {
    static let defaultValue: ((SessionEndReason) -> Void)? = nil
}

extension EnvironmentValues {
    /// Ends the signed-in session and returns to the start of the app flow.
    var endSession: ((SessionEndReason) -> Void)? {
        get { self[EndSessionKey.self] }
        set { self[EndSessionKey.self] = newValue }
    }
}

private struct OpenOverviewKey: EnvironmentKey {
    static let defaultValue: ((OverviewMode) -> Void)? = nil
}

extension EnvironmentValues {
    /// Switches to the Overview tab showing the given version. Nil when nothing provides it.
    var openOverview: ((OverviewMode) -> Void)? {
        get { self[OpenOverviewKey.self] }
        set { self[OpenOverviewKey.self] = newValue }
    }
}

/// Remembers the quest whose debrief was left unfinished, so "Slide to resume" can reopen it.
/// Stored in UserDefaults, so it survives closing the app.
enum PendingDebriefStore {
    private static let key = "moko.pendingDebriefQuestID"

    static var questID: UUID? {
        guard let raw = UserDefaults.standard.string(forKey: key) else { return nil }
        return UUID(uuidString: raw)
    }

    static func save(_ quest: Quest) {
        UserDefaults.standard.set(quest.id.uuidString, forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

// ==========================================================================
// MARK: - Questsscreen
// ==========================================================================


/// Which full-screen cover is open. `Identifiable` lets us use `.fullScreenCover(item:)`.
private enum QuestsRoute: Identifiable {
    case newQuest
    case edit(Quest)

    var id: String {
        switch self {
        case .newQuest:           return "new"
        case .edit(let quest):    return "edit-\(quest.id.uuidString)"
        }
    }
}

struct QuestsScreen: View {
    // SwiftData's "save box". Used here to delete quests.
    @Environment(\.modelContext) private var modelContext

    /// Only this user's quests, soonest first. @Query keeps the list up to date.
    @Query private var quests: [Quest]

    // The selected category chip. nil means "All".
    @State private var filter: QuestCategory?
    // Shows placeholder cards while the quest list is loading.
    @State private var isLoading = true
    // The open full-screen cover (new or edit), or nil when none is open.
    @State private var route: QuestsRoute?
    // Setting this pushes the quest briefing. Clearing it pops back.
    @State private var detailQuest: Quest?

    /// "All" (nil) followed by every category.
    private let chipOptions: [QuestCategory?] = [nil] + QuestCategory.allCases

    init() {
        // @Query filters can't read other properties directly, so copy the id into a local first.
        let userID = CurrentUser.localID
        _quests = Query(filter: #Predicate<Quest> { $0.ownerID == userID }, sort: \Quest.date)
    }

    /// One day's heading plus the quests on that day.
    private struct DayGroup: Identifiable {
        let day: Date
        let quests: [Quest]
        var id: Date { day }
    }

    private var customQuests: [Quest] {
        // Library scenarios are started from Explore and should never appear
        // in the Quests tab.
        quests.filter { !$0.isFromLibrary }
    }

    private var filteredQuests: [Quest] {
        guard let filter else { return customQuests }
        return customQuests.filter { $0.category == filter }
    }

    /// Quests grouped by calendar day, earliest day first.
    private var groups: [DayGroup] {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: filteredQuests) { calendar.startOfDay(for: $0.date) }
        return byDay.keys.sorted().map { day in
            DayGroup(day: day, quests: byDay[day] ?? [])   // already sorted by date
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                MokoBackdrop()

                VStack(alignment: .leading, spacing: 0) {
                    Text("Quest")
                        .mokoText(MokoScreenTheme.Typeface.title1)
                        .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                        .padding(.top, 14)

                    filterBar
                        .padding(.top, 22)

                    content
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                addButton
                    .padding(.trailing, 20)
                    .padding(.bottom, 20)
            }
            .toolbar(.hidden, for: .navigationBar)
            // Do not force the tab bar visible here: on iOS 26+ that overrides
            // the hidden state declared by QuestDetailScreen, so the tab bar
            // would stay on screen during the quest briefing and debrief.
            // Pushes the briefing whenever `detailQuest` is set.
            .navigationDestination(item: $detailQuest) { quest in
                QuestDetailScreen(quest: quest)
            }
        }
        .task {
            isLoading = false
        }
        .fullScreenCover(item: $route) { destination in
            switch destination {
            case .newQuest:
                NewQuestScreen()
            case .edit(let quest):
                NewQuestScreen(quest: quest)
            }
        }
        // After a custom quest is added, show the full list so it is visible.
        // Library scenarios are started from Explore and never affect this screen.
        .onChange(of: customQuests.count) { oldCount, newCount in
            if newCount > oldCount { filter = nil }
        }
    }

    // MARK: Filter chips
    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chipOptions, id: \.self) { option in
                    chip(for: option)
                }
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
        }
    }

    private func chip(for option: QuestCategory?) -> some View {
        let isSelected = filter == option
        // A category keeps its own colour all the time; the "All" chip stays neutral.
        let categoryColor = option.map(QuestStyle.categoryColor(for:))
        // Words and icon share one colour, so each chip reads as a single calm pill.
        let ink = categoryColor ?? (isSelected ? QuestStyle.title : QuestStyle.subtext)
        // A selected chip gets a pale wash of its colour, never a heavy block.
        let fill = isSelected
            ? (option.map(QuestStyle.categoryTint(for:)) ?? QuestStyle.chipSelectedFill)
            : Color.white
        // The border only appears when selected, in the same colour as the words.
        let border = isSelected
            ? (categoryColor?.opacity(0.45) ?? QuestStyle.chipSelectedBorder)
            : Color.clear

        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                filter = option
            }
        } label: {
            HStack(spacing: 5) {
                if let option {
                    Image(systemName: option.symbol)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(option?.rawValue ?? "All")
                    .mokoText(MokoScreenTheme.Typeface.caption)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(fill))
            .overlay(Capsule().stroke(border, lineWidth: 1))
            // A soft glow under the selected chip ties the colour to the screen.
            // It is faint on purpose so it calms the eye instead of drawing a box.
            .shadow(color: isSelected ? (categoryColor ?? Color.clear).opacity(0.22) : Color.clear, radius: 6, y: 3)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
    // MARK: Content
    @ViewBuilder
    private var content: some View {
        if isLoading {
            VStack(alignment: .leading, spacing: 16) {
                MokoSkeletonView(style: MokoScreenTheme.Typeface.body, lines: 1)
                MokoSkeletonView(style: MokoScreenTheme.Typeface.body, lines: 2)
                MokoSkeletonView(style: MokoScreenTheme.Typeface.body, lines: 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if customQuests.isEmpty {
            emptyCard(
                title: "No Active Quest",
                message: "Tap below to add a Custom Quest, or use explore option to browse library of quests"
            )
        } else if filteredQuests.isEmpty {
            emptyCard(
                title: "No \(filter?.rawValue ?? "") Quests",
                message: "Nothing here yet. Tap + to add a quest in this category."
            )
        } else {
            questList
        }
    }

    private func emptyCard(title: String, message: String) -> some View {
        VStack(spacing: 14) {
            Text(title)
                .mokoText(MokoScreenTheme.Typeface.section)
                .foregroundStyle(QuestStyle.title)

            Text(message)
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(QuestStyle.subtext)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .padding(MokoScreenTheme.Space.cardHorizontal)
        .frame(maxWidth: .infinity, minHeight: 250)
        .mokoCard()
        .padding(.horizontal, MokoScreenTheme.Space.page)
        .padding(.top, 70)
    }

    // A List (not a ScrollView) so rows get the native swipe-to-delete action.
    private var questList: some View {
        List {
            ForEach(groups) { group in
                Text(QuestFormat.groupTitle(group.day))
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(QuestStyle.subtext)
                    .listRowInsets(EdgeInsets(top: 18, leading: MokoScreenTheme.Space.page, bottom: 4, trailing: MokoScreenTheme.Space.page))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                ForEach(group.quests, id: \.id) { quest in
                    questCard(quest)
                        .listRowInsets(EdgeInsets(top: 8, leading: MokoScreenTheme.Space.page, bottom: 8, trailing: MokoScreenTheme.Space.page))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                delete(quest)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }.tint(.red)
                        }
                }
            }

            // Space so the last card can scroll clear of the add button.
            Color.clear
                .frame(height: 100)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func questCard(_ quest: Quest) -> some View {
        // A finished debrief is read-only: the card is muted and opens nothing.
        let isDebriefed = quest.debriefRecorded

        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(quest.title)
                    .mokoText(MokoScreenTheme.Typeface.cardTitle)
                    .foregroundStyle(isDebriefed ? QuestStyle.subtext : QuestStyle.title)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Text("\(quest.awardedXP) XP")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(isDebriefed ? QuestStyle.subtext : QuestStyle.xpColor(for: quest.awardedXP))

                    if quest.debriefRecorded {
                        Text("· Debrief done")
                            .mokoText(MokoScreenTheme.Typeface.caption)
                            .foregroundStyle(QuestStyle.subtext)
                    } else if quest.isCompleted {
                        Text("· Completed")
                            .mokoText(MokoScreenTheme.Typeface.caption)
                            .foregroundStyle(QuestStyle.subtext)
                    }
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 10) {
                cardButton(
                    symbol: "pencil",
                    filled: false,
                    label: "Edit quest",
                    isEnabled: !isDebriefed
                ) {
                    route = .edit(quest)
                }

                cardButton(
                    symbol: "checkmark",
                    filled: true,
                    label: "Open quest",
                    isEnabled: !isDebriefed
                ) {
                    detailQuest = quest
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoCard(
            fill: isDebriefed ? MokoScreenTheme.Colors.surfaceLavender : MokoScreenTheme.Colors.surfaceWhite,
            lift: !isDebriefed
        )
        // Tapping the card itself still opens the quest briefing; the two buttons take priority.
        .onTapGesture {
            guard !isDebriefed else { return }
            detailQuest = quest
        }
        .accessibilityElement(children: .contain)
        .accessibilityHint(isDebriefed ? "Debrief complete" : "")
    }

    /// A round 44pt icon button. `filled` = green with a white icon (the main action).
    private func cardButton(
        symbol: String,
        filled: Bool,
        label: String,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(
                    isEnabled
                        ? (filled ? Color.white : QuestStyle.title)
                        : (filled ? Color.white.opacity(0.65) : QuestStyle.subtext)
                )
                .frame(width: 44, height: 44)
                .background(
                    Circle().fill(
                        isEnabled
                            ? (filled ? QuestStyle.accent : QuestStyle.screenBg)
                            : MokoScreenTheme.Colors.dataGrid
                    )
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    // MARK: Actions

    private func delete(_ quest: Quest) {
        withAnimation {
            modelContext.delete(quest)
            modelContext.saveOrLog("deleted quest")
        }
    }

    // MARK: Add button
    private var addButton: some View {
        Button {
            route = .newQuest
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 62, height: 62)
                .background(Circle().fill(QuestStyle.accent))
                .shadow(color: MokoScreenTheme.Elevation.ambientColor, radius: MokoScreenTheme.Elevation.ambientRadius, x: 0, y: MokoScreenTheme.Elevation.ambientOffset)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add quest")
    }
}

#Preview {
    QuestsScreen()
        .modelContainer(MokoDatabase.preview)
}

// ==========================================================================
// MARK: - Questdetailscreen
// ==========================================================================


// MARK: - Briefing (what the on-device model generates)

/// The three parts of a quest briefing.
struct QuestBrief: Equatable {
    var scene: String
    var who: String
    var goal: String
}

/// Plain values the generator needs. Keeping it separate from the database object
/// makes it easy to hand to a model prompt later.
struct QuestBriefRequest {
    var title: String
    var notes: String
    var category: QuestCategory
    var intensity: QuestIntensity
}

/// Anything that can write a briefing. A protocol, so previews or tests can pass a fake one.
protocol QuestBriefGenerating {
    func brief(for request: QuestBriefRequest) async -> QuestBrief
}

// MARK: - AFM Quest Brief Generator

/// Writes the briefing with Apple Foundation Models (falls back to a template inside `QuestCardService`).
@MainActor
final class AFMQuestBriefGenerator: QuestBriefGenerating {
    func brief(for request: QuestBriefRequest) async -> QuestBrief {
        let input = CustomQuestInput(
            title: request.title,
            notes: request.notes,
            category: request.category,
            difficulty: Difficulty(intensity: request.intensity),
            date: .now
        )
        // `_` ignores the second value (where the card came from), which we don't need here.
        let (card, _) = await QuestCardService.customCard(input)
        return QuestBrief(scene: card.scene, who: card.who, goal: card.goal)
    }
}

// MARK: - Category image
extension QuestCategory {
    /// Name of the image in Assets.xcassets. Add one per category and it covers the placeholder:
    /// quest_work, quest_dating, quest_friends, quest_family, quest_others
    var bannerImageName: String {
        "quest_\(rawValue.lowercased())"
    }
}

/// Gradient colours and an SF Symbol for the drawn placeholder banner of each category.
private struct QuestCategoryArt {
    let top: Color
    let bottom: Color
    let accent: Color
    let symbol: String

    static func art(for category: QuestCategory) -> QuestCategoryArt {
        switch category {
        case .work:
            return QuestCategoryArt(
                top: Color(red: 226/255, green: 238/255, blue: 252/255),
                bottom: Color(red: 190/255, green: 212/255, blue: 240/255),
                accent: Color(red: 52/255, green: 96/255, blue: 150/255),
                symbol: "briefcase.fill"
            )
        case .dating:
            return QuestCategoryArt(
                top: Color(red: 253/255, green: 232/255, blue: 228/255),
                bottom: Color(red: 247/255, green: 200/255, blue: 196/255),
                accent: Color(red: 200/255, green: 80/255, blue: 90/255),
                symbol: "heart.fill"
            )
        case .friends:
            return QuestCategoryArt(
                top: Color(red: 226/255, green: 244/255, blue: 232/255),
                bottom: Color(red: 190/255, green: 226/255, blue: 202/255),
                accent: Color(red: 54/255, green: 110/255, blue: 80/255),
                symbol: "person.2.fill"
            )
        case .family:
            return QuestCategoryArt(
                top: Color(red: 252/255, green: 240/255, blue: 218/255),
                bottom: Color(red: 244/255, green: 220/255, blue: 178/255),
                accent: Color(red: 170/255, green: 112/255, blue: 40/255),
                symbol: "person.3.fill"
            )
        case .others:
            return QuestCategoryArt(
                top: Color(red: 238/255, green: 232/255, blue: 252/255),
                bottom: Color(red: 214/255, green: 204/255, blue: 244/255),
                accent: Color(red: 104/255, green: 84/255, blue: 170/255),
                symbol: "sparkles"
            )
        }
    }
}

// MARK: - Detail screen

struct QuestDetailScreen: View {
    let quest: Quest
    var generator: any QuestBriefGenerating = AFMQuestBriefGenerator()

    /// When this quest was opened from the Quest Library, the artwork URL from
    /// the library card, so the detail shows the same image instead of the
    /// category placeholder. Nil for custom quests opened from the Quests tab.
    var libraryArtworkURL: URL? = nil

    // Pops this screen off the navigation stack.
    @Environment(\.dismiss) private var dismiss
    // SwiftData's "save box". Completing the quest writes through it.
    @Environment(\.modelContext) private var modelContext
    // Switches the Overview tab after the debrief. Provided by MokoRootView (see MokoNavigation.swift).
    @Environment(\.openOverview) private var openOverview

    // The generated briefing. nil while it is loading (grey placeholder lines show).
    @State private var brief: QuestBrief?
    // false = briefing, true = debrief chat. Both live on this one screen.
    @State private var showingDebrief = false

    // Timeline colours: lavender + violet for the scene and goal, blue for who.
    private let sceneFill = MokoScreenTheme.Colors.surfaceLavender
    private let sceneIcon = MokoScreenTheme.Colors.dataVioletDeep
    private let whoFill = MokoScreenTheme.Colors.accentBlueTint
    private let whoIcon = MokoScreenTheme.Colors.countdownValue
    private let goalFill = MokoScreenTheme.Colors.surfaceLavender
    private let goalIcon = MokoScreenTheme.Colors.dataVioletDeep

    var body: some View {
        ZStack {
            // Swap between the briefing and the debrief with a sideways slide.
            if showingDebrief {
                QuestDebriefScreen(quest: quest) { outcome in
                    finishDebrief(outcome)
                }
                .transition(.move(edge: .trailing))
            } else {
                detail
                    .transition(.move(edge: .leading))
            }
        }
        .background(MokoBackdrop())
        // The NavigationStack supplies the default back button on the detail; the debrief is
        // chat-only, so no bar (and no back button) sits above its conversation.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(showingDebrief ? .hidden : .visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        // `.task` runs when the screen appears. It loads the briefing from the on-device model.
        .task {
            // Only once: coming back from the debrief must not generate a new briefing.
            guard brief == nil else { return }
            let request = QuestBriefRequest(
                title: quest.title,
                notes: quest.notes,
                category: quest.category,
                intensity: quest.intensity
            )
            let result = await generator.brief(for: request)
            withAnimation(.easeOut(duration: 0.4)) {
                brief = result
            }
        }
    }

    // MARK: Detail content
    private var detail: some View {
        ZStack {
            MokoBackdrop()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Quest")
                        .mokoText(MokoScreenTheme.Typeface.title1)
                        .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                        .padding(.top, 8)

                    card
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                        .padding(.top, 20)
                        .padding(.bottom, 24)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            QuestSlideButton(title: "Slide to debrief") {
                markCompleted()
                withAnimation(.easeInOut(duration: 0.35)) {
                    showingDebrief = true
                }
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .padding(.bottom, 12)
        }
    }

    /// Where the debrief sends the user: Continue, Finish Later and Leave each open a
    /// different version of the Overview tab, then this whole screen closes.
    private func finishDebrief(_ outcome: DebriefOutcome) {
        switch outcome {
        case .completed:
            PendingDebriefStore.clear()
            openOverview?(.debriefDone)
        case .finishLater:
            PendingDebriefStore.save(quest)
            openOverview?(.resume)
        case .leave:
            PendingDebriefStore.clear()
            openOverview?(.todo)
        }
        dismiss()
    }

    /// Sliding to debrief is what completes the quest and awards its XP/streak.
    private func markCompleted() {
        QuestProgress.complete(quest, in: modelContext)
    }

    // MARK: Card
    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            banner

            VStack(alignment: .leading, spacing: 0) {
                // Title + XP
                HStack(alignment: .top, spacing: 12) {
                    Text(quest.title)
                        .mokoText(MokoScreenTheme.Typeface.title2)
                        .foregroundStyle(QuestStyle.titleBrown)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 8)

                    HStack(spacing: 4) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("\(quest.awardedXP) XP")
                            .mokoText(MokoScreenTheme.Typeface.slider)
                    }
                    .foregroundStyle(QuestStyle.xpColor(for: quest.awardedXP))
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Capsule().fill(QuestStyle.chipSelectedFill))
                }

                // Category + intensity
                HStack(spacing: 8) {
                    categoryTag(quest.category)
                    tag(icon: nil, text: quest.intensity.rawValue, dot: intensityColor)
                }
                .padding(.top, 14)

                Rectangle()
                    .fill(QuestStyle.divider)
                    .frame(height: 1)
                    .padding(.top, 20)
                    .padding(.bottom, 22)

                // Briefing label
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Briefing")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                }
                .foregroundStyle(QuestStyle.accent)
                .padding(.bottom, 18)

                timelineRow(
                    icon: "mappin.and.ellipse",
                    fill: sceneFill, iconColor: sceneIcon,
                    label: "The scene",
                    text: brief?.scene,
                    lineTo: whoFill
                )

                timelineRow(
                    icon: "person.2.fill",
                    fill: whoFill, iconColor: whoIcon,
                    label: "Who",
                    text: brief?.who,
                    lineTo: goalFill
                )

                timelineRow(
                    icon: "target",
                    fill: goalFill, iconColor: goalIcon,
                    label: "Your goal",
                    text: brief?.goal,
                    lineTo: nil
                )
            }
            .padding(22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.card, style: .continuous))
        .mokoCard()
    }

    // MARK: Card artwork
    @ViewBuilder
    private var banner: some View {
        if let url = libraryArtworkURL {
            // Quest opened from the Quest Library: show the card's own artwork
            // instead of the category placeholder.
            Color.clear
                .frame(maxWidth: .infinity)
                .frame(height: 190)
                .overlay {
                    // AsyncImage downloads the picture. `phase` tells us loading / done / failed.
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .scaledToFill()
                        case .empty:
                            ZStack {
                                Color.white.opacity(0.25)
                                MokoInlineLoader(size: 36)
                            }
                        case .failure:
                            categoryPlaceholder
                        @unknown default:
                            categoryPlaceholder
                        }
                    }
                }
                .clipped()
        } else {
            categoryPlaceholder
        }
    }

    /// The category placeholder art shown for custom quests (opened from the
    /// Quests tab), and as a fallback when a library quest's artwork fails to
    /// load.
    private var categoryPlaceholder: some View {
        let art = QuestCategoryArt.art(for: quest.category)

        // The base view fixes the size; the artwork sits in overlays so a large
        // image can never make the card wider than the screen.
        return Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 190)
            .background {
                LinearGradient(colors: [art.top, art.bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            // Placeholder art, different for each category.
            .overlay {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.35))
                        .frame(width: 170, height: 170)
                        .offset(x: -110, y: 50)

                    Circle()
                        .fill(Color.white.opacity(0.25))
                        .frame(width: 120, height: 120)
                        .offset(x: 120, y: -50)

                    Image(systemName: art.symbol)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 52, weight: .medium))
                        .foregroundStyle(art.accent)
                        .frame(width: 108, height: 108)
                        .background(
                            Circle()
                                .fill(Color.white.opacity(0.8))
                                .shadow(color: art.accent.opacity(0.22), radius: 14, x: 0, y: 8)
                        )
                }
            }
            // The real image, once it's in Assets. A missing image draws nothing, so the art above shows.
            .overlay {
                Image(quest.category.bannerImageName)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
    }

    private var intensityColor: Color {
        switch quest.intensity {
        case .easy:   return MokoScreenTheme.Colors.dataViolet
        case .medium: return Color(red: 232/255, green: 176/255, blue: 76/255)
        case .hard:   return Color(red: 222/255, green: 108/255, blue: 92/255)
        }
    }

    /// A small capsule label with either an icon or a coloured dot in front.
    private func tag(icon: String?, text: String, dot: Color?) -> some View {
        HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
            }
            if let dot {
                Circle().fill(dot).frame(width: 8, height: 8)
            }
            Text(text)
                .mokoText(MokoScreenTheme.Typeface.caption)
        }
        .foregroundStyle(QuestStyle.title)
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Capsule().fill(QuestStyle.screenBg))
    }

    /// The quest's category as a soft pill: icon and words share the category colour,
    /// and the pale wash behind them keeps the colour gentle on the eyes.
    private func categoryTag(_ category: QuestCategory) -> some View {
        HStack(spacing: 6) {
            Image(systemName: category.symbol)
                .font(.system(size: 11, weight: .semibold))
            Text(category.rawValue)
                .mokoText(MokoScreenTheme.Typeface.caption)
        }
        .foregroundStyle(QuestStyle.categoryColor(for: category))
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Capsule().fill(QuestStyle.categoryTint(for: category)))
    }

    /// One step of the vertical timeline: a round icon on the left, text on the right.
    /// `lineTo` is the next step's colour; pass nil on the last step (no line below).
    /// Shows grey placeholder lines until the text arrives.
    private func timelineRow(icon: String,
                             fill: Color,
                             iconColor: Color,
                             label: String,
                             text: String?,
                             lineTo nextFill: Color?) -> some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 0) {
                // Round node with a soft white ring and a two-tone symbol.
                ZStack {
                    Circle()
                        .fill(fill)

                    Circle()
                        .stroke(Color.white.opacity(0.75), lineWidth: 1.5)
                        .padding(3)

                    Image(systemName: icon)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundStyle(iconColor)
                }
                .frame(width: 52, height: 52)
                .shadow(color: iconColor.opacity(0.2), radius: 7, x: 0, y: 3)

                // The line that joins this step to the next one.
                if let nextFill {
                    Capsule()
                        .fill(LinearGradient(colors: [fill, nextFill], startPoint: .top, endPoint: .bottom))
                        .frame(width: 3)
                        .frame(maxHeight: .infinity)
                        .padding(.vertical, 6)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(label)
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(iconColor)

                if let text {
                    Text(text)
                        .mokoText(MokoScreenTheme.Typeface.body)
                        .foregroundStyle(QuestStyle.title)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                } else {
                    QuestSkeletonLines()
                }
            }
            .padding(.top, 6)
            .padding(.bottom, nextFill == nil ? 0 : 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Loading placeholder

/// Inline Lottie loading indicator shown while the briefing loads.
struct QuestSkeletonLines: View {
    var body: some View {
        HStack(spacing: 10) {
            MokoInlineLoader(size: 28)
            Text("Loading…")
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(MokoScreenTheme.Colors.textBody)
        }
        .accessibilityLabel("Loading")
    }
}

// MARK: - Slide to confirm

/// A "slide to …" track. Drag the knob past 80% of the way to confirm;
/// let go earlier and it springs back. VoiceOver users can double-tap instead.
struct QuestSlideButton: View {
    let title: String
    var onComplete: () -> Void

    // How far the knob has been dragged, in points.
    @State private var drag: CGFloat = 0
    // True right after a successful slide. Shows a checkmark and plays a success buzz.
    @State private var completed = false

    private let height = MokoScreenTheme.Control.trackHeight
    private let knob = MokoScreenTheme.Control.knob
    private let inset = MokoScreenTheme.Control.knobInset

    var body: some View {
        // GeometryReader tells us the track width, so we know how far the knob can go.
        GeometryReader { geo in
            let maxDrag = max(1, geo.size.width - knob - inset * 2)
            let fraction = min(1, max(0, drag / maxDrag))

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(MokoScreenTheme.Colors.accentBlue)

                // Lighter trail behind the knob.
                Capsule()
                    .fill(Color.white.opacity(0.12))
                    .frame(width: inset * 2 + knob + drag)

                // The title fades out as the knob moves over it.
                Text(title)
                    .mokoText(MokoScreenTheme.Typeface.slider)
                    .foregroundStyle(Color.white.opacity(1 - 0.7 * Double(fraction)))
                    .frame(maxWidth: .infinity)
                    .padding(.leading, knob * 0.5)

                ZStack {
                    Circle()
                        .fill(MokoScreenTheme.Colors.surfaceWhite)
                        .shadow(color: MokoScreenTheme.Elevation.knobColor, radius: MokoScreenTheme.Elevation.knobRadius, x: 0, y: MokoScreenTheme.Elevation.knobOffset)

                    Image(systemName: completed ? "checkmark" : "arrow.right")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                }
                .frame(width: knob, height: knob)
                .offset(x: inset + drag)
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            guard !completed else { return }
                            drag = min(max(0, value.translation.width), maxDrag)
                        }
                        .onEnded { _ in
                            guard !completed else { return }
                            if drag > maxDrag * 0.8 {
                                finish(maxDrag: maxDrag)
                            } else {
                                // Not far enough: spring back to the start.
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                    drag = 0
                                }
                            }
                        }
                )
            }
        }
        .frame(height: height)
        .sensoryFeedback(.success, trigger: completed)
        // VoiceOver can't drag, so read the track as one button and let a double-tap confirm.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onComplete() }
    }

    /// Snaps the knob to the end, reports success, then quietly resets.
    private func finish(maxDrag: CGFloat) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            drag = maxDrag
            completed = true
        }
        onComplete()

        // Reset while the next page is covering the screen.
        // `Task.sleep` waits 0.8s without freezing the app.
        Task {
            try? await Task.sleep(for: .milliseconds(800))
            drag = 0
            completed = false
        }
    }
}

// ==========================================================================
// MARK: - Newquestscreen
// ==========================================================================


struct NewQuestScreen: View {
    /// nil = create a new quest; otherwise edit this one.
    var quest: Quest?

    // SwiftData's "save box". Inserting or editing a quest goes through it.
    @Environment(\.modelContext) private var modelContext
    // Closes this full-screen cover.
    @Environment(\.dismiss) private var dismiss

    // The form fields. They start with the quest's values (or defaults) and are
    // only copied back onto the quest when the user taps Save.
    @State private var title: String
    @State private var notes: String
    @State private var intensity: QuestIntensity
    @State private var category: QuestCategory
    @State private var scheduled: Date

    init(quest: Quest? = nil) {
        self.quest = quest
        // `_title = State(initialValue:)` sets the starting value of an @State from init.
        _title = State(initialValue: quest?.title ?? "")
        _notes = State(initialValue: quest?.notes ?? "")
        _intensity = State(initialValue: quest?.intensity ?? .medium)
        _category = State(initialValue: quest?.category ?? .others)
        _scheduled = State(initialValue: quest?.date ?? QuestFormat.defaultSchedule())
    }

    private var isEditing: Bool { quest != nil }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// New quests can't be scheduled in the past; an existing one keeps whatever date it has.
    private var earliestDate: Date {
        isEditing ? Date.distantPast : Calendar.current.startOfDay(for: Date())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Quest title", text: $title)

                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(1...4)

                    Picker("Intensity", selection: $intensity) {
                        ForEach(QuestIntensity.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }

                    Picker("Category", selection: $category) {
                        ForEach(QuestCategory.allCases) { item in
                            Label(item.rawValue, systemImage: item.symbol).tag(item)
                        }
                    }
                }
                .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)

                Section("Schedule") {
                    // Both pickers edit the same `scheduled` date: one the day, one the time.
                    DatePicker("Date",
                               selection: $scheduled,
                               in: earliestDate...,
                               displayedComponents: .date)

                    DatePicker("Time",
                               selection: $scheduled,
                               displayedComponents: .hourAndMinute)
                }
                .listRowBackground(MokoScreenTheme.Colors.surfaceWhite)
            }
            .mokoText(MokoScreenTheme.Typeface.body)
            .foregroundStyle(MokoScreenTheme.Colors.textTitle)
            .textCase(nil)
            .scrollContentBackground(.hidden)
            .background { MokoBackdrop() }
            .navigationTitle(isEditing ? "Edit Quest" : "New Quest")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // The screen is a full-screen cover, so the leading control is the system
                    // cross that closes it rather than a "Cancel" title.
                    Button(role: .close) { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                }
            }
            // Pins the button to the bottom, above the keyboard and home indicator.
            .safeAreaInset(edge: .bottom) {
                Button(action: save) {
                    Text(isEditing ? "Save Changes" : "Create Quest")
                        .mokoText(MokoScreenTheme.Typeface.slider)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(QuestStyle.accent)
                .controlSize(.large)
                .disabled(trimmedTitle.isEmpty)
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.bottom, 12)
            }
        }
        .tint(QuestStyle.accent)
    }

    /// Copies the form onto the quest (or creates a new one) and closes the screen.
    private func save() {
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let quest {
            // Editing: update the saved quest in place.
            quest.title = trimmedTitle
            quest.notes = cleanNotes
            quest.intensity = intensity
            quest.category = category
            quest.date = scheduled
        } else {
            let newQuest = Quest(
                ownerID: CurrentUser.localID,
                title: trimmedTitle,
                notes: cleanNotes,
                intensity: intensity,
                category: category,
                date: scheduled
            )
            modelContext.insert(newQuest)
        }

        modelContext.saveOrLog(isEditing ? "edited quest" : "new quest")
        dismiss()
    }
}

#Preview("New") {
    NewQuestScreen()
        .modelContainer(MokoDatabase.preview)
}

// ==========================================================================
// MARK: - Questdebrief
// ==========================================================================


// MARK: - Where the user ends up

enum DebriefOutcome {
    case completed      // finished the debrief, tapped Continue
    case finishLater    // stepped away, saved to resume
    case leave          // left, streak kept
}

// MARK: - Style

/// The debrief's colours, all taken from the shared Moko theme.
enum DebriefStyle {
    static var screenBg: Color { MokoScreenTheme.Colors.canvasTop }
    // Match the active theme's accent instead of a fixed purple.
    static var accent: Color { MokoScreenTheme.Colors.ctaAccent }
    static var title: Color { MokoScreenTheme.Colors.textTitle }
    static var subtext: Color { MokoScreenTheme.Colors.textBody }
    static var soft: Color { MokoScreenTheme.Colors.surfaceLavender }
    static var border: Color { MokoScreenTheme.Colors.dataGrid }
    static var danger: Color { MokoScreenTheme.Colors.error }
}

// MARK: - The four parameters

enum DebriefParameter: String, CaseIterable, Identifiable {
    case courage = "Courage"
    case clarity = "Clarity"
    case presence = "Presence"
    case warmth = "Warmth"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .courage:  return "bolt.fill"
        case .clarity:  return "eye.fill"
        case .presence: return "leaf.fill"
        case .warmth:   return "heart.fill"
        }
    }

    /// One soft background for every parameter, so the scores read as a set.
    var tint: Color {
        DebriefStyle.soft.opacity(0.55)
    }

    /// One strong foreground for every parameter, matching the app's accent.
    var accent: Color {
        DebriefStyle.accent
    }
}

// MARK: - Coach (plug the real model in here)

/// What the coach knows about the quest being debriefed.
struct DebriefContext {
    var questTitle: String
    var category: QuestCategory
    var intensity: QuestIntensity
    /// Any user-supplied notes, descriptions or situational details.
    var questNotes: String = ""
    /// User's first name, used to personalise the opening greeting. Empty string = no name available.
    var userName: String = ""
}

/// A follow-up question and the parameter it is about.
struct DebriefQuestion {
    var text: String
    var focus: DebriefParameter
}

/// How much usable evidence one answer contains for a parameter.
enum DebriefEvidenceLevel: String, Codable {
    case missing
    case partial
    case clear

    var weight: Double {
        switch self {
        case .missing: return 0
        case .partial: return 0.6
        case .clear: return 1
        }
    }
}

/// AFM labels unusual inputs separately from its accept/retry decision.
enum DebriefInputCategory: String, Codable {
    case substantive
    case weak
    case noEvidence
    case gibberish
    case offTopic
    case joke
    case oneWord
    case otherLanguage
    case emojiOnly
    case pastedText
    case transcriptionUnclear
}

/// AFM's coverage estimate is saved for calibration and never skips a follow-up.
enum DebriefCoverage: String, Codable {
    case needsMore
    case sufficient
}

/// The coach's verdict on one accepted answer.
struct DebriefGrade: Equatable {
    /// How closely the answer relates to the question and mission, not a social-skill score.
    var confidence: Int
    /// The selected target's score; Courage, Clarity and Confidence remain separate measures.
    var score: Int
    var note: String
    var focus: DebriefParameter?
    var parameterScores: [DebriefParameter: Int] = [:]
    var parameterEvidence: [DebriefParameter: DebriefEvidenceLevel] = [:]
    var category: DebriefInputCategory = .substantive
    var coverage: DebriefCoverage = .needsMore
}

/// An unclear answer stays on the same question and never produces a grade.
enum DebriefAssessment {
    case accepted(DebriefGrade)
    case retry(message: String, category: DebriefInputCategory)
}

/// The production coach always uses AFM. Errors reach the screen instead of triggering dummy content.
protocol DebriefCoaching {
    func greeting(for context: DebriefContext) async throws -> String
    func question(number: Int, context: DebriefContext, previousAnswers: [String],
                  previousQuestions: [String], grades: [DebriefGrade]) async throws -> DebriefQuestion
    func assess(answer: String, question: String, focus: DebriefParameter?, context: DebriefContext,
                previousAnswers: [String]) async throws -> DebriefAssessment
    func closing(for context: DebriefContext, answers: [String], grades: [DebriefGrade]) async throws -> String
    func finalScores(from grades: [DebriefGrade], context: DebriefContext) -> [DebriefParameter: Int]
}

extension DebriefCoaching {
    func finalScores(from grades: [DebriefGrade], context: DebriefContext) -> [DebriefParameter: Int] {
        DebriefScoring.finalScores(from: grades)
    }
}

// MARK: - Conversation data

/// One row in the chat: a coach bubble, a user bubble, or a follow-up header.
struct DebriefMessage: Identifiable {
    enum Kind {
        case ai(String)
        case user(text: String, grade: DebriefGrade?, isBeingGraded: Bool)
        case divider(question: Int)
    }

    let id = UUID()
    var kind: Kind
}

/// What the "Debrief Complete" panel shows.
struct DebriefResult {
    var scores: [DebriefParameter: Int]
    var xp: Int
    var streak: Int
}

// MARK: - Session (drives the whole conversation)

/// The "brain" of the debrief. The screen only reads these values and calls
/// `start()`, `submit(_:)` and the recording functions.
/// `@Observable` makes every view that reads a property redraw when it changes.
@MainActor
@Observable
final class DebriefSession {
    // Exactly three accepted follow-ups give every stat a chance to supply real evidence.
    static let maxFollowUpCount = 3

    var context: DebriefContext
    private let coach: any DebriefCoaching

    // The chat rows, oldest first.
    var messages: [DebriefMessage] = []
    // Shows the three bouncing dots while the coach writes a question.
    var isCoachTyping = false
    // True while the newest answer is being scored. Answers are blocked until it's done.
    var isGrading = false
    // True while the (simulated) microphone is "listening".
    var isRecording = false
    // True once all answers are in. Shows the "Debrief Complete" panel.
    var isComplete = false
    /// True while the "Leave early?" sheet is open. Pauses the recording.
    var isPaused = false

    // Recording display: seconds, the words heard so far, waveform bars and orb size (0...1).
    var elapsed = 0
    var transcript = ""
    var levels: [Double] = Array(repeating: 0.08, count: 34)
    var orbLevel: Double = 0

    /// What the current question is about (nil for the opening story).
    var focus: DebriefParameter?
    /// The exact AFM-written question the current answer must address.
    private(set) var currentQuestion = ""
    /// 0 = the opening story; 1...3 = the required adaptive follow-ups.
    var questionNumber = 0
    var result: DebriefResult?
    // The real AFM error is shown in an alert instead of being hidden by dummy coaching.
    private(set) var coachingError: String?
    private var failedStep: FailedStep?
    /// XP and streak to show when the debrief finishes.
    var reward = QuestReward(xp: 0, streak: 0)

    /// The quest this debrief belongs to. When set, every change is also written to
    /// `DebriefDraftStore` so an interrupted debrief can be picked up later.
    var questID: UUID?

    // Everything said and scored so far (also saved in the draft).
    private var answers: [String] = []
    private var grades: [DebriefGrade] = []
    // Guards so `start()` runs once, and knows whether we're resuming a saved draft.
    private var started = false
    private var isRestored = false
    private var resumeStep: ResumeStep = .none

    /// What a restored debrief does before it accepts an answer again.
    private enum ResumeStep: Equatable {
        case none
        case ask(number: Int, divider: Bool)
        case closing
    }

    /// The exact AFM job to repeat after an availability or generation error.
    private enum FailedStep {
        case opening
        case assessment(text: String, question: String, focus: DebriefParameter?, messageID: UUID?)
        case question(number: Int)
        case closing
    }

    // Running background jobs. Kept so `cancelAll()` can stop them when the screen closes.
    private var recordingTask: Task<Void, Never>?
    private var flowTask: Task<Void, Never>?
    // Live audio recorder and speech transcriber (AVFoundation + Speech framework).
    private let transcriber = AudioTranscriber()

    init(context: DebriefContext, coach: any DebriefCoaching) {
        self.context = context
        self.coach = coach
    }

    /// True when the user may send an answer right now.
    var canAnswer: Bool {
        !messages.isEmpty && !currentQuestion.isEmpty && !isCoachTyping && !isGrading && !isComplete && failedStep == nil
    }

    /// Recording time as "m:ss".
    var timeText: String {
        String(format: "%d:%02d", elapsed / 60, elapsed % 60)
    }

    // MARK: Start

    /// Shows the AFM opening, or resumes the exact unfinished step.
    func start() async {
        guard !started else { return }
        started = true

        if isRestored {
            switch resumeStep {
            case .none:
                break
            case .ask(let number, let divider):
                resumeStep = .none
                if divider {
                    questionNumber = number
                    append(.divider(question: number))
                }
                await askQuestion(number: number)
            case .closing:
                resumeStep = .none
                await closeDebrief()
            }
            return
        }

        await performOpening()
    }

    /// Generates the opening with AFM. No canned greeting is used on failure.
    private func performOpening() async {
        isCoachTyping = true
        failedStep = nil
        coachingError = nil
        do {
            let text = try await coach.greeting(for: context)
            guard !Task.isCancelled else { return }
            currentQuestion = text
            isCoachTyping = false
            append(.ai(text))
        } catch {
            handle(error, failed: .opening)
        }
    }

    /// Repeats only the AFM job that failed, without duplicating a chat row.
    func retry() async {
        guard let step = failedStep else { return }
        failedStep = nil
        coachingError = nil

        switch step {
        case .opening:
            await performOpening()
        case .assessment(let text, let question, let focus, let messageID):
            await assess(text, question: question, focus: focus, messageID: messageID)
        case .question(let number):
            await askQuestion(number: number)
        case .closing:
            await closeDebrief()
        }
    }

    // MARK: Voice (AVFoundation + Speech)

    /// Starts live microphone recording and real-time speech transcription.
    func startRecording() async {
        guard canAnswer, !isRecording else { return }

        isRecording = true
        elapsed = 0
        transcript = ""
        // Reset waveform bars to a quiet resting state.
        levels = Array(repeating: 0.08, count: levels.count)

        // Wire up callbacks so the transcriber feeds our published properties.
        transcriber.onTranscriptUpdate = { [weak self] liveText in
            guard let self else { return }
            // Update the live transcript shown in the recording card.
            self.transcript = liveText
        }

        transcriber.onAudioLevelUpdate = { [weak self] liveLevel in
            guard let self else { return }
            // Push each RMS sample into the scrolling waveform.
            self.pushLiveLevel(liveLevel)
        }

        transcriber.onTimerTick = { [weak self] seconds in
            guard let self else { return }
            // Keep the elapsed-time counter in sync with real clock ticks.
            self.elapsed = seconds
        }

        do {
            // Start the AVAudioEngine tap and SFSpeechRecognizer task.
            try await transcriber.start()
        } catch {
            Logger.audio.error("AudioTranscriber start failed: \(error.localizedDescription, privacy: .public)")
            stopRecordingState()
        }
    }

    /// Stops recording, grabs the transcript, and submits it into chat for confidence grading.
    func finishRecording() {
        guard isRecording else { return }
        let currentText = transcript
        stopRecordingState()

        Task { [weak self] in
            guard let self else { return }
            var text = await self.transcriber.stop()
            if text.isEmpty {
                text = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if !text.isEmpty {
                self.submit(text)
            }
        }
    }

    /// Stops recording and throws everything away (user tapped the discard button).
    func cancelRecording() {
        transcriber.cancel()
        stopRecordingState()
    }

    /// Resets all recording-related state without touching the transcriber.
    private func stopRecordingState() {
        recordingTask?.cancel()
        recordingTask = nil
        isRecording = false
        orbLevel = 0
        elapsed = 0
        transcript = ""
        // Return bars to the flat resting position.
        levels = Array(repeating: 0.08, count: levels.count)
    }

    /// Smooths the new RMS loudness value into the scrolling waveform bars.
    private func pushLiveLevel(_ level: Double) {
        // Blend 60% new + 40% old so bars move smoothly instead of jumping.
        orbLevel = orbLevel * 0.4 + level * 0.6
        levels.removeFirst()
        levels.append(orbLevel)
    }

    // MARK: Answering

    /// Adds an answer for AFM assessment. Only accepted answers enter scoring and coverage history.
    func submit(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, canAnswer else { return }

        let question = currentQuestion
        let answeredFocus = focus
        append(.user(text: text, grade: nil, isBeingGraded: true))
        let messageID = messages.last?.id

        flowTask = Task { [weak self] in
            await self?.assess(text, question: question, focus: answeredFocus, messageID: messageID)
        }
    }

    /// Scores a useful answer or shows AFM's fresh clarification and waits on the same question.
    private func assess(_ text: String, question: String, focus: DebriefParameter?, messageID: UUID?) async {
        isGrading = true
        isCoachTyping = true
        failedStep = nil
        coachingError = nil
        markUser(messageID, isBeingGraded: true)

        do {
            let assessment = try await coach.assess(
                answer: text,
                question: question,
                focus: focus,
                context: context,
                previousAnswers: answers
            )
            guard !Task.isCancelled else { return }

            switch assessment {
            case .retry(let message, _):
                // Rejected text is deliberately absent from answers, grades and future AFM context.
                isGrading = false
                isCoachTyping = false
                markUser(messageID, isBeingGraded: false)
                append(.ai(message))

            case .accepted(let grade):
                answers.append(text)
                apply(grade, to: messageID)
                isGrading = false
                isCoachTyping = false

                if questionNumber >= Self.maxFollowUpCount {
                    await closeDebrief()
                } else {
                    questionNumber += 1
                    append(.divider(question: questionNumber))
                    await askQuestion(number: questionNumber)
                }
            }
        } catch {
            markUser(messageID, isBeingGraded: false)
            handle(error, failed: .assessment(text: text, question: question, focus: focus, messageID: messageID))
        }
    }

    /// Asks AFM for a follow-up grounded in accepted answers and current evidence gaps.
    private func askQuestion(number: Int) async {
        isCoachTyping = true
        failedStep = nil
        coachingError = nil
        let previousQuestions = messages.compactMap { message -> String? in
            if case .ai(let text) = message.kind { return text }
            return nil
        }

        do {
            let next = try await coach.question(
                number: number,
                context: context,
                previousAnswers: answers,
                previousQuestions: previousQuestions,
                grades: grades
            )
            guard !Task.isCancelled else { return }
            isCoachTyping = false
            focus = next.focus
            currentQuestion = next.text
            append(.ai(next.text))
        } catch {
            handle(error, failed: .question(number: number))
        }
    }

    /// Generates AFM's closing before revealing the evidence-weighted scores.
    private func closeDebrief() async {
        isCoachTyping = true
        failedStep = nil
        coachingError = nil
        do {
            let closingMessage = try await coach.closing(for: context, answers: answers, grades: grades)
            guard !Task.isCancelled else { return }
            isCoachTyping = false
            append(.ai(closingMessage))
            finish()
        } catch {
            handle(error, failed: .closing)
        }
    }

    /// Saves a grade and stops the matching bubble's grading spinner.
    private func apply(_ grade: DebriefGrade, to id: UUID?) {
        grades.append(grade)
        guard let id, let index = messages.firstIndex(where: { $0.id == id }) else {
            persist()
            return
        }
        if case .user(let text, _, _) = messages[index].kind {
            withAnimation(.easeOut(duration: 0.4)) {
                messages[index].kind = .user(text: text, grade: grade, isBeingGraded: false)
            }
        }
        persist()
    }

    /// Pending and rejected answers look different: rejected answers have no endless spinner.
    private func markUser(_ id: UUID?, isBeingGraded: Bool) {
        guard let id, let index = messages.firstIndex(where: { $0.id == id }),
              case .user(let text, let grade, _) = messages[index].kind else { return }
        messages[index].kind = .user(text: text, grade: grade, isBeingGraded: isBeingGraded)
    }

    /// Surfaces the real AFM problem and remembers exactly how to retry it.
    private func handle(_ error: Error, failed step: FailedStep) {
        if error is CancellationError { return }
        isGrading = false
        isCoachTyping = false
        failedStep = step
        coachingError = error.localizedDescription
        Logger.afm.error("Debrief AFM step failed: \(error.localizedDescription, privacy: .public)")
    }

    /// Works out the final scores and shows the "Debrief Complete" panel.
    private func finish() {
        let scores = coach.finalScores(from: grades, context: context)

        result = DebriefResult(scores: scores, xp: reward.xp, streak: reward.streak)
        focus = nil

        withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) {
            isComplete = true
        }
        persist()
    }

    /// Stops every background job. Called when the screen goes away.
    func cancelAll() {
        // Stop the live microphone + transcription engine first.
        transcriber.cancel()
        stopRecordingState()
        recordingTask?.cancel()
        flowTask?.cancel()
    }

    /// Adds a chat row with a little spring, and saves the draft.
    private func append(_ kind: DebriefMessage.Kind) {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) {
            messages.append(DebriefMessage(kind: kind))
        }
        persist()
    }

    // MARK: Leaving and coming back

    /// Writes the conversation out immediately — used when the user taps "Finish Later".
    func persistNow() {
        persist()
    }

    /// Rebuilds the conversation from a saved draft so the debrief continues mid-way
    /// instead of starting again at the greeting.
    func restore(from draft: DebriefDraft) {
        messages = draft.messages.map { stored in
            switch stored.role {
            case .coach:
                return DebriefMessage(kind: .ai(stored.text))
            case .user:
                return DebriefMessage(kind: .user(text: stored.text, grade: stored.grade?.restored, isBeingGraded: false))
            case .divider:
                return DebriefMessage(kind: .divider(question: stored.question))
            }
        }
        answers = draft.answers
        grades = draft.grades.map { $0.restored }
        questionNumber = draft.questionNumber
        focus = draft.focus.flatMap(DebriefParameter.init(rawValue:))
        currentQuestion = draft.currentQuestion ?? messages.compactMap({ message -> String? in
            if case .ai(let text) = message.kind { return text }
            return nil
        }).last ?? ""

        isRestored = true

        // Drafts from the old fixed-flow version used four answers as their completion marker.
        let completedLegacyDraft = draft.isComplete == nil && answers.count > 3
        if draft.isComplete == true || completedLegacyDraft {
            finish()
        } else if let last = messages.last {
            switch last.kind {
            case .divider:
                resumeStep = .ask(number: questionNumber, divider: false)
            case .user(_, let grade, _):
                guard grade != nil else {
                    // An interrupted or rejected answer can be replaced on the same question.
                    resumeStep = .none
                    return
                }
                if questionNumber >= Self.maxFollowUpCount {
                    resumeStep = .closing
                } else {
                    resumeStep = .ask(number: questionNumber + 1, divider: true)
                }
            case .ai:
                resumeStep = .none
            }
        }
    }

    /// Saves the current conversation for this quest (only when `questID` is set).
    private func persist() {
        guard let questID else { return }
        DebriefDraftStore.save(snapshot(), for: questID)
    }

    /// Turns the live conversation into plain, saveable values.
    private func snapshot() -> DebriefDraft {
        DebriefDraft(
            messages: messages.map { message in
                switch message.kind {
                case .ai(let text):
                    return DebriefDraft.Message(role: .coach, text: text)
                case .user(let text, let grade, _):
                    return DebriefDraft.Message(
                        role: .user,
                        text: text,
                        grade: grade.map { DebriefDraft.Grade($0) }
                    )
                case .divider(let question):
                    return DebriefDraft.Message(role: .divider, question: question)
                }
            },
            answers: answers,
            grades: grades.map { DebriefDraft.Grade($0) },
            questionNumber: questionNumber,
            focus: focus?.rawValue,
            currentQuestion: currentQuestion,
            isComplete: isComplete
        )
    }
}

// MARK: - The screen

struct QuestDebriefScreen: View {
    var onExit: (DebriefOutcome) -> Void

    // SwiftData's "save box". Used to store the scores, XP and streak.
    @Environment(\.modelContext) private var modelContext
    // The user's profile (name, streak). @Query keeps it up to date.
    @Query private var profiles: [Profile]

    // nil in the preview; set when debriefing a real quest.
    private let quest: Quest?
    // The conversation. @State keeps the same session alive while the screen is open.
    @State private var session: DebriefSession
    // Text typed in the answer box but not sent yet.
    @State private var draft = ""
    // Opens the "Leave debrief early?" sheet.
    @State private var showLeave = false
    // Shows an alert if microphone permission was denied.
    @State private var showMicSettingsAlert = false
    // True while the keyboard is up for the answer box.
    @FocusState private var isTyping: Bool

    // SwiftUI only: this is how the user leaves the app to Settings.
    @Environment(\.openURL) private var openURL

    /// The production debrief has one coach: AFM. Failures are retried explicitly.
    private static func defaultCoach() -> any DebriefCoaching {
        AFMDebriefCoach()
    }

    /// For previews: a debrief without a saved quest.
    init(context: DebriefContext,
         coach: (any DebriefCoaching)? = nil,
         onExit: @escaping (DebriefOutcome) -> Void) {
        self.quest = nil
        _session = State(initialValue: DebriefSession(context: context, coach: coach ?? Self.defaultCoach()))
        self.onExit = onExit
    }

    /// For a real quest. Resumes a saved draft if there is one.
    init(quest: Quest,
         coach: (any DebriefCoaching)? = nil,
         onExit: @escaping (DebriefOutcome) -> Void) {
        self.quest = quest

        let session = DebriefSession(
            context: DebriefContext(
                questTitle: quest.title,
                category: quest.category,
                intensity: quest.intensity,
                questNotes: quest.notes
                // userName is filled in by `.task` once profiles load
            ),
            coach: coach ?? Self.defaultCoach()
        )
        // Pick up an unfinished debrief where the user left it.
        session.questID = quest.id
        if let draft = DebriefDraftStore.load(for: quest.id) {
            session.restore(from: draft)
        }

        _session = State(initialValue: session)
        self.onExit = onExit
    }

    /// Warning shown in the leave sheet when something would be lost.
    private var unsentText: String? {
        if session.isRecording { return "Unsent audio (\(session.timeText)) will be discarded" }
        if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Your unsent answer will be discarded" }
        return nil
    }

    var body: some View {
        ZStack {
            MokoBackdrop()

            VStack(spacing: 0) {
                // Single-line top header with back button and centered quest title
                headerBar

                // ScrollViewReader lets us scroll to the invisible "bottom" marker from code.
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 0) {
                            conversation
                            Color.clear.frame(height: 1).id("bottom")
                        }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    // Keep the newest message in view whenever the chat changes.
                    .onChange(of: session.messages.count) { _, _ in scrollToBottom(proxy) }
                    .onChange(of: session.isCoachTyping) { _, _ in scrollToBottom(proxy) }
                    .onChange(of: session.isRecording) { _, _ in scrollToBottom(proxy) }
                    .onChange(of: session.isComplete) { _, _ in scrollToBottom(proxy) }
                    .onChange(of: isTyping) { _, _ in scrollToBottom(proxy) }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomArea
        }
        .sheet(isPresented: $showLeave) {
            DebriefLeaveSheet(
                unsentText: unsentText,
                onKeepGoing: { showLeave = false },
                onFinishLater: { exit(.finishLater) },
                onLeave: { exit(.leave) }
            )
        }
        // `.task` runs when the screen appears and is cancelled when it goes away.
        .task {
            // Give the coach the user's first name so it can greet them personally.
            if let name = profiles.first?.username, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let firstName = name.split(separator: " ").first.map(String.init) ?? name
                session.context.userName = firstName
            }
            syncReward()
            await session.start()

            // A debrief that was already finished when it was saved still needs its scores stored.
            if session.isComplete {
                recordDebrief()
            }
        }
        // Save the scores as soon as the last answer is graded.
        .onChange(of: session.isComplete) { _, isComplete in
            if isComplete {
                recordDebrief()
            }
        }
        // Pause the recording while the leave sheet is open.
        .onChange(of: showLeave) { _, isShown in
            session.isPaused = isShown
        }
        .onDisappear {
            session.cancelAll()
        }
        // Haptics: a tap for each new message, a thump when recording starts/stops, success at the end.
        .sensoryFeedback(.impact(weight: .light), trigger: session.messages.count)
        .sensoryFeedback(.impact(weight: .medium), trigger: session.isRecording)
        .sensoryFeedback(.success, trigger: session.isComplete)
        // AFM errors stay visible and retry the exact failed step instead of using dummy coaching.
        .alert("Coach Unavailable", isPresented: Binding(
            get: { session.coachingError != nil },
            set: { _ in }
        )) {
            Button("Try Again") {
                Task { await session.retry() }
            }
        } message: {
            Text(session.coachingError ?? AFM.availabilityDescription)
        }
        .alert("Microphone & Speech Access Needed", isPresented: $showMicSettingsAlert) {
            Button("Open Settings") {
                // Deep link into this app's Settings page.
                if let url = URL(string: "app-settings:") { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("To answer by voice, please allow both Microphone and Speech Recognition access in Settings. You can also type your reflections.")
        }
    }

    // MARK: Header

    /// Single-line top header bar displaying the quest title.
    private var headerBar: some View {
        HStack {
            Spacer(minLength: 16)

            Text(session.context.questTitle)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 16)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.35)) {
            proxy.scrollTo("bottom", anchor: .bottom)
        }
    }

    /// Keeps the completion panel's XP and streak in sync with saved progress.
    /// Streak comes from StreakService (ActivityRecord rows) — the single source
    /// of truth — so the preview matches what every other screen shows.
    private func syncReward() {
        guard let quest else { return }

        let existing = (try? modelContext.fetch(FetchDescriptor<ActivityRecord>())) ?? []
        let stats = StreakService.shared.stats(from: existing, at: quest.date)
        session.reward = QuestReward(
            xp: quest.awardedXP,
            streak: stats.currentStreak
        )
    }

    /// Persists the debrief scores and any XP/streak that have not been awarded yet.
    private func recordDebrief() {
        guard let quest, let result = session.result else { return }

        let reward = QuestProgress.saveDebrief(result, for: quest, in: modelContext)
        session.reward = reward
        // The debrief is behind us: the saved draft has done its job.
        DebriefDraftStore.clear(for: quest.id)

        if var updated = session.result {
            updated.xp = reward.xp
            updated.streak = reward.streak
            session.result = updated
        }

        // Insights are refreshed only from measured values, never invented 55-point baselines.
        if let courage = result.scores[.courage], let clarity = result.scores[.clarity],
           let presence = result.scores[.presence], let warmth = result.scores[.warmth] {
            let scores = InsightsScores(
                clarity: Double(clarity),
                courage: Double(courage),
                presence: Double(presence),
                warmth: Double(warmth)
            )
            Task { @MainActor in
                await DynamicParameterAnalysisStore.shared.refreshAnalysisIfNeeded(scores: scores, recentObservations: [quest.title])
            }
        }
    }

    /// Leaves the debrief, keeping the conversation for "Finish Later" and dropping it when
    /// the debrief is completed or its progress is given up.
    private func exit(_ outcome: DebriefOutcome) {
        if let quest {
            switch outcome {
            case .finishLater:
                session.persistNow()
            case .completed, .leave:
                DebriefDraftStore.clear(for: quest.id)
            }
        }
        onExit(outcome)
    }

    // MARK: Conversation

    private var conversation: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(session.messages) { message in
                messageView(message)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            
            // Show loading while coach is thinking
            if session.isCoachTyping {
                HStack(spacing: 10) {
                    MokoInlineLoader(size: 28)
                    Text("Your coach is thinking...")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(MokoScreenTheme.Colors.textBody)
                }
                .transition(.opacity)
            }
            
            // Show one white completion card when the debrief is complete.
            if session.isComplete, let result = session.result {
                ScoreReveal(
                    scores: Dictionary(uniqueKeysWithValues: result.scores.compactMap { parameter, score -> (StatParameter, Int)? in
                        guard let stat = StatParameter(rawValue: parameter.rawValue.lowercased()) else { return nil }
                        return (stat, score)
                    }),
                    // The old green panel used a fixed +8; keep the same comparison line.
                    comparison: 8,
                    xp: result.xp,
                    streak: result.streak,
                    onContinue: { exit(.completed) }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }


            if session.isRecording {
                DebriefRecordingCard(
                    levels: session.levels,
                    elapsed: session.timeText,
                    transcript: session.transcript,
                    onStop: { session.finishRecording() }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, MokoScreenTheme.Space.page)
        .padding(.top, 16)
        .padding(.bottom, 20)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: session.isCoachTyping)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: session.isRecording)
    }

    /// Picks the right bubble for one chat row.
    @ViewBuilder
    private func messageView(_ message: DebriefMessage) -> some View {
        switch message.kind {
        case .ai(let text):
            DebriefCoachBubble(text: text)
        case .user(let text, let grade, let isBeingGraded):
            DebriefUserBubble(text: text, grade: grade, isBeingGraded: isBeingGraded)
        case .divider(let number):
            DebriefQuestionHeader(number: number)
        }
    }

    // MARK: Bottom area

    /// The answer box (plus the orb while recording). Hidden once the white results card shows.
    @ViewBuilder
    private var bottomArea: some View {
        if !session.isComplete {
            VStack(spacing: 10) {
                if session.isRecording {
                    DebriefOrb(level: session.orbLevel)
                        .frame(height: 128)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }

                composer
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(
                LinearGradient(
                    colors: [DebriefStyle.screenBg.opacity(0), DebriefStyle.screenBg],
                    startPoint: .top,
                    endPoint: .center
                )
                .ignoresSafeArea()
            )
            .animation(.spring(response: 0.5, dampingFraction: 0.85), value: session.isRecording)
        }
    }

    private var placeholder: String {
        if session.isRecording { return "Listening…" }
        return session.canAnswer ? "Speak, or type instead" : "Your coach is thinking…"
    }

    /// Text field + mic/send button + close button.
    private var composer: some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: $draft, axis: .vertical)
                .mokoText(MokoScreenTheme.Typeface.body)
                .lineLimit(1...4)
                .focused($isTyping)
                .disabled(!session.canAnswer || session.isRecording)
                .padding(.leading, 6)

            inputButton

            Button {
                isTyping = false
                showLeave = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(DebriefStyle.accent))
                    .contentShape(Circle())
            }
            .buttonStyle(DebriefPressStyle())
            .accessibilityLabel("Leave debrief")
        }
        .padding(.leading, 16)
        .padding(.trailing, 7)
        .padding(.vertical, 7)
        .frame(minHeight: 58)
        .mokoCard()
    }

    /// Send (when there's text), discard (while recording) or start the mic.
    @ViewBuilder
    private var inputButton: some View {
        let hasText = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        if hasText {
            Button {
                let text = draft
                draft = ""
                isTyping = false
                session.submit(text)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(DebriefStyle.accent))
                    .contentShape(Circle())
            }
            .buttonStyle(DebriefPressStyle())
            .accessibilityLabel("Send answer")
            .transition(.scale.combined(with: .opacity))
        } else if session.isRecording {
            Button {
                session.cancelRecording()
            } label: {
                Image(systemName: "mic.slash.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DebriefStyle.danger)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(DebriefStyle.danger.opacity(0.12)))
                    .contentShape(Circle())
            }
            .buttonStyle(DebriefPressStyle())
            .accessibilityLabel("Discard recording")
        } else {
            Button {
                handleMicTap()
            } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(DebriefStyle.accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(DebriefStyle.soft.opacity(0.7)))
                    .contentShape(Circle())
            }
            .buttonStyle(DebriefPressStyle())
            .disabled(!session.canAnswer)
            .opacity(session.canAnswer ? 1 : 0.4)
            .accessibilityLabel("Answer by voice")
        }
    }

    /// Handles mic button tap: requests microphone and speech recognition permissions on
    /// first use, or alerts the user to go to Settings if either was denied.
    private func handleMicTap() {
        isTyping = false
        Task {
            // --- Step 1: microphone permission ---
            let micPermission = AVAudioApplication.shared.recordPermission
            let micGranted: Bool
            switch micPermission {
            case .granted:
                micGranted = true
            case .undetermined:
                // First time: show the iOS system microphone dialog.
                micGranted = await AVAudioApplication.requestRecordPermission()
            case .denied:
                micGranted = false
            @unknown default:
                micGranted = await AVAudioApplication.requestRecordPermission()
            }

            guard micGranted else {
                showMicSettingsAlert = true
                return
            }

            // --- Step 2: speech recognition permission ---
            let speechStatus = SFSpeechRecognizer.authorizationStatus()
            let speechGranted: Bool
            switch speechStatus {
            case .authorized:
                speechGranted = true
            case .notDetermined:
                // First time: show the iOS speech recognition dialog.
                speechGranted = await withCheckedContinuation { continuation in
                    SFSpeechRecognizer.requestAuthorization { status in
                        continuation.resume(returning: status == .authorized)
                    }
                }
            case .denied, .restricted:
                speechGranted = false
            @unknown default:
                speechGranted = false
            }

            guard speechGranted else {
                showMicSettingsAlert = true
                return
            }

            // Both permissions granted — start live recording + transcription.
            await session.startRecording()
        }
    }
}

// MARK: - Shared button feel

/// Shrinks a button slightly while it is pressed.
struct DebriefPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

// MARK: - Bubbles

/// The coach's message. The letters type in one by one (all at once with Reduce Motion).
struct DebriefCoachBubble: View {
    let text: String

    // The phone setting "Reduce Motion". If it is on, the text appears instantly.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // How many letters are visible so far.
    @State private var shownCount = 0
    // True after the first text has been typed, so a replacement greeting appears instantly.
    @State private var hasTyped = false

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Text(text).opacity(0) // reserves the final size so the bubble doesn't jump
                Text(String(text.prefix(shownCount)))
            }
            .mokoText(MokoScreenTheme.Typeface.body)
            .foregroundStyle(DebriefStyle.title)
            .lineSpacing(3)
            .padding(.horizontal, 18)
            .padding(.vertical, 15)
            .mokoCard()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)

            Spacer(minLength: 44)
        }
        // Restarts whenever `text` changes. Adds one letter every 14 ms.
        .task(id: text) {
            // The coach's personalised opening replaces the instant fallback.
            // Show the replacement in full instead of typing it out again.
            if hasTyped || reduceMotion {
                shownCount = text.count
                hasTyped = true
                return
            }
            hasTyped = true
            shownCount = 0
            while shownCount < text.count {
                try? await Task.sleep(for: .milliseconds(14))
                if Task.isCancelled { return }
                shownCount += 1
            }
        }
    }
}

/// The user's answer, with a confidence meter that fills in once it's graded.
struct DebriefUserBubble: View {
    let text: String
    let grade: DebriefGrade?
    let isBeingGraded: Bool

    // True when the user has tapped to see the coach's note.
    @State private var expanded = false
    // How full the confidence bar is, 0...1. Animated up when the grade arrives.
    @State private var meter: Double = 0
    // True until the grade arrives. Dims the bar.
    @State private var waiting = false

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 28)

            VStack(alignment: .leading, spacing: 0) {
                Text(text)
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(DebriefStyle.title)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 15)

                Rectangle()
                    .fill(DebriefStyle.border)
                    .frame(height: 1)

                footer

                if expanded, let grade {
                    details(grade)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .mokoCard(fill: MokoScreenTheme.Colors.surfaceLavender)
        }
        // `initial: true` also runs this once when the bubble first appears.
        .onChange(of: grade, initial: true) { _, _ in syncMeter() }
        .onChange(of: isBeingGraded) { _, _ in syncMeter() }
    }

    /// Fills the bar to the grade's confidence, or marks it as waiting.
    private func syncMeter() {
        if let grade {
            waiting = false
            withAnimation(.easeOut(duration: 1.0)) {
                meter = Double(grade.confidence) / 100
            }
        } else {
            waiting = isBeingGraded
            meter = 0
        }
    }

    /// "Confidence" + bar + number. Tapping it shows or hides the details.
    private var footer: some View {
        Button {
            guard grade != nil else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                expanded.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                Text("Confidence")
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(DebriefStyle.subtext)

                meterBar

                if let grade {
                    Text("\(grade.confidence)")
                        .mokoText(MokoScreenTheme.Typeface.slider)
                        .foregroundStyle(DebriefStyle.accent)
                        .monospacedDigit()
                } else if isBeingGraded {
                    MokoInlineLoader(size: 18)
                } else {
                    Text("Not scored")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(DebriefStyle.subtext)
                }

                Image(systemName: "chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DebriefStyle.title)
                    .rotationEffect(.degrees(expanded ? 180 : 0))
                    .opacity(grade == nil ? 0.3 : 1)
            }
            .padding(.horizontal, 18)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(grade.map { "Confidence \($0.confidence). Tap for details." } ?? (isBeingGraded ? "Grading" : "Not scored; clarification requested"))
    }

    private var meterBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DebriefStyle.soft.opacity(0.9))

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [DebriefStyle.soft, DebriefStyle.accent],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(6, geo.size.width * meter))
                    .opacity(waiting ? 0.35 : 1)
            }
        }
        .frame(height: 6)
    }

    /// The coach's note and the parameter chip, shown when expanded.
    private func details(_ grade: DebriefGrade) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(grade.note)
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(DebriefStyle.subtext)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                if let focus = grade.focus {
                    HStack(spacing: 6) {
                        Image(systemName: focus.symbol)
                            .font(.system(size: 11, weight: .semibold))
                        Text("\(focus.rawValue) \(grade.score)")
                            .mokoText(MokoScreenTheme.Typeface.caption)
                    }
                    .foregroundStyle(focus.accent)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Capsule().fill(focus.tint))
                } else {
                    Text("Your story")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(DebriefStyle.accent)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Capsule().fill(DebriefStyle.soft.opacity(0.7)))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.bottom, 16)
        .padding(.top, 2)
    }
}

/// A follow-up number within the required three-question sequence.
struct DebriefQuestionHeader: View {
    let number: Int

    var body: some View {
        HStack {
            Text("Follow-up questions")
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(MokoScreenTheme.Colors.textBody)

            Spacer()

            Text("Question \(number) of \(DebriefSession.maxFollowUpCount)")
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(DebriefStyle.title)
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Capsule().fill(DebriefStyle.soft))
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Recording

/// The card in the chat while recording: stop button, waveform, timer and live words.
struct DebriefRecordingCard: View {
    let levels: [Double]
    let elapsed: String
    let transcript: String
    var onStop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Button(action: onStop) {
                    ZStack {
                        Circle().fill(DebriefStyle.danger.opacity(0.14))
                        Circle().fill(DebriefStyle.danger).frame(width: 26, height: 26)
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(Color.white)
                            .frame(width: 10, height: 10)
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                }
                .buttonStyle(DebriefPressStyle())
                .accessibilityLabel("Stop and send")

                waveform

                Text(elapsed)
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .monospacedDigit()
                    .foregroundStyle(DebriefStyle.subtext)
            }

            // Live transcript with a caret that blinks twice a second.
            TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
                let caretOn = Int(timeline.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
                let words = Text(transcript.isEmpty ? "Listening…" : transcript)
                    .foregroundStyle(transcript.isEmpty ? DebriefStyle.subtext : DebriefStyle.title)
                let caret = Text(" ▏").foregroundStyle(caretOn ? DebriefStyle.accent : Color.clear)

                // Putting one Text inside another keeps both colours in a single line of text.
                Text("\(words)\(caret)")
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .mokoCard(fill: MokoScreenTheme.Colors.surfaceLavender)
    }

    /// Newest sound on the right, older sound fading out on the left.
    private var waveform: some View {
        HStack(spacing: 3) {
            ForEach(levels.indices, id: \.self) { index in
                let age = Double(index) / Double(max(levels.count - 1, 1))

                Capsule()
                    .fill(age > 0.6 ? DebriefStyle.accent : MokoScreenTheme.Colors.dataViolet)
                    .opacity(0.35 + 0.65 * age)
                    .frame(width: 3, height: 5 + CGFloat(levels[index]) * 26)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 34)
        .animation(.easeOut(duration: 0.1), value: levels)
    }
}

/// The animation shown while listening: a glowing orb that swells with your voice,
/// ringed by slowly turning dots.
struct DebriefOrb: View {
    var level: Double

    // The phone setting "Reduce Motion". If it is on, the rings don't spin.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Flipped once on appear. `repeatForever` then keeps the rings turning on their own.
    @State private var spin = false

    var body: some View {
        ZStack {
            DebriefDottedRing(count: 30, radius: 60, color: DebriefStyle.accent)
                .rotationEffect(.degrees(spin ? 360 : 0))

            DebriefDottedRing(count: 18, radius: 47, color: MokoScreenTheme.Colors.dataViolet)
                .rotationEffect(.degrees(spin ? -360 : 0))

            // Glow that follows the voice
            Circle()
                .fill(
                    RadialGradient(
                        colors: [DebriefStyle.accent.opacity(0.35), DebriefStyle.accent.opacity(0)],
                        center: .center,
                        startRadius: 8,
                        endRadius: 62
                    )
                )
                .frame(width: 124, height: 124)
                .scaleEffect(1 + 0.22 * level)
                .animation(.easeOut(duration: 0.12), value: level)

            Circle()
                .fill(DebriefStyle.soft.opacity(0.8))
                .frame(width: 78, height: 78)
                .scaleEffect(1 + 0.12 * level)
                .animation(.easeOut(duration: 0.12), value: level)

            // Core
            Circle()
                .fill(
                    LinearGradient(
                        colors: [MokoScreenTheme.Colors.dataViolet, DebriefStyle.accent],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 58, height: 58)
                .overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 2).padding(7))
                .overlay(
                    Circle()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 10, height: 10)
                        .blur(radius: 1)
                        .offset(x: -11, y: -12)
                )
                .shadow(color: DebriefStyle.accent.opacity(0.35), radius: 12, x: 0, y: 6)
                .scaleEffect(1 + 0.08 * level)
                .animation(.easeOut(duration: 0.12), value: level)
        }
        .frame(width: 132, height: 132)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 24).repeatForever(autoreverses: false)) {
                spin = true
            }
        }
        .accessibilityHidden(true)
    }
}

/// `count` dots spaced evenly round a circle of `radius`. Every 3rd dot is bigger.
struct DebriefDottedRing: View {
    let count: Int
    let radius: CGFloat
    let color: Color

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                let angle = Double(index) / Double(count) * 2 * Double.pi
                let size: CGFloat = index % 3 == 0 ? 5 : 3

                Circle()
                    .fill(color.opacity(0.3 + 0.7 * Double(index % 4) / 3))
                    .frame(width: size, height: size)
                    .offset(x: CGFloat(cos(angle)) * radius, y: CGFloat(sin(angle)) * radius)
            }
        }
    }
}

// MARK: - Leave early?

/// The sheet behind the close button: Keep Going, Finish Later or Leave Progress.
struct DebriefLeaveSheet: View {
    var unsentText: String?
    var onKeepGoing: () -> Void
    var onFinishLater: () -> Void
    var onLeave: () -> Void

    // The measured height of the content. The sheet is sized to fit it exactly.
    @State private var contentHeight: CGFloat = 280

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(DebriefStyle.danger)
                    .frame(width: 44, height: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DebriefStyle.soft))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DebriefStyle.border, lineWidth: 1))

                VStack(alignment: .leading, spacing: 3) {
                    Text("Leave debrief early?")
                        .mokoText(MokoScreenTheme.Typeface.section)
                        .foregroundStyle(DebriefStyle.title)

                    Text("Take a breath. No penalty for stepping away.")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(DebriefStyle.subtext)
                }
            }

            // Orange warning pill: something unsent would be lost.
            if let unsentText {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Color(red: 232/255, green: 120/255, blue: 60/255))
                        .frame(width: 6, height: 6)

                    Text(unsentText)
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(Color(red: 170/255, green: 90/255, blue: 40/255))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(Capsule().fill(Color(red: 253/255, green: 241/255, blue: 228/255)))
                .overlay(Capsule().stroke(Color(red: 248/255, green: 222/255, blue: 196/255), lineWidth: 1))
            }

            VStack(spacing: 10) {
                DebriefLeaveOption(
                    symbol: "arrowshape.turn.up.right.fill",
                    title: "Keep Going",
                    subtitle: "Resume debrief",
                    style: .primary,
                    action: onKeepGoing
                )

                DebriefLeaveOption(
                    symbol: "flag.checkered",
                    title: "Finish Later",
                    subtitle: "Saved to daily quests",
                    style: .plain,
                    action: onFinishLater
                )

                DebriefLeaveOption(
                    symbol: "rectangle.portrait.and.arrow.right",
                    title: "Leave Progress",
                    subtitle: "Streak kept",
                    style: .danger,
                    action: onLeave
                )
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        // Reads the content's real height and stores it, so the sheet below can match it.
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            contentHeight = height
        }
        .presentationDetents([.height(contentHeight)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .presentationBackground { MokoBackdrop() }
    }
}

/// One big option row in the leave sheet.
struct DebriefLeaveOption: View {
    enum Style {
        case primary, plain, danger
    }

    let symbol: String
    let title: String
    let subtitle: String
    let style: Style
    var action: () -> Void

    private var background: Color {
        style == .primary ? DebriefStyle.accent : Color.white
    }

    private var titleColor: Color {
        style == .primary ? Color.white : DebriefStyle.title
    }

    private var subtitleColor: Color {
        style == .primary ? Color.white.opacity(0.75) : DebriefStyle.subtext
    }

    private var iconBackground: Color {
        switch style {
        case .primary: return Color.white.opacity(0.14)
        case .plain:   return DebriefStyle.soft
        case .danger:  return DebriefStyle.danger.opacity(0.10)
        }
    }

    private var iconColor: Color {
        switch style {
        case .primary: return Color.white
        case .plain:   return DebriefStyle.accent
        case .danger:  return DebriefStyle.danger
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(iconBackground))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .mokoText(MokoScreenTheme.Typeface.slider)
                        .foregroundStyle(titleColor)

                    Text(subtitle)
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(subtitleColor)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .mokoCard(fill: background)
        }
        .buttonStyle(DebriefPressStyle())
    }
}

// MARK: - Previews
#Preview("Debrief") {
    QuestDebriefScreen(
        context: DebriefContext(questTitle: "Coffee with Arjun", category: .dating, intensity: .medium)
    ) { _ in }
    .modelContainer(for: [Profile.self, Quest.self, InsightsModel.self], inMemory: true)
}

#Preview("Leave sheet") {
    Color.gray
        .sheet(isPresented: .constant(true)) {
            DebriefLeaveSheet(
                unsentText: "Unsent audio (0:07) will be discarded",
                onKeepGoing: {}, onFinishLater: {}, onLeave: {}
            )
        }
}

#Preview("Complete") {
    ZStack(alignment: .bottom) {
        MokoBackdrop()

        ScoreReveal(
            scores: [
                .courage: 82,
                .clarity: 70,
                .presence: 78,
                .warmth: 86
            ],
            comparison: 8,
            xp: 50,
            streak: 4,
            onContinue: {}
        )
        .padding(16)
    }
}
