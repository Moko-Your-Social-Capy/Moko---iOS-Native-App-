//
//  QuestListRow.swift
//  Moko
//
//  One row in the Quests tab list, like the reference: a round category photo,
//  a bold title, one grey line under it, and a chevron on the right.
//

import SwiftUI

/// One quest in the list. Tapping it opens the quest briefing.
struct QuestListRow: View {
    let quest: Quest
    /// Runs when the row is tapped.
    let open: () -> Void

    // A finished debrief is read-only, so the row is muted and opens nothing.
    private var isDone: Bool { quest.debriefRecorded }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                thumbnail

                VStack(alignment: .leading, spacing: 3) {
                    Text(quest.title)
                        .mokoText(MokoFont.Typeface.cardTitle)
                        .foregroundStyle(isDone ? MokoColor.nightMuted : MokoColor.night)
                        .lineLimit(1)

                    Text(subtitle)
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.nightMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MokoColor.night.opacity(0.35))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(isDone ? MokoColor.skyTint : MokoColor.surface)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDone)
        .accessibilityLabel("\(quest.title), \(subtitle)")
        .accessibilityHint(isDone ? "Debrief complete" : "Opens the quest briefing")
    }

    /// One short line: the quest goal, or its status once done.
    private var subtitle: String {
        if quest.debriefRecorded { return "Debrief done · \(quest.awardedXP) XP" }
        if quest.isCompleted { return "Completed · \(quest.awardedXP) XP" }
        // The saved briefing has the goal written for this quest.
        let brief = QuestBriefStore.load(for: quest.id)
        let goal = (brief?.goal ?? quest.notes).trimmingCharacters(in: .whitespacesAndNewlines)
        return goal.isEmpty ? "\(quest.category.rawValue) · \(quest.awardedXP) XP" : goal
    }

    /// Round photo for the quest's category, like the circular pictures in the reference.
    private var thumbnail: some View {
        Image(quest.category.bannerImageName)
            .resizable()
            .scaledToFill()
            .frame(width: 54, height: 54)
            .clipShape(Circle())
            .overlay(Circle().stroke(MokoColor.skyTint, lineWidth: 1))
            .accessibilityHidden(true)
    }
}
