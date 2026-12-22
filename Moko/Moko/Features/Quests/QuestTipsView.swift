//
//  QuestTipsView.swift
//  Moko
//
//  The "How to do it" button and its lined-up tip cards.
//  Shared by the quest detail card and the Overview mission card.
//  The cards stay hidden until the button is tapped.
//

import SwiftUI

/// The pill button that opens or closes the tip cards.
struct QuestTipsButton: View {
    let isExpanded: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(MokoColor.sunshine))

                Text("How to do it")
                    .mokoText(MokoFont.Typeface.caption)
                    .fontWeight(.bold)
                    .foregroundStyle(MokoColor.night)

                Spacer(minLength: 4)

                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(MokoColor.nightMuted)
            }
            .padding(.leading, 6)
            .padding(.trailing, 12)
            .frame(height: 42)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Capsule().fill(MokoColor.surface))
            .overlay(Capsule().strokeBorder(MokoColor.night.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(MokoPressStyle())
        .accessibilityLabel("How to do it")
        .accessibilityValue(isExpanded ? "Shown" : "Hidden")
        .accessibilityHint(isExpanded ? "Hides the tips" : "Shows the tips")
    }
}

/// One small lined-up tip card: symbol, kind name and the suggestion text.
struct QuestTipCard: View {
    let item: QuestSuggestionItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: item.kind.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(MokoColor.night)
                .frame(width: 36, height: 36)
                .background(Circle().fill(MokoColor.sunshine))

            Text(item.kind.title)
                .mokoText(MokoFont.Typeface.caption)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)
                .lineLimit(1)

            Text(item.text)
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.nightMuted)
                .lineSpacing(2)
                .lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(width: 164, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(MokoColor.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(MokoColor.night.opacity(0.08), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}

/// A sideways row of tip cards, with small placeholder cards while they load.
struct QuestTipsRow: View {
    let suggestions: [QuestSuggestionItem]
    var isLoading: Bool = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                if !suggestions.isEmpty {
                    ForEach(suggestions) { item in
                        QuestTipCard(item: item)
                    }
                } else if isLoading {
                    ForEach(0..<3, id: \.self) { _ in
                        QuestTipSkeletonCard()
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
    }
}

/// One pulsing placeholder card, same size as a real tip card.
private struct QuestTipSkeletonCard: View {
    // Stops the pulse when the phone asks for less motion.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Flips on and off to make the card gently fade.
    @State private var isDim = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Circle()
                .fill(MokoColor.night.opacity(0.10))
                .frame(width: 36, height: 36)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(MokoColor.night.opacity(0.10))
                .frame(width: 70, height: 12)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(MokoColor.night.opacity(0.08))
                .frame(height: 12)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(MokoColor.night.opacity(0.08))
                .frame(width: 110, height: 12)
        }
        .padding(12)
        .frame(width: 164, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(MokoColor.surface)
        )
        .opacity(isDim ? 0.55 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isDim)
        .onAppear { isDim = true }
        .accessibilityHidden(true)
    }
}
