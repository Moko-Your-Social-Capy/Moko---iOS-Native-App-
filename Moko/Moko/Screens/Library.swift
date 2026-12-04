//
//  Library.swift
//  Moko
//
//  The quest library: browsing saved quests, filtering them, and running the
//  guided simulation. Merged from the former Features/QuestLibrary files.
//

import Foundation
import Lottie
import OSLog
import SwiftData
import SwiftUI
import UIKit


// ==========================================================================
// MARK: - QuestLibraryView
// ==========================================================================


struct QuestLibraryView: View {
    // MARK: - Properties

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
                            .mokoText(MokoScreenTheme.Typeface.body)
                            .foregroundStyle(MokoScreenTheme.Colors.textBody)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 22) {
                            headerSection

                            searchBar
                                .padding(.horizontal, MokoScreenTheme.Space.page)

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
            .tint(MokoScreenTheme.Colors.dataVioletDeep)
            .toolbar(.hidden, for: .navigationBar)
            // Pushes the briefing whenever `openedQuest` is set.
            .navigationDestination(item: $openedQuest) { quest in
                QuestDetailScreen(quest: quest, libraryArtworkURL: libraryArtworkURL)
            }
        }
    }

    // MARK: - Header


    /// Search field below the title and above the quest results.
    private var searchBar: some View {
        ZStack {
            Capsule()
                .fill(MokoScreenTheme.Colors.surfaceWhite)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                    .accessibilityHidden(true)

                TextField(
                    "",
                    text: $searchText,
                    prompt: Text("Search quests")
                        .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                )
                .font(.body)
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                .tint(MokoScreenTheme.Colors.ctaAccent)
                .submitLabel(.search)
                .accessibilityLabel("Search quests")

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
        }
        .frame(height: 48)
        .overlay {
            Capsule().stroke(MokoScreenTheme.Colors.borderSubtle, lineWidth: 1)
        }
    }

    private var headerSection: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Quest Library")
                .mokoText(MokoScreenTheme.Typeface.title1)
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)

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
        .padding(.horizontal, MokoScreenTheme.Space.page)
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
                .mokoText(MokoScreenTheme.Typeface.caption)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 6)

            Button("Retry") {
                Task { await store.load() }
            }
            .mokoText(MokoScreenTheme.Typeface.caption)
            .foregroundStyle(QuestStyle.accent)
        }
        .foregroundStyle(QuestStyle.title)
        .padding(14)
        .mokoCard(fill: MokoScreenTheme.Colors.surfaceLavender, radius: MokoScreenTheme.Radius.inner, lift: false)
        .padding(.horizontal, MokoScreenTheme.Space.page)
    }

    // MARK: - Section View

    /// One category: a heading and a sideways-scrolling row of cards.
    @ViewBuilder
    private func sectionView(for section: QuestSection, sectionIndex: Int) -> some View {
        // How many cards come before this row. Used to stagger the first cards' entrance.
        let firstCardIndex = filteredSections.prefix(sectionIndex).reduce(0) { $0 + $1.quests.count }

        VStack(alignment: .leading, spacing: 14) {
            Text(section.title)
                .mokoText(MokoScreenTheme.Typeface.title2)
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                .padding(.leading, MokoScreenTheme.Space.page)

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
            .contentMargins(.horizontal, MokoScreenTheme.Space.page, for: .scrollContent)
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
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(QuestStyle.subtext)

                Spacer(minLength: 8)

                Text(questCountText)
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(QuestStyle.subtext)
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)

            // The big cards stack vertically and use the full screen width.
            LazyVStack(spacing: 16) {
                ForEach(Array(section.quests.enumerated()), id: \.element.id) { questIndex, quest in
                    QuestLibraryLargeCard(quest: quest, section: section) {
                        open(quest, in: section)
                    }
                    .questCardEntrance(order: firstCardIndex + questIndex, reduceMotion: reduceMotion)
                }
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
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
            RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.inner, style: .continuous)
                .fill(quest.tint)
                .frame(width: cardWidth - 24, height: 106)
                .overlay {
                    QuestLibraryArtwork(quest: quest, category: section.category)
                }
                .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.inner, style: .continuous))

            // 2. Title: up to 2 lines. Brown color matches brand quest titles.
            Text(quest.title)
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(QuestStyle.titleBrown)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 39, alignment: .topLeading)
                .padding(.top, 5)

            // 3. Pushes the XP label to the bottom of the card.
            Spacer(minLength: 0)

            // 4. XP label with distinct, high-visibility color per XP tier.
            Text("\(quest.xp) XP")
                .mokoText(MokoScreenTheme.Typeface.slider)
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
        } else if let imageName = quest.imageName, UIImage(named: imageName) != nil {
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
            .padding(.horizontal, MokoScreenTheme.Space.page)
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
                    .mokoText(MokoScreenTheme.Typeface.caption)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(fill))
            .overlay(Capsule().stroke(border, lineWidth: 1))
            // A soft glow under the selected chip ties its colour to the screen.
            .shadow(color: isSelected ? (categoryColor ?? Color.clear).opacity(0.22) : Color.clear,
                    radius: 6, y: 3)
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
            RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.inner, style: .continuous)
                .fill(quest.tint)
                .frame(maxWidth: .infinity)
                .frame(height: 176)
                .overlay {
                    QuestLibraryArtwork(quest: quest, category: section.category)
                }
                .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.inner, style: .continuous))

            // Title: up to 2 lines. Brown matches the other quest titles in the app.
            Text(quest.title)
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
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
                        .mokoText(MokoScreenTheme.Typeface.caption)
                }
                .foregroundStyle(QuestStyle.categoryColor(for: section.category))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(QuestStyle.categoryTint(for: section.category)))

                Spacer(minLength: 8)

                Text("\(quest.xp) XP")
                    .mokoText(MokoScreenTheme.Typeface.slider)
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
            MokoScreenTheme.Colors.canvasTop
                .ignoresSafeArea()

            VStack(spacing: 0) {
                // MARK: Moko mascot area
                ZStack {
                    if mokoIsVisible {
                        // The mascot picture from Assets.xcassets.
                        Image("MokoMascot")
                            .resizable()
                            .scaledToFit()
                            .frame(width: MokoScreenTheme.Size.mascotFlash,
                                   height: MokoScreenTheme.Size.mascotFlash)
                            .symbolEffect(.bounce, value: mokoIsVisible)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // MARK: Task text area
                if stage == .task {
                    Text(questTitle)
                        .mokoText(MokoScreenTheme.Typeface.title1)
                        .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                        .multilineTextAlignment(.center)
                        .padding(MokoScreenTheme.Space.page)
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
        withAnimation(MokoScreenTheme.Motion.crossfade) {
            stage = .task
        }
        try? await Task.sleep(for: .seconds(4))

        // Stage 3: hide the task name and mark the screen as done.
        withAnimation(MokoScreenTheme.Motion.crossfade) {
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


/// The main simulation screen. It runs a short video-call-style conversation
/// with Moko, then shows a "conversation done" popup and a deep-dive choice.
struct SimulationScreen: View {
    /// Which quest this simulation belongs to (its title, for the debrief link).
    let questTitle: String

    // Closes practice without changing the saved quest.
    @Environment(\.dismiss) private var dismiss

    /// Which stage the screen is on.
    @State private var stage: Stage = .talking

    /// Which line of the conversation is showing right now.
    @State private var currentLine = 0

    /// True when the "conversation done" popup is showing.
    @State private var showDonePopup = false

    /// The lines Moko "says" during the call, in order.
    private var lines: [String] {
        [
            "Picture this moment: \(questTitle). Take your time to imagine where you are.",
            "Try your opening sentence out loud, or quietly in your head. Nothing is recorded.",
            "Imagine the other person responds. What could you ask to understand them better?",
            "Try one clear, kind sentence that moves toward your goal.",
            "Choose one small step to try in the real moment. You can practice again whenever you like.",
        ]
    }

    /// The stages of the simulation.
    private enum Stage {
        case talking   // The video-call conversation is running
        case done      // The conversation is finished
    }

    var body: some View {
        ZStack {
            MokoBackdrop()

            ScrollView {
              VStack(spacing: 0) {
                // MARK: Video-call style header
                HStack {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                    Text("Guided rehearsal")
                        .mokoText(MokoScreenTheme.Typeface.section)
                        .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                    Spacer()
                    Image(systemName: "person.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(MokoScreenTheme.Colors.textMuted)
                }
                .padding(MokoScreenTheme.Space.page)

                // MARK: Moko mascot (the "video" person)
                ZStack {
                    RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.card)
                        .fill(MokoScreenTheme.Colors.surfaceWhite)
                        .frame(height: 320)
                    MokoMascot(mood: .waving, size: MokoScreenTheme.Size.mascotFlash)
                }
                .padding(.horizontal, MokoScreenTheme.Space.page)

                Text("Step \(currentLine + 1) of \(lines.count) · At your pace")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top)

                // MARK: Conversation line
                if stage == .talking {
                    Text(lines[currentLine])
                        .mokoText(MokoScreenTheme.Typeface.title2)
                        .foregroundStyle(MokoScreenTheme.Colors.textBody)
                        .multilineTextAlignment(.center)
                        .padding(MokoScreenTheme.Space.page)
                        .contentTransition(.opacity)
                }

                Spacer(minLength: 0)

                // MARK: Continue button
                Button {
                    nextLine()
                } label: {
                    Text(stage == .talking && currentLine == lines.count - 1
                         ? "Finish practice" : "Next")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(MokoScreenTheme.Colors.forest)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.pill))
                }
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.bottom, MokoScreenTheme.Space.s7)
                .disabled(stage == .done)
              }
            }
            .accessibilityHidden(showDonePopup)
            .allowsHitTesting(!showDonePopup)

            // MARK: "Conversation done" popup
            if showDonePopup {
                ConversationDonePopup(
                    onReviewQuest: { dismiss() },
                    onPracticeAgain: {
                        currentLine = 0
                        stage = .talking
                        showDonePopup = false
                    }
                )
                .transition(.opacity)
            }
        }
    }

    /// Moves to the next conversation line. When the last line ends, shows
    /// the "conversation done" popup.
    private func nextLine() {
        guard stage == .talking else { return }
        if currentLine < lines.count - 1 {
            currentLine += 1
        } else {
            stage = .done
            showDonePopup = true
        }
    }

}

/// The popup that appears when the conversation ends.
private struct ConversationDonePopup: View {
    let onReviewQuest: () -> Void
    let onPracticeAgain: () -> Void

    var body: some View {
        ZStack {
            // Dim the screen behind the popup.
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .transition(.opacity)

            VStack(spacing: MokoScreenTheme.Space.s4) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 50, weight: .medium))
                    .foregroundStyle(MokoScreenTheme.Colors.forest)

                Text("A little more ready")
                    .mokoText(MokoScreenTheme.Typeface.title1)
                    .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                    .multilineTextAlignment(.center)

                Text("Practice is complete. Return to your quest and try it in real life. Debrief afterward to reflect on what actually happened.")
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, MokoScreenTheme.Space.page)

                VStack(spacing: MokoScreenTheme.Space.s3) {
                    Button("Back to quest") {
                        onReviewQuest()
                    }
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(MokoScreenTheme.Colors.forest)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.pill))

                    Button("Practice again") {
                        onPracticeAgain()
                    }
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(MokoScreenTheme.Colors.surfaceLavender)
                    .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                    .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.pill))
                }
                .padding(.horizontal, MokoScreenTheme.Space.page)
            }
            .padding(MokoScreenTheme.Space.s6)
            .background(MokoScreenTheme.Colors.surfaceWhite)
            .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.card))
            .shadow(color: MokoScreenTheme.Elevation.ambientColor,
                    radius: MokoScreenTheme.Elevation.ambientRadius,
                    x: 0, y: MokoScreenTheme.Elevation.ambientOffset)
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }
}

// MARK: - Preview

#Preview {
    SimulationScreen(questTitle: "Talk to a friend about how you feel")
}
