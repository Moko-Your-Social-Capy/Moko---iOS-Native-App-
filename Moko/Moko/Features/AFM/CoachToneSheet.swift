//
//  CoachToneSheet.swift
//  Moko
//
//  Purpose: The debrief's voice and tone settings. Pick Moko's tone (with a face and a sample
//  audio line), turn auto-speak on or off, pick a voice and set the speed.
//

import AVFoundation
import SwiftUI

struct CoachToneSheet: View {
    @Environment(\.dismiss) private var dismiss

    // The saved tone and audio choices. @Bindable lets the controls edit them directly.
    @Bindable private var settings = CoachAudioSettings.shared

    // All English voices the phone offers for the voice picker.
    private let voices = CoachSpeech.englishVoices()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Pick how Moko sounds. The tone changes the written prompts and the spoken voice.")
                        .mokoText(MokoFont.Typeface.caption)
                        .foregroundStyle(MokoColor.nightMuted)

                    toneList

                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Speak coach replies", isOn: $settings.autoSpeak)
                            .mokoText(MokoFont.Typeface.slider)
                            .foregroundStyle(MokoColor.night)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Speed")
                                .mokoText(MokoFont.Typeface.caption)
                                .foregroundStyle(MokoColor.nightMuted)
                            Slider(value: $settings.rate, in: 0.8...1.3, step: 0.05)
                                .tint(MokoColor.tangerine)
                        }

                        if !voices.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Voice")
                                    .mokoText(MokoFont.Typeface.caption)
                                    .foregroundStyle(MokoColor.nightMuted)
                                Picker("Voice", selection: $settings.voiceID) {
                                    Text("Auto (one per tone)").tag("")
                                    ForEach(voices, id: \.identifier) { voice in
                                        Text(voice.name).tag(voice.identifier)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(MokoColor.tangerine)
                            }
                        }
                    }
                    .padding(16)
                    .mokoCard()

                    // Fish Audio cloud voice uses a key from the scheme environment.
                    VStack(alignment: .leading, spacing: 8) {
                        Text(FishAudioService.apiKey == nil ? "Fish Audio key not set — using the phone voice." : "Fish Audio is on. The coach speaks with streaming audio.")
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(MokoColor.nightMuted)
                        // One Fish Audio voice per tone. The env name is shown under each field.
                        ForEach(CoachTone.allCases) { tone in
                            VStack(alignment: .leading, spacing: 4) {
                                TextField("\(tone.title) voice ID (optional)", text: fishVoiceBinding(for: tone))
                                    .mokoText(MokoFont.Typeface.body)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(12)
                                    .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                Text(FishAudioService.voiceVariableName(for: tone))
                                    .mokoText(MokoFont.Typeface.caption)
                                    .foregroundStyle(MokoColor.nightMuted)
                            }
                        }
                    }
                    .padding(16)
                    .mokoCard()

                    Button {
                        CoachSpeech.shared.stop()
                    } label: {
                        Label("Stop speaking", systemImage: "stop.fill")
                            .mokoText(MokoFont.Typeface.button)
                            .foregroundStyle(MokoColor.night)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(MokoPressStyle())
                }
                .padding(20)
            }
            .background(MokoBackdrop())
            .navigationTitle("Coach voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(MokoColor.tangerine)
                }
            }
        }
    }

    /// Connects one tone's Fish Audio voice field to the saved settings.
    private func fishVoiceBinding(for tone: CoachTone) -> Binding<String> {
        Binding(
            get: { settings.fishVoice(for: tone) },
            set: { settings.setFishVoice($0, for: tone) }
        )
    }

    /// One row per tone: face, name, blurb, sample button and a check mark on the picked one.
    private var toneList: some View {
        VStack(spacing: 12) {
            ForEach(CoachTone.allCases) { tone in
                let selected = settings.tone == tone
                HStack(spacing: 12) {
                    Button {
                        settings.tone = tone
                        CoachSpeech.shared.speak(tone.sampleLine, tone: tone)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: tone.face)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(selected ? .white : MokoColor.tangerine)
                                .frame(width: 44, height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(selected ? MokoColor.tangerine : MokoColor.skyTint)
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(tone.title)
                                    .mokoText(MokoFont.Typeface.slider)
                                    .foregroundStyle(MokoColor.night)
                                Text(tone.blurb)
                                    .mokoText(MokoFont.Typeface.caption)
                                    .foregroundStyle(MokoColor.nightMuted)
                            }
                            Spacer(minLength: 0)
                            if selected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(MokoColor.tangerine)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(tone.title) tone. Tap to pick and hear a sample.")

                    // Replay the sample without changing the picked tone.
                    Button {
                        CoachSpeech.shared.speak(tone.sampleLine, tone: tone)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(MokoColor.tangerine)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(MokoColor.skyTint))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Play \(tone.title) sample")
                }
                .padding(12)
                .mokoCard()
            }
        }
    }
}
