//
//  SimulationDebriefSheet.swift
//  Moko
//
//  The calm completion card and optional briefing sheet for a Simulate scene.
//

import SwiftUI

/// Calm completion panel shown when the user chooses to finish a scene.
struct SimulationDebriefCard: View {
    let situation: SimulationSituation
    let timeline: [String]
    // Skill report from the scorer, ready when the scene has ended.
    var report: SimulationReport? = nil
    // True while the scorer is still reading the answers.
    var isScoring: Bool = false
    @Binding var nervesBefore: Int
    @Binding var nervesAfter: Int
    let onRetry: () -> Void
    let onTryHarder: (() -> Void)?
    let onDone: () -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    MokoMascot(mood: .cheer, size: 54)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nice practice")
                            .mokoText(MokoFont.Typeface.section)
                            .foregroundStyle(MokoColor.night)
                        Text("Practice notes from \(situation.locationTitle). Skills and nerves stay separate.")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                    }
                }

                if isScoring {
                    HStack(spacing: 10) {
                        MokoInlineLoader(size: 22)
                        Text("Reading your answers...")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("What went well")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.nightMuted)
                    Text(report?.strength ?? wentWell)
                        .mokoText(MokoFont.Typeface.body)
                        .foregroundStyle(MokoColor.night)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Try next time")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.nightMuted)
                    Text(report?.improvement ?? situation.beats.first?.suggestions.first ?? situation.goal)
                        .mokoText(MokoFont.Typeface.body)
                        .foregroundStyle(MokoColor.night)
                }

                // One row per skill, with the score and the number of answers behind it.
                if let report, !report.skills.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Speaking skills")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                        ForEach(report.skills) { item in
                            HStack(spacing: 8) {
                                Text(SimulationRubrics.title(for: item.skill))
                                    .mokoText(MokoFont.Typeface.caption)
                                    .foregroundStyle(MokoColor.night)
                                Spacer()
                                Text("\(Int(item.score.rounded())) / 100")
                                    .mokoText(MokoFont.Typeface.caption)
                                    .foregroundStyle(SimArtPalette.sageDark)
                                Text("\(item.count) \(item.count == 1 ? "answer" : "answers")")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(MokoColor.nightMuted)
                            }
                        }
                    }
                }

                if !timeline.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Moments from this practice")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                        ForEach(Array(timeline.suffix(3).enumerated()), id: \.offset) { _, line in
                            Text("“\(line)”")
                                .mokoText(MokoFont.Typeface.caption)
                                .foregroundStyle(MokoColor.night)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("How nervous now?")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                        Text("Before: \(nervesBefore)  •  Now: \(nervesAfter)")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                        Text("Your own rating. Not part of the skill score.")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MokoColor.nightMuted)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        ForEach(1...5, id: \.self) { level in
                            Button {
                                nervesAfter = level
                            } label: {
                                Circle()
                                    .fill(level <= nervesAfter ? MokoColor.tangerine : MokoColor.night.opacity(0.1))
                                    .frame(width: 28, height: 28)
                                    .overlay {
                                        Text("\(level)")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(MokoColor.night)
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Button("Again", action: onRetry)
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(MokoColor.skyTint, in: Capsule())
                        .buttonStyle(.plain)

                    if let onTryHarder {
                        Button("Try harder", action: onTryHarder)
                            .font(MokoFont.bodyBold)
                            .foregroundStyle(MokoColor.night)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(MokoColor.tangerine.opacity(0.28), in: Capsule())
                            .buttonStyle(.plain)
                    }

                    Button("Done", action: onDone)
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(SimArtPalette.sageDark, in: Capsule())
                        .buttonStyle(.plain)
                }
            }
            .padding(18)
        }
        .frame(maxHeight: 420)
        .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: MokoColor.night.opacity(0.08), radius: 14, y: 6)
    }

    /// Plain, honest praise based on what really happened in the scene.
    private var wentWell: String {
        switch timeline.count {
        case 0: return "You opened the scene and stayed with it."
        case 1: return "You spoke up once and let the conversation keep going."
        default: return "You kept the conversation going through \(timeline.count) replies."
        }
    }
}

/// Optional sheet opened from the top-right `?` button with scene context and voice mute.
struct SimulationBriefingSheet: View {
    let situation: SimulationSituation
    @Binding var nervesBefore: Int
    let isMuted: Bool
    let onToggleMute: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Capsule()
                .fill(MokoColor.night.opacity(0.14))
                .frame(width: 40, height: 4)
                .frame(maxWidth: .infinity)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("PRACTICE, NOT A TEST")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.nightMuted)
                    Text(situation.locationTitle)
                        .mokoText(MokoFont.Typeface.title2)
                        .foregroundStyle(MokoColor.night)
                }
                Spacer()
                Button(action: onToggleMute) {
                    Label(isMuted ? "Voice off" : "Voice on", systemImage: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(SimArtPalette.sageDark)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(SimArtPalette.wallSage, in: Capsule())
                }
                .buttonStyle(.plain)
            }

            infoRow("Situation", value: situation.questTitle)
            infoRow("Who you'll meet", value: situation.speakerRole)
            infoRow("Goal", value: situation.goal)
            infoRow("You can respond by", value: "Speaking out loud, typing, or tapping a suggested reply.")

            VStack(alignment: .leading, spacing: 8) {
                Text("How nervous do you feel right now?")
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.nightMuted)

                HStack(spacing: 8) {
                    ForEach(1...5, id: \.self) { level in
                        Button {
                            nervesBefore = level
                        } label: {
                            Text("\(level)")
                                .font(MokoFont.bodyBold)
                                .foregroundStyle(MokoColor.night)
                                .frame(width: 42, height: 42)
                                .background(level == nervesBefore ? MokoColor.tangerine : MokoColor.skyTint, in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button(action: onClose) {
                Text("Back to scene")
                    .font(MokoFont.bodyBold)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(SimArtPalette.sageDark, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.98, green: 0.97, blue: 0.94))
    }

    private func infoRow(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .mokoText(MokoFont.Typeface.caption)
                .foregroundStyle(MokoColor.nightMuted)
            Text(value)
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(MokoColor.night)
        }
    }
}
