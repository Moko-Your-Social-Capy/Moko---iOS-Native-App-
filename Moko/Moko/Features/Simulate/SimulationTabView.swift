//
//  SimulationTabView.swift
//  Moko
//
//  The Simulate tab: browse all 11 illustrated capybara situations by setting,
//  preview each scene artwork, and tap any card to launch the full-screen practice.
//

import SwiftUI

struct SimulationTabView: View {
    // Search string typed by the user.
    @State private var searchText = ""
    // Currently chosen setting filter; nil shows all 11 situations.
    @State private var selectedGroup: SimulationGroup?
    // Setting this pushes the full-screen illustrated situation view.
    @State private var activeSituation: SimulationSituation?

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private var filteredSituations: [SimulationSituation] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return SimulationSituation.all.filter { item in
            let matchesGroup = selectedGroup == nil || item.group == selectedGroup
            let matchesQuery = query.isEmpty
                || item.locationTitle.localizedCaseInsensitiveContains(query)
                || item.questTitle.localizedCaseInsensitiveContains(query)
                || item.speakerRole.localizedCaseInsensitiveContains(query)
            return matchesGroup && matchesQuery
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                MokoColor.skyTint
                    .ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        headerSection
                        searchBar
                        filterChips

                        if filteredSituations.isEmpty {
                            ContentUnavailableView.search(text: searchText)
                                .padding(.top, 36)
                        } else {
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(filteredSituations) { situation in
                                    situationCard(situation)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, MokoLayout.Space.page)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            // Prepare every scene's first line and audio in the background.
            .task {
                await SimulationPrewarm.prewarmAll(situations: SimulationSituation.all)
            }
            // Pushes the full-screen illustrated practice scene when a card is tapped.
            .navigationDestination(item: $activeSituation) { situation in
                SimulationSceneView(situation: situation)
            }
        }
    }

    // MARK: - Header & Search

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Simulate")
                .mokoText(MokoFont.Typeface.title1)
                .foregroundStyle(MokoColor.night)

            Text("Pick a calm everyday scene to rehearse out loud.")
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.nightMuted)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(MokoColor.nightMuted.opacity(0.75))

            TextField(
                "",
                text: $searchText,
                prompt: Text("Search scenes or places")
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
            )
            .font(.body)
            .foregroundStyle(MokoColor.night)
            .tint(SimArtPalette.sageDark)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MokoColor.nightMuted.opacity(0.7))
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, searchText.isEmpty ? 14 : 6)
        .frame(height: 48)
        .background(MokoColor.surface, in: Capsule())
        .overlay(Capsule().stroke(SimArtPalette.sageSoft.opacity(0.45), lineWidth: 1))
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterPill(title: "All", symbol: nil, isSelected: selectedGroup == nil) {
                    selectedGroup = nil
                }

                ForEach(SimulationGroup.allCases) { group in
                    filterPill(title: group.rawValue, symbol: group.symbol, isSelected: selectedGroup == group) {
                        selectedGroup = group
                    }
                }
            }
            .padding(.horizontal, MokoLayout.Space.page)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -MokoLayout.Space.page)
    }

    private func filterPill(title: String, symbol: String?, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(MokoMotion.crossfade) {
                action()
            }
        } label: {
            HStack(spacing: 6) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .mokoText(MokoFont.Typeface.caption)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? .white : MokoColor.night)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(isSelected ? SimArtPalette.sageDark : MokoColor.surface, in: Capsule())
            .overlay(Capsule().stroke(SimArtPalette.sageSoft.opacity(isSelected ? 0 : 0.4), lineWidth: 1))
            .contentShape(Capsule())
        }
        .fixedSize(horizontal: true, vertical: false)
        .buttonStyle(MokoPressStyle())
    }

    // MARK: - Situation Card

    private func situationCard(_ situation: SimulationSituation) -> some View {
        Button {
            activeSituation = situation
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    SimulationSceneArt(kind: situation.kind, mood: situation.mood, isAnimated: false)
                        .frame(height: 126)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Text(situation.difficultyLabel)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(situation.badgeInk)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(situation.badgeFill, in: Capsule())
                        .padding(8)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(situation.locationTitle)
                        .mokoText(MokoFont.Typeface.cardTitle)
                        .foregroundStyle(MokoColor.night)
                        .lineLimit(1)

                    Text(situation.questTitle)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(MokoColor.nightMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 4)

                    HStack(spacing: 6) {
                        Text(situation.speakerRole)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(SimArtPalette.sageDark)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 4)
                        Label(situation.durationLabel, systemImage: "clock")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MokoColor.nightMuted)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(12)
                .frame(minHeight: 96, alignment: .topLeading)
            }
            .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: MokoColor.night.opacity(0.05), radius: 8, y: 3)
        }
        .buttonStyle(MokoPressStyle())
        .accessibilityLabel("\(situation.locationTitle): \(situation.questTitle)")
    }
}

#Preview {
    SimulationTabView()
}
