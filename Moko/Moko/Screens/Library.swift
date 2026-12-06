//
//  Library.swift
//  Moko
//
//  The quest library: browsing saved quests, filtering them, and running the
//  guided simulation. Merged from the former Features/QuestLibrary files.
//

import AVFoundation
import Foundation
import Lottie
import Observation
import OSLog
import Speech
import SwiftData
import SwiftUI


// ==========================================================================
// MARK: - QuestLibraryView
// ==========================================================================


/// A small route value so a library card can push the practice screen.
private struct PracticeRoute: Identifiable, Hashable {
    let id = UUID()
    let title: String
}


struct QuestLibraryView: View {
    // MARK: - Properties

    /// When true, tapping a card starts a voice practice instead of opening
    /// the quest briefing. The Simulate tab uses this mode.
    var startsPractice: Bool = false

    // SwiftData's "save box". Used to find or create the quest behind a card.
    @Environment(\.modelContext) private var modelContext
    // The phone setting "Reduce Motion". Cards fade in without sliding when it is on.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Downloads the library from Supabase. @State keeps it alive between redraws.
    @State private var store = QuestLibraryStore()
    // What the user typed in the search bar.
    @State private var searchText: String = ""
    // Which type chip is picked. nil means "All" and keeps the sideways rows.
    @State private var selectedType: String?
    // Setting this pushes the quest briefing.
    @State private var openedQuest: Quest?
    // Setting this starts a voice practice (Simulate tab only).
    @State private var practiceRoute: PracticeRoute?
    // Card size that grows with the user's text size setting.
    @ScaledMetric(relativeTo: .body) private var cardWidth: CGFloat = 164
    @ScaledMetric(relativeTo: .body) private var cardHeight: CGFloat = 224
    /// Artwork URL of the library quest currently being opened. Passed to the
    /// detail screen so it shows the card's image instead of the category
    /// placeholder. Only set for quest library quests, never custom quests.
    @State private var libraryArtworkURL: URL?

    // MARK: - Filtered Data

    /// Sections after the search and the type filter.
    /// Curly apostrophes (’) are treated like straight ones (') so "don't" finds "don’t".
    private var filteredSections: [QuestSection] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searchedSections: [QuestSection]

        if query.isEmpty {
            searchedSections = store.sections
        } else {
            let normalizedQuery = query.replacingOccurrences(of: "’", with: "'")
            searchedSections = store.sections.compactMap { section in
                let matchingQuests = section.quests.filter { quest in
                    let normalizedTitle = quest.title.replacingOccurrences(of: "’", with: "'")
                    return normalizedTitle.localizedCaseInsensitiveContains(normalizedQuery)
                }
                guard !matchingQuests.isEmpty else { return nil }
                return QuestSection(title: section.title, category: section.category, quests: matchingQuests)
            }
        }

        // "All" (nil) keeps every section. One type keeps only its own section.
        guard let selectedType else { return searchedSections }
        return searchedSections.filter { $0.title == selectedType }
    }

    // MARK: - Body
    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                MokoBackdrop()

                if store.isLoading || !store.hasAttemptedLoad {
                    // Lottie loading animation shows while the quest library is loading (not inside cards).
                    VStack(spacing: 12) {
                        MokoLottieView(animation: .loading2, loopMode: .loop)
                            .frame(width: 260, height: 260)
                        Text("Loading quests…")
                            .mokoText(MokoFont.Typeface.body)
                            .foregroundStyle(MokoColor.nightMuted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 22) {
                            headerSection

                            searchBar
                                .padding(.horizontal, MokoLayout.Space.page)

                            // Only show the chips once there is something to filter.
                            if !store.sections.isEmpty {
                                QuestLibraryFilterBar(
                                    sections: store.sections,
                                    selectedTitle: $selectedType
                                )
                            }

                            libraryContent
                        }
                        .padding(.bottom, 16)
                    }
                }
            }
            // `.task` runs when the screen appears. Downloads the library the first time only.
            .task {
                await store.loadIfNeeded()
            }
            // If a refresh removes the picked type, quietly return to "All".
            .onChange(of: store.sections.map(\.title)) { _, types in
                if let selectedType, !types.contains(selectedType) {
                    self.selectedType = nil
                }
            }
            // Matches the Overview, Quests and Relax tab headers.
            .navigationTitle("Quest Library")
            .tint(MokoColor.nightMuted)
            .toolbar(.hidden, for: .navigationBar)
            // Pushes the briefing whenever `openedQuest` is set.
            .navigationDestination(item: $openedQuest) { quest in
                QuestDetailScreen(quest: quest, libraryArtworkURL: libraryArtworkURL)
            }
            // Simulate tab: a library card starts a voice practice instead.
            .navigationDestination(item: $practiceRoute) { route in
                SimulationScreen(questTitle: route.title)
            }
        }
    }

    // MARK: - Header


    /// Search field below the title and above the quest results.
    private var searchBar: some View {
        ZStack {
            Capsule()
                .fill(MokoColor.surface)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                    .accessibilityHidden(true)

                TextField(
                    "",
                    text: $searchText,
                    prompt: Text("Search quests")
                        .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                )
                .font(.body)
                .foregroundStyle(MokoColor.night)
                .tint(MokoColor.tangerine)
                .submitLabel(.search)
                .accessibilityLabel("Search quests")

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
        }
        .frame(height: 48)
        .overlay {
            Capsule().stroke(MokoColor.skyTint, lineWidth: 1)
        }
    }

    private var headerSection: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(startsPractice ? "Practice" : "Quest Library")
                .mokoText(MokoFont.Typeface.title1)
                .foregroundStyle(MokoColor.night)

            Spacer(minLength: 12)

            Button {
                Task { await store.load() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(QuestStyle.accent)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(store.isLoading)
            .accessibilityLabel("Refresh quests")
        }
        .padding(.horizontal, MokoLayout.Space.page)
        .padding(.top, 14)
    }

    // MARK: - Content

    /// Error, empty, "no search results" or the category rows.
    @ViewBuilder
    private var libraryContent: some View {
        if let error = store.errorMessage, store.sections.isEmpty {
            ContentUnavailableView {
                Label("Couldn't load quests", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Try Again") {
                    Task { await store.load() }
                }
                .buttonStyle(.borderedProminent)
                .tint(QuestStyle.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else if store.sections.isEmpty {
            ContentUnavailableView {
                Label("No quests yet", systemImage: "sparkles")
            } description: {
                Text("New quests will appear here as soon as they're added.")
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else if filteredSections.isEmpty {
            emptyFilteredContent
        } else {
            // Some quests are already showing, but the latest refresh failed.
            if let error = store.errorMessage {
                refreshFailedBanner(error)
            }

            // "All" keeps the sideways category rows. One type becomes a vertical list.
            if selectedType == nil {
                ForEach(Array(filteredSections.enumerated()), id: \.element.id) { sectionIndex, section in
                    sectionView(for: section, sectionIndex: sectionIndex)
                }
            } else {
                ForEach(Array(filteredSections.enumerated()), id: \.element.id) { sectionIndex, section in
                    typeListSectionView(for: section, sectionIndex: sectionIndex)
                }
            }
        }
    }

    /// Shown when the search or the picked type leaves nothing to display.
    private var emptyFilteredContent: some View {
        Group {
            if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentUnavailableView {
                    Label("No \(selectedType ?? "") quests", systemImage: "sparkles")
                } description: {
                    Text("New quests will appear here as soon as they're added.")
                }
            } else {
                ContentUnavailableView.search(text: searchText)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    private func refreshFailedBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))

            Text(message)
                .mokoText(MokoFont.Typeface.caption)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 6)

            Button("Retry") {
                Task { await store.load() }
            }
            .mokoText(MokoFont.Typeface.caption)
            .foregroundStyle(QuestStyle.accent)
        }
        .foregroundStyle(QuestStyle.title)
        .padding(14)
        .mokoCard(fill: MokoColor.skyTint, radius: MokoLayout.Radius.inner, lift: false)
        .padding(.horizontal, MokoLayout.Space.page)
    }

    // MARK: - Section View

    /// One category: a heading and a sideways-scrolling row of cards.
    @ViewBuilder
    private func sectionView(for section: QuestSection, sectionIndex: Int) -> some View {
        // How many cards come before this row. Used to stagger the first cards' entrance.
        let firstCardIndex = filteredSections.prefix(sectionIndex).reduce(0) { $0 + $1.quests.count }

        VStack(alignment: .leading, spacing: 14) {
            Text(section.title)
                .mokoText(MokoFont.Typeface.title2)
                .foregroundStyle(MokoColor.night)
                .padding(.leading, MokoLayout.Space.page)

            // Horizontal scroll that snaps so a card always lines up with the left edge.
            ScrollView(.horizontal) {
                LazyHStack(spacing: 14) {
                    ForEach(Array(section.quests.enumerated()), id: \.element.id) { questIndex, quest in
                        situationCard(for: quest, in: section)
                            .questCardEntrance(order: firstCardIndex + questIndex, reduceMotion: reduceMotion)
                    }
                }
                .scrollTargetLayout()   // tells `.viewAligned` which views to snap to
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .contentMargins(.horizontal, MokoLayout.Space.page, for: .scrollContent)
            .scrollClipDisabled()
        }
    }

    // MARK: - Type List Section View

    /// One type shown as a vertical list: a small group heading and full-width cards.
    /// This is the layout used after a type chip is picked.
    private func typeListSectionView(for section: QuestSection, sectionIndex: Int) -> some View {
        // How many cards come before this section. Keeps the entrance stagger in order.
        let firstCardIndex = filteredSections.prefix(sectionIndex).reduce(0) { $0 + $1.quests.count }
        // "1 quest" reads better than "1 quests".
        let questCountText = section.quests.count == 1 ? "1 quest" : "\(section.quests.count) quests"

        return VStack(alignment: .leading, spacing: 14) {
            // A quiet heading groups the cards, like the day headings in the Quests tab.
            HStack(spacing: 8) {
                Image(systemName: section.category.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(QuestStyle.categoryColor(for: section.category))

                Text(section.title)
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(QuestStyle.subtext)

                Spacer(minLength: 8)

                Text(questCountText)
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(QuestStyle.subtext)
            }
            .padding(.horizontal, MokoLayout.Space.page)

            // The big cards stack vertically and use the full screen width.
            LazyVStack(spacing: 16) {
                ForEach(Array(section.quests.enumerated()), id: \.element.id) { questIndex, quest in
                    QuestLibraryLargeCard(quest: quest, section: section) {
                        open(quest, in: section)
                    }
                    .questCardEntrance(order: firstCardIndex + questIndex, reduceMotion: reduceMotion)
                }
            }
            .padding(.horizontal, MokoLayout.Space.page)
        }
    }

    // MARK: - Situation Card

    private func situationCard(for quest: LibraryQuest, in section: QuestSection) -> some View {
        Button {
            open(quest, in: section)
        } label: {
            cardContent(for: quest, in: section)
        }
        .buttonStyle(DebriefPressStyle())
        .accessibilityLabel("\(quest.title), \(quest.xp) XP")
        .accessibilityHint("Opens the quest briefing")
    }

    /// Picture, title, XP — top to bottom.
    private func cardContent(for quest: LibraryQuest, in section: QuestSection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // 1. Picture area, filled with the quest's pastel tint behind the artwork.
            RoundedRectangle(cornerRadius: MokoLayout.Radius.inner, style: .continuous)
                .fill(quest.tint)
                .frame(width: cardWidth - 24, height: 106)
                .overlay {
                    QuestLibraryArtwork(quest: quest, category: section.category)
                }
                .clipShape(RoundedRectangle(cornerRadius: MokoLayout.Radius.inner, style: .continuous))

            // 2. Title: up to 2 lines. Brown color matches brand quest titles.
            Text(quest.title)
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(QuestStyle.titleBrown)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 39, alignment: .topLeading)
                .padding(.top, 5)

            // 3. Pushes the XP label to the bottom of the card.
            Spacer(minLength: 0)

            // 4. XP label with distinct, high-visibility color per XP tier.
            Text("\(quest.xp) XP")
                .mokoText(MokoFont.Typeface.slider)
                .foregroundStyle(QuestStyle.xpColor(for: quest.xp))
                .frame(maxWidth: .infinity, minHeight: 21.5, alignment: .leading)
        }
        .padding(12)
        .frame(width: cardWidth, height: cardHeight)
        .mokoCard()
    }

    // MARK: - Connections
    /// Opens the quest briefing for a library card. Library cards live outside
    /// the Quests tab, so the saved record is only used to run the debrief.
    private func open(_ item: LibraryQuest, in section: QuestSection) {
        // The Simulate tab treats the library as a list of practice scenes.
        if startsPractice {
            practiceRoute = PracticeRoute(title: item.title)
            return
        }

        libraryArtworkURL = item.artworkURL
        openedQuest = libraryQuest(for: item, in: section)
    }

    /// Reuses an unfinished library quest or creates a new hidden one. Library
    /// quests carry a specific XP value, which keeps them out of the Quests tab
    /// while still letting their debrief scores reach Insights.
    private func libraryQuest(for item: LibraryQuest, in section: QuestSection) -> Quest {
        // #Predicate can't read `item.title` directly, so copy values into locals first.
        let ownerID = CurrentUser.localID
        let title = item.title
        let descriptor = FetchDescriptor<Quest>(
            predicate: #Predicate { quest in
                quest.ownerID == ownerID && quest.title == title
            },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )

        let matches: [Quest]
        do {
            matches = try modelContext.fetch(descriptor)
        } catch {
            Logger.data.error("Library quest lookup failed: \(error.localizedDescription, privacy: .public)")
            matches = []
        }

        if let existing = matches.first(where: {
            $0.isFromLibrary && !$0.debriefRecorded && $0.category == section.category
        }) {
            return existing
        }

        let quest = Quest(
            ownerID: ownerID,
            title: item.title,
            notes: "",
            intensity: item.intensity,
            category: section.category,
            date: QuestFormat.defaultSchedule(),
            xp: item.xp
        )
        modelContext.insert(quest)
        modelContext.saveOrLog("library quest")
        return quest
    }
}

/// Fades (and slides up) the first 6 cards when the library appears, one after another.
/// Later cards appear straight away so long lists don't feel slow.
private struct QuestCardEntranceModifier: ViewModifier {
    let order: Int
    let reduceMotion: Bool
    // false until the card has appeared once.
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .opacity(order < 6 && !isVisible ? 0 : 1)
            .offset(y: order < 6 && !reduceMotion && !isVisible ? 12 : 0)
            .onAppear {
                guard order < 6, !isVisible else { return }
                let animation = reduceMotion
                    ? Animation.easeInOut(duration: 0.2)
                    : Animation.spring(response: 0.42, dampingFraction: 0.86).delay(Double(order) * 0.04)
                withAnimation(animation) { isVisible = true }
            }
    }
}

private extension View {
    func questCardEntrance(order: Int, reduceMotion: Bool) -> some View {
        modifier(QuestCardEntranceModifier(order: order, reduceMotion: reduceMotion))
    }
}

// MARK: - Preview
#Preview {
    QuestLibraryView()
        .modelContainer(MokoDatabase.preview)
}


// ==========================================================================
// MARK: - QuestLibraryArtwork
// ==========================================================================


/// Shows the quest's artwork from Supabase Storage, a bundled image, or the
/// category symbol while the picture is missing or loading.
struct QuestLibraryArtwork: View {
    let quest: LibraryQuest
    let category: QuestCategory

    var body: some View {
        if let url = quest.artworkURL {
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
                    categorySymbol
                @unknown default:
                    categorySymbol
                }
            }
        } else if let imageName = quest.imageName {
            // Optional fallback for artwork bundled in Assets.xcassets.
            Image(imageName)
                .resizable()
                .scaledToFill()
        } else {
            categorySymbol
        }
    }

    /// A soft category icon keeps the card readable when no picture exists.
    private var categorySymbol: some View {
        Image(systemName: category.symbol)
            .font(.system(size: 32, weight: .semibold))
            .foregroundStyle(QuestStyle.accent.opacity(0.45))
    }
}

// ==========================================================================
// MARK: - QuestLibraryFilterBar
// ==========================================================================


/// One chip per library type, plus "All". Picking a type tells
/// `QuestLibraryView` to replace the sideways rows with a vertical list.
struct QuestLibraryFilterBar: View {
    /// The loaded sections. One chip is made for each type Supabase returns.
    let sections: [QuestSection]
    /// The picked type. nil means "All".
    @Binding var selectedTitle: String?

    var body: some View {
        // The chips scroll sideways so every type stays reachable on small screens.
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(
                    title: "All",
                    symbol: nil,
                    category: nil,
                    isSelected: selectedTitle == nil
                ) {
                    selectedTitle = nil
                }

                // Types come from Supabase, so use the loaded sections instead of
                // a fixed list. A new type appears here without a code change.
                ForEach(sections) { section in
                    chip(
                        title: section.title,
                        symbol: section.category.symbol,
                        category: section.category,
                        isSelected: selectedTitle == section.title
                    ) {
                        selectedTitle = section.title
                    }
                }
            }
            .padding(.horizontal, MokoLayout.Space.page)
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Filter quests by type")
    }

    /// One pill. The type keeps its colour, and a selected pill gets a pale wash.
    private func chip(
        title: String,
        symbol: String?,
        category: QuestCategory?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        // Each type keeps its colour all the time, so the chips stay easy to recognise.
        let categoryColor = category.map(QuestStyle.categoryColor(for:))
        // Words and icon share one colour, so each chip reads as a single calm pill.
        let ink = categoryColor ?? (isSelected ? QuestStyle.title : QuestStyle.subtext)
        // A selected chip gets a pale wash of its colour, never a heavy block.
        let fill = isSelected
            ? (category.map(QuestStyle.categoryTint(for:)) ?? QuestStyle.chipSelectedFill)
            : Color.white
        // The border only appears when selected, in the same colour as the words.
        let border = isSelected
            ? (categoryColor?.opacity(0.45) ?? QuestStyle.chipSelectedBorder)
            : Color.clear

        return Button {
            // A short fade makes the change from rows to a list feel calm.
            withAnimation(.easeInOut(duration: 0.2)) {
                action()
            }
        } label: {
            HStack(spacing: 5) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                }

                Text(title)
                    .mokoText(MokoFont.Typeface.caption)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(fill))
            .overlay(Capsule().stroke(border, lineWidth: 1))
            // A soft glow under the selected chip ties its colour to the screen.
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

// ==========================================================================
// MARK: - QuestLibraryLargeCard
// ==========================================================================


/// A bigger library card. It uses the full screen width for a taller picture,
/// so one type reads as a comfortable vertical list.
struct QuestLibraryLargeCard: View {
    let quest: LibraryQuest
    let section: QuestSection
    /// Called when the card is tapped. The parent opens the quest briefing.
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            content
        }
        .buttonStyle(DebriefPressStyle())
        .accessibilityLabel("\(quest.title), \(quest.xp) XP")
        .accessibilityHint("Opens the quest briefing")
    }

    /// Picture, title, type label and XP, top to bottom.
    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The picture grows to the full card width and is taller than the small card.
            RoundedRectangle(cornerRadius: MokoLayout.cardRadius, style: .continuous)
                .fill(MokoColor.skyTint)
                .frame(maxWidth: .infinity)
                .frame(height: 176)
                .overlay {
                    QuestLibraryArtwork(quest: quest, category: section.category)
                }
                .clipShape(RoundedRectangle(cornerRadius: MokoLayout.cardRadius, style: .continuous))

            // Title: up to 2 lines. Brown matches the other quest titles in the app.
            Text(quest.title)
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(QuestStyle.titleBrown)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 46, alignment: .topLeading)
                .padding(.top, 8)

            // The type pill repeats the filter choice, and XP fills the bottom row.
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: section.category.symbol)
                        .font(.system(size: 11, weight: .semibold))

                    Text(section.title)
                        .mokoText(MokoFont.Typeface.caption)
                }
                .foregroundStyle(QuestStyle.categoryColor(for: section.category))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(QuestStyle.categoryTint(for: section.category)))

                Spacer(minLength: 8)

                Text("\(quest.xp) XP")
                    .mokoText(MokoFont.Typeface.slider)
                    .foregroundStyle(QuestStyle.xpColor(for: quest.xp))
            }
            .padding(.top, 10)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mokoCard()
    }
}

// ==========================================================================
// MARK: - MokoFlashScreen
// ==========================================================================


/// The flash screen that opens when the user picks a quest from the library.
/// It runs through three stages: flash → task text → done.
struct MokoFlashScreen: View {
    /// Which quest the user tapped. Its title shows as the "task name".
    let questTitle: String

    /// What stage the screen is on. Starts at .flash, then .task, then .done.
    @State private var stage: Stage = .flash

    /// True while the Moko image is showing (so it can blink on and off).
    @State private var mokoIsVisible = true

    /// The three stages, in order.
    private enum Stage {
        case flash      // Moko blinks on and off
        case task       // Task name shows for a few seconds
        case done       // Ready to start the simulation
    }

    var body: some View {
        ZStack {
            // Background from the shared theme.
            MokoColor.surface
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // MARK: Moko mascot area
                ZStack {
                    if mokoIsVisible {
                        // Moko celebrates the completed quest.
                        MokoMascot(mood: .cheer, size: MokoLayout.Size.mascotFlash)
                            .symbolEffect(.bounce, value: mokoIsVisible)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // MARK: Task text area
                if stage == .task {
                    Text(questTitle)
                        .mokoText(MokoFont.Typeface.title1)
                        .foregroundStyle(MokoColor.night)
                        .multilineTextAlignment(.center)
                        .padding(MokoLayout.Space.page)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
        }
        // `.task` runs when the screen first shows up. It drives the stages.
        .task {
            await runStages()
        }
        // When all stages are done, the parent screen starts the simulation.
        .onChange(of: stage) { old, new in
            if new == .done {
                onFinished?()
            }
        }
    }

    /// Called by the parent when the flash + task stages finish.
    var onFinished: (() -> Void)? = nil

    /// Runs the three stages one after another with pauses between them.
    private func runStages() async {
        // Stage 1: flash the Moko image on and off three times.
        for _ in 0..<3 {
            try? await Task.sleep(for: .seconds(0.35))
            mokoIsVisible.toggle()
            try? await Task.sleep(for: .seconds(0.35))
            mokoIsVisible.toggle()
        }

        // Leave the mascot visible at the end of the flash.
        mokoIsVisible = true

        // Stage 2: show the task name for a few seconds.
        withAnimation(MokoMotion.crossfade) {
            stage = .task
        }
        try? await Task.sleep(for: .seconds(4))

        // Stage 3: hide the task name and mark the screen as done.
        withAnimation(MokoMotion.crossfade) {
            stage = .done
        }
    }
}

// MARK: - Preview

#Preview {
    MokoFlashScreen(questTitle: "Talk to a friend about how you feel")
}

// ==========================================================================
// MARK: - SimulationScreen
// ==========================================================================

/// Gives the Simulate tab one low-pressure rehearsal and explains what it does.
struct SimulationTabView: View {
    var body: some View {
        // The Simulate tab is now the quest library in practice mode:
        // browse a scene, tap it, and start a voice practice with Moko.
        QuestLibraryView(startsPractice: true)
    }
}


// MARK: - Voice practice engine

/// Runs a short voice-first practice. Moko speaks out loud, then listens to
/// the user answer. Text is only a fallback, so the call feels like talking.
@MainActor
@Observable
final class PracticeCallSession {

    // What Moko is doing right now.
    enum Phase {
        case speaking   // Moko's voice is playing
        case ready      // Moko finished; waiting for the user
        case listening  // The microphone is open
        case finished   // The practice is over
    }

    // The current phase, used to switch the screen's visuals.
    private(set) var phase: Phase = .speaking
    // The line Moko is saying (or just said).
    private(set) var currentLine = ""
    // The user's last spoken line, shown as a small bubble.
    private(set) var lastUserLine = ""
    // Live microphone loudness, 0...1, for the waveform.
    private(set) var level: Double = 0
    // True while the microphone is open.
    private(set) var isRecording = false
    // True when the user denied a permission; the screen shows a Settings alert.
    var permissionDenied = false

    // Apple's voice for Moko. It speaks the practice lines out loud.
    private let synthesizer = AVSpeechSynthesizer()
    // Records and transcribes the user's voice.
    private let transcriber = AudioTranscriber()
    // The scripted lines for this practice.
    private let lines: [String]
    // How many answers the user has given.
    private var turn = 0
    // Lets us cancel the "wait for Moko to finish" pause.
    private var speechTask: Task<Void, Never>?
    // Keeps us from auto-listening after the screen is gone.
    private var isActive = true

    init(questTitle: String) {
        lines = [
            "Hey, I'm Moko. Let's practise \(questTitle). Take a breath. When you're ready, say your opening line out loud.",
            "Nice. Now picture them looking up and smiling. What could you say next?",
            "Good. Try asking one small question to keep the conversation going.",
            "That's it. One clear, kind sentence is enough. You're ready to try it for real."
        ]
    }

    /// Starts the practice by having Moko greet the user.
    func start() {
        transcriber.onAudioLevelUpdate = { [weak self] value in
            // The transcriber calls this on the main actor already.
            self?.level = value
        }
        transcriber.onTranscriptUpdate = { [weak self] text in
            // Show the live words once the user has started speaking.
            guard let self, !text.isEmpty else { return }
            self.lastUserLine = text
        }
        speak(lines[0])
    }

    /// The user tapped the microphone: start or stop listening.
    func toggleListening() async {
        if isRecording {
            await finishListening()
            return
        }
        guard await hasPermissions() else {
            permissionDenied = true
            return
        }
        await beginListening()
    }

    /// Sends a typed line when the user prefers not to speak.
    func submit(typed text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        lastUserLine = clean
        advance()
    }

    /// Stops all audio when the screen closes.
    func stop() {
        isActive = false
        speechTask?.cancel()
        speechTask = nil
        synthesizer.stopSpeaking(at: .immediate)
        transcriber.cancel()
        isRecording = false
        level = 0
    }

    // MARK: Speaking

    /// Says one line out loud, then moves on after an estimated pause.
    private func speak(_ text: String) {
        phase = .speaking
        currentLine = text
        lastUserLine = ""
        speechTask?.cancel()

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.47
        utterance.pitchMultiplier = 1.04
        utterance.postUtteranceDelay = 0.1

        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)

        // Speech has no reliable callback here, so estimate how long it takes.
        let seconds = max(2.2, Double(text.count) * 0.055)
        speechTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard let self, !Task.isCancelled, self.isActive else { return }
            await self.finishedSpeaking(text: text)
        }
    }

    /// Runs when Moko's voice should be done.
    private func finishedSpeaking(text: String) async {
        // The last line ends the practice.
        if text == lines.last {
            phase = .finished
            return
        }

        phase = .ready

        // Keep the call flowing only when the mic was allowed before.
        // First-time users tap the mic themselves so iOS can ask then.
        if permissionsAlreadyGranted {
            await beginListening()
        }
    }

    /// True when both permissions are already allowed (no system prompt).
    private var permissionsAlreadyGranted: Bool {
        AVAudioSession.sharedInstance().recordPermission == .granted
            && SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    // MARK: Listening

    private func beginListening() async {
        guard isActive, !isRecording else { return }
        do {
            lastUserLine = ""
            try await transcriber.start()
            isRecording = true
            phase = .listening
        } catch {
            Logger.audio.error("Practice mic failed: \(error.localizedDescription, privacy: .public)")
            phase = .ready
        }
    }

    private func finishListening() async {
        let text = await transcriber.stop()
        isRecording = false
        level = 0

        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            phase = .ready
            return
        }

        lastUserLine = clean
        advance()
    }

    /// Moves to Moko's next line after an answer.
    private func advance() {
        turn += 1
        if turn >= lines.count - 1 {
            speak(lines[lines.count - 1])
        } else {
            speak(lines[turn])
        }
    }

    // MARK: Permissions

    /// Asks for microphone and speech access the same way the debrief does.
    private func hasPermissions() async -> Bool {
        let micGranted: Bool
        switch AVAudioSession.sharedInstance().recordPermission {
        case .granted:
            micGranted = true
        case .undetermined:
            micGranted = await AVAudioApplication.requestRecordPermission()
        case .denied:
            micGranted = false
        @unknown default:
            micGranted = await AVAudioApplication.requestRecordPermission()
        }
        guard micGranted else { return false }

        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }
}

// MARK: - Voice practice screen

/// A voice-first practice call. Moko speaks, the user answers by voice, and
/// the exchange stays small so it feels like a short rehearsal.
struct SimulationScreen: View {
    /// Which library scene this practice belongs to.
    let questTitle: String

    // Closes the practice without changing saved data.
    @Environment(\.dismiss) private var dismiss
    // This setting keeps the mascot still when motion is reduced.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // The small engine that speaks and listens. @State keeps it alive.
    @State private var session: PracticeCallSession
    // Shows a Settings alert when a permission was denied.
    @State private var showSettingsAlert = false
    // Shows the optional typed fallback.
    @State private var showTypeField = false
    // Text typed in the fallback field.
    @State private var typed = ""
    // Puts the cursor in the fallback field when it opens.
    @FocusState private var typing: Bool

    init(questTitle: String) {
        self.questTitle = questTitle
        _session = State(initialValue: PracticeCallSession(questTitle: questTitle))
    }

    var body: some View {
        ZStack {
            background

            VStack(spacing: 0) {
                header

                Spacer(minLength: 8)

                mokoStage

                speechBubble
                    .padding(.top, 22)

                Spacer(minLength: 8)

                controls
                    .padding(.bottom, 14)
            }
            .padding(.horizontal, MokoLayout.Space.page)

            // The celebration card sits above the call once the practice ends.
            if session.phase == .finished {
                PracticeDonePopup(
                    onBack: { dismiss() },
                    onPracticeAgain: { restart() }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: session.phase)
        // `.task` runs once when the screen appears.
        .task {
            session.start()
        }
        // Free the mic and stop Moko's voice when the screen goes away.
        .onDisappear {
            session.stop()
        }
        // A soft tap for each new exchange and a success thump at the end.
        .sensoryFeedback(.impact(weight: .light), trigger: session.lastUserLine)
        .sensoryFeedback(.success, trigger: session.phase == .finished)
        .alert("Microphone & Speech Access Needed", isPresented: $showSettingsAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("To practise by voice, allow Microphone and Speech Recognition in Settings. You can also type instead.")
        }
        // Watch for a denied permission coming back from the engine.
        .onChange(of: session.permissionDenied) { _, denied in
            if denied {
                showSettingsAlert = true
                session.permissionDenied = false
            }
        }
    }

    // MARK: Background

    /// A calm sky wash with a warm glow behind Moko.
    private var background: some View {
        ZStack {
            MokoColor.skyTint.ignoresSafeArea()

            RadialGradient(
                colors: [MokoColor.sunshineTint.opacity(0.85), MokoColor.skyTint.opacity(0)],
                center: .center,
                startRadius: 20,
                endRadius: 340
            )
            .ignoresSafeArea()

            Circle()
                .fill(MokoColor.surface.opacity(0.55))
                .frame(width: 330, height: 330)
                .blur(radius: 30)
                .offset(y: -40)
                .accessibilityHidden(true)
        }
    }

    // MARK: Header

    /// A round back button, a small label and the scene title.
    private var header: some View {
        HStack(spacing: 12) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 44, height: 44)
                    .background(MokoColor.surface, in: Circle())
            }
            .buttonStyle(MokoPressStyle())
            .accessibilityLabel("Close practice")

            VStack(alignment: .leading, spacing: 2) {
                Text("VOICE PRACTICE")
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.nightMuted)
                    .tracking(1.2)
                Text(questTitle)
                    .mokoText(MokoFont.Typeface.cardTitle)
                    .foregroundStyle(MokoColor.night)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            // A small live indicator so the user knows the call is on.
            Circle()
                .fill(session.phase == .finished ? MokoColor.nightMuted : MokoColor.tangerine)
                .frame(width: 9, height: 9)
                .opacity(session.phase == .speaking || session.isRecording ? 1 : 0.45)
                .accessibilityHidden(true)
        }
        .padding(.top, 10)
    }

    // MARK: Moko

    /// Moko floats in a soft ring and blinks while the call runs.
    private var mokoStage: some View {
        ZStack {
            // Slow rings make the call feel alive without being busy.
            if !reduceMotion && session.phase != .finished {
                PracticePulseRing(color: MokoColor.tangerine.opacity(0.18))
                    .frame(width: 250, height: 250)
                PracticePulseRing(color: MokoColor.tangerine.opacity(0.12), delay: 1.1)
                    .frame(width: 250, height: 250)
            }

            Circle()
                .fill(MokoColor.surface)
                .frame(width: 230, height: 230)
                .shadow(color: MokoColor.night.opacity(0.08), radius: 24, y: 12)

            // The mascot uses the listening pose and blinks on its own.
            BlinkingMoko(
                mood: session.phase == .speaking ? .cheer : .listening,
                size: 210
            )
            .accessibilityLabel(session.phase == .speaking ? "Moko is talking" : "Moko is listening")
        }
        .frame(height: 250)
    }

    // MARK: Speech

    /// Moko's line sits in a soft bubble, with the user's answer below it.
    private var speechBubble: some View {
        VStack(spacing: 12) {
            Text(session.currentLine)
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.vertical, 18)
                .frame(maxWidth: .infinity)
                .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: MokoColor.night.opacity(0.06), radius: 16, y: 8)
                .contentTransition(.opacity)

            if !session.lastUserLine.isEmpty {
                HStack {
                    Spacer(minLength: 24)
                    Text(session.lastUserLine)
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.night)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(MokoColor.sunshineTint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(minHeight: 130, alignment: .top)
    }

    // MARK: Controls

    /// The waveform, mic button and quiet typed fallback.
    private var controls: some View {
        VStack(spacing: 14) {
            if session.phase != .finished {
                PracticeWaveform(level: session.level, active: session.isRecording)
                    .frame(height: 34)
                    .accessibilityHidden(true)
            }

            Button {
                Task { await session.toggleListening() }
            } label: {
                ZStack {
                    if session.isRecording && !reduceMotion {
                        Circle()
                            .stroke(MokoColor.tangerine.opacity(0.35), lineWidth: 3)
                            .frame(width: 106, height: 106)
                            .scaleEffect(1.12)
                            .opacity(0.6)
                    }

                    Circle()
                        .fill(MokoColor.tangerine)
                        .frame(width: 84, height: 84)
                        .shadow(color: MokoColor.tangerine.opacity(0.35), radius: 16, y: 8)

                    Image(systemName: session.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(MokoColor.night)
                }
            }
            .buttonStyle(MokoPressStyle())
            .disabled(session.phase == .speaking || session.phase == .finished)
            .opacity(session.phase == .speaking ? 0.5 : 1)
            .accessibilityLabel(session.isRecording ? "Stop speaking" : "Start speaking")
            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: session.isRecording)

            Text(controlCaption)
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.nightMuted)
                .multilineTextAlignment(.center)
                .animation(.easeInOut, value: session.phase)

            if session.phase != .finished {
                Button {
                    showTypeField.toggle()
                    typing = showTypeField
                } label: {
                    Text(showTypeField ? "Hide keyboard" : "Type instead")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.night)
                        .underline()
                }
                .buttonStyle(.plain)
            }

            if showTypeField && session.phase != .finished {
                HStack(spacing: 10) {
                    TextField("Type your line", text: $typed)
                        .mokoText(MokoFont.Typeface.body)
                        .foregroundStyle(MokoColor.night)
                        .focused($typing)
                        .submitLabel(.send)
                        .onSubmit(sendTyped)

                    Button(action: sendTyped) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(MokoColor.night)
                            .frame(width: 40, height: 40)
                            .background(MokoColor.tangerine, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 16)
                .frame(height: 54)
                .background(MokoColor.surface, in: Capsule())
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var controlCaption: String {
        switch session.phase {
        case .speaking:
            "Moko is talking…"
        case .ready:
            "Tap the mic when you're ready"
        case .listening:
            "Listening… tap to finish"
        case .finished:
            "Practice complete"
        }
    }

    private func sendTyped() {
        let clean = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        typed = ""
        typing = false
        showTypeField = false
        session.submit(typed: clean)
    }

    private func restart() {
        session.stop()
        session = PracticeCallSession(questTitle: questTitle)
        // Start again on the next run loop so the new engine is ready.
        Task { @MainActor in
            session.start()
        }
    }
}

// MARK: - Blinking mascot

/// Moko's listening artwork with two soft eyelids that blink every few seconds.
private struct BlinkingMoko: View {
    let mood: MokoMood
    let size: CGFloat

    // Respect the phone's Reduce Motion setting.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Tracks whether the eyes are closed right now.
    @State private var isBlinking = false

    // The listening art is tall (203 × 407), so it is centred in a square frame.
    private let artAspect: CGFloat = 203.0 / 407.0
    // Eye centres as a fraction of the artwork.
    private let eyeY: CGFloat = 0.285
    private let leftEyeX: CGFloat = 0.30
    private let rightEyeX: CGFloat = 0.70

    var body: some View {
        ZStack {
            MokoMascot(mood: mood, size: size)

            // Only the open-eyed pose needs an extra blink layer.
            if mood == .listening && !reduceMotion {
                eyelid(atImageX: leftEyeX)
                eyelid(atImageX: rightEyeX)
            }
        }
        .frame(width: size, height: size)
        // `.task` repeats a gentle random blink while the view is on screen.
        .task(id: mood) {
            guard mood == .listening && !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 3.2...6.2)))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.08)) { isBlinking = true }
                try? await Task.sleep(for: .milliseconds(120))
                withAnimation(.easeInOut(duration: 0.10)) { isBlinking = false }
            }
        }
    }

    /// One fur-coloured lid with a thin closed-eye line.
    private func eyelid(atImageX imageX: CGFloat) -> some View {
        let artWidth = size * artAspect
        let x = (size - artWidth) / 2 + imageX * artWidth
        let y = eyeY * size

        return ZStack {
            Capsule()
                .fill(Color(red: 245 / 255, green: 190 / 255, blue: 158 / 255))
                .frame(width: size * 0.075, height: size * 0.048)

            Capsule()
                .fill(Color(red: 0.28, green: 0.17, blue: 0.12))
                .frame(width: size * 0.055, height: size * 0.008)
                .offset(y: size * 0.004)
        }
        .position(x: x, y: y)
        .opacity(isBlinking ? 1 : 0)
    }
}

// MARK: - Motion helpers

/// One slow expanding ring behind Moko. It restarts forever.
private struct PracticePulseRing: View {
    let color: Color
    var delay: Double = 0

    @State private var grows = false

    var body: some View {
        Circle()
            .stroke(color, lineWidth: 2)
            .scaleEffect(grows ? 1.18 : 0.92)
            .opacity(grows ? 0 : 1)
            .animation(
                .easeOut(duration: 2.6).repeatForever(autoreverses: false).delay(delay),
                value: grows
            )
            .onAppear { grows = true }
    }
}

/// Nine little bars that jump with the user's voice.
private struct PracticeWaveform: View {
    let level: Double
    let active: Bool

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<9, id: \.self) { index in
                Capsule()
                    .fill(MokoColor.tangerine.opacity(active ? 0.9 : 0.25))
                    .frame(width: 5, height: height(for: index))
            }
        }
        .animation(.easeInOut(duration: 0.18), value: level)
    }

    private func height(for index: Int) -> CGFloat {
        // The middle bars react most, like a real voice meter.
        let centre = 4.0
        let distance = abs(Double(index) - centre) / centre
        let shape = 1 - distance * 0.55
        let base = 6.0
        let lift = active ? max(0.08, level) * 26 : 4
        return CGFloat(base + lift * shape)
    }
}

// MARK: - Done popup

/// A calm end card with a chance to practise once more.
private struct PracticeDonePopup: View {
    let onBack: () -> Void
    let onPracticeAgain: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            MokoMascot(mood: .cheer, size: 140)
                .accessibilityHidden(true)

            Text("A little more ready")
                .mokoText(MokoFont.Typeface.title1)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)

            Text("You said it out loud. That counts. Try one small version in real life when it feels right.")
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(MokoColor.nightMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            MokoPrimaryButton(title: "Back to practice", action: onBack)

            Button("Practise again", action: onPracticeAgain)
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)
        }
        .padding(26)
        .frame(maxWidth: .infinity)
        .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .shadow(color: MokoColor.night.opacity(0.12), radius: 30, y: 16)
        .padding(.horizontal, MokoLayout.Space.page)
    }
}

// MARK: - Preview

#Preview {
    SimulationScreen(questTitle: "Talk to a friend about how you feel")
}
