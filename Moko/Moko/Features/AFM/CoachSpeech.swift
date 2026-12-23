//
//  CoachSpeech.swift
//  Moko
//
//  Purpose: Speaks Moko's coach messages. Fish Audio streaming comes first when a key exists;
//  otherwise Apple's on-device voice speaks. Reports which message started playing so the
//  bubble can show its text in step with the voice.
//

import AVFoundation
import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class CoachSpeech {
    static let shared = CoachSpeech()

    // Apple's built-in speech engine. Used when Fish Audio is missing or fails.
    private let synthesizer = AVSpeechSynthesizer()
    // The Fish Audio streaming player. It plays PCM bytes while they arrive.
    private let fishPlayer = FishAudioPlayer()

    // The message whose audio has started, so its bubble can start typing.
    private(set) var startedMessageID: UUID?
    // The message that is playing or waiting for its first sound.
    private(set) var activeMessageID: UUID?
    // True while a coach line is still being spoken or prepared.
    private(set) var isBusy = false

    // The running Fish Audio stream job, kept so stop() can cancel it.
    private var streamTask: Task<Void, Never>?
    // Counts speak calls, so an old stream never overwrites a newer one.
    private var speakID = 0

    private init() {}

    /// Speaks a coach line when the auto-speak switch is on.
    func speakIfEnabled(_ text: String, messageID: UUID? = nil) {
        guard CoachAudioSettings.shared.autoSpeak else { return }
        speak(text, messageID: messageID)
    }

    /// Speaks a coach line with Fish Audio first, then Apple's voice. `tone` overrides the saved tone.
    func speak(_ text: String, messageID: UUID? = nil, tone: CoachTone? = nil) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        stop()
        speakID += 1
        let myID = speakID
        let pickedTone = tone ?? CoachAudioSettings.shared.tone
        activeMessageID = messageID

        // Fish Audio needs a key. Without one, use the on-device voice right away.
        guard let key = FishAudioService.apiKey else {
            speakSystem(clean, messageID: messageID, tone: pickedTone)
            return
        }

        let settings = CoachAudioSettings.shared
        // The sheet pick comes first, then the tone's env variable, then the shared env variable.
        let pickedVoice = settings.fishVoice(for: pickedTone)
        let voice = pickedVoice.isEmpty ? FishAudioService.voiceID(for: pickedTone) : pickedVoice

        // If the audio was prewarmed, play it from cache with no network wait.
        if let cached = FishAudioPrefetchCache.shared.data(for: clean, voiceID: voice) {
            isBusy = true
            streamTask = Task { [weak self] in
                guard let self else { return }
                await self.fishPlayer.playCached(cached) { [weak self] in
                    guard let self, myID == self.speakID else { return }
                    self.startedMessageID = messageID
                }
                if myID == self.speakID {
                    self.isBusy = self.synthesizer.isSpeaking || self.fishPlayer.isPlaying
                }
            }
            return
        }

        isBusy = true
        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.fishPlayer.stream(text: clean, voiceID: voice, apiKey: key) { [weak self] in
                    guard let self, myID == self.speakID else { return }
                    self.startedMessageID = messageID
                }
            } catch {
                Logger.audio.error("Fish Audio failed, using system voice: \(error.localizedDescription, privacy: .public)")
                // Fall back only when this line has not started playing yet.
                if !Task.isCancelled, myID == self.speakID, self.startedMessageID != messageID {
                    self.speakSystem(clean, messageID: messageID, tone: pickedTone)
                }
            }
            if myID == self.speakID {
                self.isBusy = self.synthesizer.isSpeaking || self.fishPlayer.isPlaying
            }
        }
    }

    /// Stops any line that is playing now.
    func stop() {
        speakID += 1
        streamTask?.cancel()
        streamTask = nil
        fishPlayer.stop()
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        activeMessageID = nil
        isBusy = false
    }

    /// True while Moko is talking.
    var isSpeaking: Bool { synthesizer.isSpeaking || fishPlayer.isPlaying }

    /// All voices for English that the phone offers.
    static func englishVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Speaks with Apple's on-device voice. Reports the start at once so text typing can begin.
    private func speakSystem(_ text: String, messageID: UUID?, tone: CoachTone) {
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }

        // Playback category lets the voice come out even when the silent switch is on.
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true, options: .notifyOthersOnDeactivation)
        #endif

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice(for: tone)
        utterance.pitchMultiplier = tone.pitch
        let rate = Float(CoachAudioSettings.shared.rate)
        utterance.rate = min(max(AVSpeechUtteranceDefaultSpeechRate * tone.speed * rate, 0.35), 0.62)
        startedMessageID = messageID
        isBusy = false
        synthesizer.speak(utterance)
    }

    /// The voice for a tone: the user's pick first, else a different English voice per tone.
    private func voice(for tone: CoachTone) -> AVSpeechSynthesisVoice? {
        let chosen = CoachAudioSettings.shared.voiceID
        if !chosen.isEmpty, let voice = AVSpeechSynthesisVoice(identifier: chosen) {
            return voice
        }
        let voices = Self.englishVoices()
        guard !voices.isEmpty else {
            return AVSpeechSynthesisVoice(language: "en-US")
        }
        // Stable pick per tone, so calm and playful never sound the same when more voices exist.
        let index = (CoachTone.allCases.firstIndex(of: tone) ?? 0) % voices.count
        return voices[index]
    }
}
