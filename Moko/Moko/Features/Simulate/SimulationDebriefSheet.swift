//
//  SimulationDebriefSheet.swift
//  Moko
//
//  The calm completion card and optional briefing sheet for a Simulate scene.
//

import SwiftUI

/// Calm completion panel shown when all four turns in a scene are done.
struct SimulationDebriefCard: View {
    let situation: SimulationSituation
    let timeline: [String]
    @Binding var nervesBefore: Int
    @Binding var nervesAfter: Int
    let onRetry: () -> Void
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
                        Text("No score. Just a calm run-through in \(situation.locationTitle).")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("What went well")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.nightMuted)
                    Text(timeline.first ?? "You showed up and walked through the moment.")
                        .mokoText(MokoFont.Typeface.body)
                        .foregroundStyle(MokoColor.night)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Carry into real life")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.nightMuted)
                    Text(situation.goal)
                        .mokoText(MokoFont.Typeface.body)
                        .foregroundStyle(MokoColor.night)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("How nervous now?")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                        Text("Before: \(nervesBefore)  •  Now: \(nervesAfter)")
                            .mokoText(MokoFont.Typeface.caption)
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

                HStack(spacing: 12) {
                    Button("Practise again", action: onRetry)
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(MokoColor.skyTint, in: Capsule())
                        .buttonStyle(.plain)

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
        .frame(maxHeight: 380)
        .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: MokoColor.night.opacity(0.08), radius: 14, y: 6)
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
