//
//  QuestCardSkeleton.swift
//  Moko
//
//  Skeleton loading shapes for the quest card while the briefing is written.
//  They copy the real card layout: text bars for the description and three
//  option cards for the ways to do it.
//

import SwiftUI

/// Pulsing grey bars that stand in for the description text.
struct QuestSkeletonLines: View {
    // Stops the pulse when the phone asks for less motion.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Flips on and off to make the bars gently fade.
    @State private var isDim = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            bar(width: nil)
            bar(width: nil)
            bar(width: 150)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(isDim ? 0.55 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isDim)
        .onAppear { isDim = true }
        .accessibilityHidden(true)
    }

    // One rounded placeholder bar; nil width fills the line.
    @ViewBuilder
    private func bar(width: CGFloat?) -> some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(MokoColor.night.opacity(0.10))
            .frame(width: width, height: 13)
    }
}

/// A pulsing placeholder that copies one "way to do it" option row.
struct QuestOptionSkeletonRow: View {
    // Stops the pulse when the phone asks for less motion.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Flips on and off to make the row gently fade.
    @State private var isDim = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Circle()
                    .fill(MokoColor.night.opacity(0.10))
                    .frame(width: 36, height: 36)
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(MokoColor.night.opacity(0.10))
                    .frame(width: 110, height: 13)
            }
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(MokoColor.night.opacity(0.08))
                    .frame(width: 70, height: 28)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(MokoColor.night.opacity(0.08))
                    .frame(width: 86, height: 28)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(MokoColor.surface)
        )
        .opacity(isDim ? 0.55 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isDim)
        .onAppear { isDim = true }
        .accessibilityHidden(true)
    }
}

/// Three option placeholders, shown while the ways to do the quest load.
struct QuestOptionSkeletonList: View {
    var body: some View {
        VStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { _ in
                QuestOptionSkeletonRow()
            }
        }
    }
}

/// Pulsing placeholder rows shown while the five tips are written.
struct QuestSuggestionSkeletonList: View {
    // Stops the pulse when the phone asks for less motion.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Flips on and off to make the rows gently fade.
    @State private var isDim = false

    var body: some View {
        VStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(alignment: .top, spacing: 12) {
                    Circle()
                        .fill(MokoColor.night.opacity(0.10))
                        .frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(MokoColor.night.opacity(0.10))
                            .frame(width: 80, height: 12)
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(MokoColor.night.opacity(0.08))
                            .frame(height: 13)
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(MokoColor.night.opacity(0.08))
                            .frame(width: 140, height: 13)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(MokoColor.surface)
                )
            }
        }
        .opacity(isDim ? 0.55 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isDim)
        .onAppear { isDim = true }
        .accessibilityHidden(true)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 20) {
        QuestSkeletonLines()
        QuestOptionSkeletonList()
        QuestSuggestionSkeletonList()
    }
    .padding()
    .background(MokoColor.skyTint)
}
