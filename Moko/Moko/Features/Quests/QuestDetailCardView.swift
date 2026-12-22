//
//  QuestDetailCardView.swift
//  Moko
//
//  The quest detail card, like the reference: a big photo hero with badges,
//  the title, small chips, a description, and tappable ways to do the quest.
//  Each way has a symbol and cue words only, never a full sentence.
//

import SwiftUI

/// The quest card shown on the detail screen before the debrief starts.
struct QuestDetailCardView: View {
    let quest: Quest
    // nil while the briefing is still loading.
    let brief: QuestBrief?
    // The library artwork when the quest came from the library.
    let artworkURL: URL?
    // The five suggestions for this quest, from the suggestion bank.
    var suggestions: [QuestSuggestionItem] = []
    // True while the suggestions are still being written.
    var isLoadingSuggestions: Bool = false
    // True after the user taps "How to do it" to show the tip cards.
    @State private var showsTips = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            hero

            Text(quest.title)
                .mokoText(MokoFont.Typeface.title1)
                .foregroundStyle(MokoColor.night)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 18)

            chips
                .padding(.top, 14)

            descriptionSection
            howToDoItSection
        }
    }

    // MARK: Hero

    /// The photo with three overlaid badges: category top right, who bottom left, XP bottom right.
    private var hero: some View {
        heroImage
            .frame(maxWidth: .infinity)
            .frame(height: 250)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(alignment: .topTrailing) { categoryBadge.padding(14) }
            .overlay(alignment: .bottomLeading) { whoPill.padding(14) }
            .overlay(alignment: .bottomTrailing) { xpBadge.padding(14) }
    }

    /// Library artwork when there is one, else the category photo, over a soft gradient.
    @ViewBuilder
    private var heroImage: some View {
        ZStack {
            LinearGradient(
                colors: [MokoColor.skyTint, Color(hex: 0xD6E9FF)],
                startPoint: .top,
                endPoint: .bottom
            )
            if let artworkURL {
                // AsyncImage downloads the picture; `phase` tells us loading, done or failed.
                AsyncImage(url: artworkURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .empty:
                        MokoInlineLoader(size: 32)
                    case .failure:
                        categoryPhoto
                    @unknown default:
                        categoryPhoto
                    }
                }
            } else {
                categoryPhoto
            }
        }
    }

    /// The photo bundled for each quest category.
    private var categoryPhoto: some View {
        Image(quest.category.bannerImageName)
            .resizable()
            .scaledToFill()
    }

    /// White circle with the category symbol, like the home icon in the reference.
    private var categoryBadge: some View {
        Image(systemName: quest.category.symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(MokoColor.night)
            .frame(width: 44, height: 44)
            .background(Circle().fill(.white))
            .accessibilityHidden(true)
    }

    /// White pill with who is in the scene, like the address pill in the reference.
    private var whoPill: some View {
        Text(brief?.who ?? quest.category.rawValue)
            .mokoText(MokoFont.Typeface.caption)
            .foregroundStyle(MokoColor.night)
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(Capsule().fill(.white))
    }

    /// Yellow pill with the XP the quest gives.
    private var xpBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 11, weight: .bold))
            Text("\(quest.awardedXP) XP")
                .mokoText(MokoFont.Typeface.caption)
        }
        .foregroundStyle(MokoColor.night)
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(Capsule().fill(MokoColor.sunshine))
    }

    // MARK: Chips

    /// Small wrapped chips: category and intensity.
    private var chips: some View {
        ChipFlowLayout {
            chip(icon: quest.category.symbol, text: quest.category.rawValue)
            chip(icon: nil, text: quest.intensity.rawValue)
        }
    }

    /// One light pill with an optional small symbol.
    private func chip(icon: String?, text: String) -> some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .mokoText(MokoFont.Typeface.caption)
        }
        .foregroundStyle(MokoColor.night)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(Capsule().fill(MokoColor.skyTint.opacity(0.8)))
    }

    // MARK: Description

    /// What the scene is: a heading and the short briefing text.
    private var descriptionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Description")
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(MokoColor.night)
            if let scene = brief?.scene {
                Text(scene)
                    .mokoText(MokoFont.Typeface.body)
                    .foregroundStyle(MokoColor.nightMuted)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                QuestSkeletonLines()
            }
        }
        .padding(.top, 24)
    }

    // MARK: How to do it

    /// A button that opens the five tip cards as a lined-up row.
    private var howToDoItSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            QuestTipsButton(isExpanded: showsTips) {
                withAnimation(.easeInOut(duration: 0.25)) {
                    showsTips.toggle()
                }
            }

            if showsTips {
                QuestTipsRow(suggestions: suggestions, isLoading: isLoadingSuggestions)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.top, 20)
    }
}

// MARK: - Chip flow

/// Lays chips out left to right, and wraps to a new line when space runs out.
private struct ChipFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }

    func makeCache(subviews: Subviews) {}
}
