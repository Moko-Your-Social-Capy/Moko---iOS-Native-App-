//
//  SimulationPrewarm.swift
//
//  Generates and caches the first line of every Simulate scene ahead of time,
//  and downloads the matching Fish Audio bytes, so a scene starts speaking
//  the moment it opens instead of waiting for the model and the network.
//

import Foundation

// MARK: - Opening line cache

/// Remembers the generated opening line for each scene, keyed by scene id.
@MainActor
final class SimulationOpeningCache {
    static let shared = SimulationOpeningCache()
    private var lines: [String: String] = [:]

    private init() {}

    /// Returns the cached opening line for a scene, if it has been prepared.
    func line(for situationID: String) -> String? {
        lines[situationID]
    }

    /// Stores the prepared opening line for a scene.
    func store(_ line: String, for situationID: String) {
        lines[situationID] = line
    }
}

// MARK: - Fish Audio byte cache

/// Remembers downloaded Fish Audio PCM bytes, keyed by text and voice.
@MainActor
final class FishAudioPrefetchCache {
    static let shared = FishAudioPrefetchCache()
    private var data: [String: Data] = [:]

    private init() {}

    /// Builds the key used for a text and voice pair.
    private func key(text: String, voiceID: String) -> String {
        text + "\u{001F}" + voiceID
    }

    /// Returns the cached audio bytes for a text and voice pair.
    func data(for text: String, voiceID: String) -> Data? {
        data[key(text: text, voiceID: voiceID)]
    }

    /// Stores audio bytes for a text and voice pair.
    func store(_ bytes: Data, text: String, voiceID: String) {
        data[key(text: text, voiceID: voiceID)] = bytes
    }
}

// MARK: - Prefetcher

/// Prepares every Simulate scene in the background.
@MainActor
enum SimulationPrewarm {
    /// Generates opening lines and downloads audio for all scenes.
    static func prewarmAll(situations: [SimulationSituation]) async {
        for situation in situations {
            // Skip scenes that are already prepared.
            if SimulationOpeningCache.shared.line(for: situation.id) != nil {
                continue
            }
            let line = await PracticeCallSession.generateOpeningLine(for: situation)
            SimulationOpeningCache.shared.store(line, for: situation.id)

            // Download the audio for the prepared line so playback is instant.
            guard let apiKey = FishAudioService.apiKey else { continue }
            let tone = CoachAudioSettings.shared.tone
            let settings = CoachAudioSettings.shared
            let picked = settings.fishVoice(for: tone)
            let voice = picked.isEmpty ? FishAudioService.voiceID(for: tone) : picked
            if let bytes = try? await FishAudioPlayer.fetchAudio(text: line, voiceID: voice, apiKey: apiKey) {
                FishAudioPrefetchCache.shared.store(bytes, text: line, voiceID: voice)
            }
        }
    }
}
