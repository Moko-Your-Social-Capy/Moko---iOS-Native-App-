//
//  CoachTone.swift
//  Moko
//
//  Purpose: The coach's tone (calm, warm, playful, direct) and the audio choices kept in UserDefaults.
//  The tone changes the AFM prompt voice and the spoken voice, pitch and speed.
//

import Foundation
import Observation
import SwiftUI

// MARK: - Tone

/// How Moko sounds in the debrief. Each tone has its own face, sample line and prompt style.
enum CoachTone: String, CaseIterable, Identifiable, Codable, Sendable {
    case calm
    case warm
    case playful
    case direct

    var id: String { rawValue }

    // The case names stay the same so saved settings and voice variables still work.
    var title: String {
        switch self {
        case .calm:    return "Adult advisor"
        case .warm:    return "College buddy"
        case .playful: return "Big sibling"
        case .direct:  return "Coach"
        }
    }

    /// One-line description shown under the tone name.
    var blurb: String {
        switch self {
        case .calm:    return "A steady adult who listens and gives clear advice."
        case .warm:    return "A friendly peer, like a friend from college."
        case .playful: return "An older sibling: kind, light and a little teasing."
        case .direct:  return "Short, clear and to the point, like a good coach."
        }
    }

    /// The face for the tone (a system symbol).
    var face: String {
        switch self {
        case .calm:    return "person.crop.circle.badge.checkmark"
        case .warm:    return "person.2.fill"
        case .playful: return "face.smiling"
        case .direct:  return "figure.run"
        }
    }

    /// A short line played when the user taps the sample button.
    var sampleLine: String {
        switch self {
        case .calm:    return "Take your time. When you are ready, tell me where you were and what was around you. I am here to help you think it through."
        case .warm:    return "Hey, good to see you! Tell me how it went today. I am really glad you are here."
        case .playful: return "Okay, story time! Set the scene for me. Where were you, and what was going on?"
        case .direct:  return "Let's start. Where were you, and what happened? One step at a time."
        }
    }

    /// Voice pitch for the spoken replies (1.0 is the normal voice).
    var pitch: Float {
        switch self {
        case .calm:    return 0.92
        case .warm:    return 1.02
        case .playful: return 1.16
        case .direct:  return 0.98
        }
    }

    /// Speaking speed compared with the phone's normal speed.
    var speed: Float {
        switch self {
        case .calm:    return 0.9
        case .warm:    return 1.0
        case .playful: return 1.08
        case .direct:  return 1.05
        }
    }

    /// How the tone changes Moko's written voice in the AFM prompt.
    var promptStyle: String {
        switch self {
        case .calm:
            return "Tone: a kind adult advisor. Be calm, steady and respectful. Give a little practical advice, but let them decide. Short, gentle sentences."
        case .warm:
            return "Tone: a college buddy. Speak like a friendly peer of the same age. Casual, warm and encouraging, with no heavy advice."
        case .playful:
            return "Tone: a big sibling. Be light, warm and a little teasing. Small humor is fine, but never make fun of their worry."
        case .direct:
            return "Tone: a coach. Be clear and direct. Short, plain sentences. No filler, no fluff, still kind."
        }
    }

    /// The tone saved in UserDefaults, or the default calm tone.
    static var current: CoachTone {
        CoachAudioSettings.storedTone
    }
}

// MARK: - Audio settings

/// The tone, auto-speak switch, speed and voice choice. Saved in UserDefaults so they survive restarts.
@MainActor
@Observable
final class CoachAudioSettings {
    static let shared = CoachAudioSettings()

    private static let toneKey = "moko.coach.tone"
    private static let autoSpeakKey = "moko.coach.autoSpeak"
    private static let rateKey = "moko.coach.rate"
    private static let voiceKey = "moko.coach.voice"
    private static let fishVoiceKey = "moko.coach.fishVoice"
    private static let fishVoicesKey = "moko.coach.fishVoices"

    /// The picked tone. The coach prompt and the spoken voice both use it.
    var tone: CoachTone {
        didSet { UserDefaults.standard.set(tone.rawValue, forKey: Self.toneKey) }
    }

    /// True when new coach messages are spoken out loud by themselves.
    var autoSpeak: Bool {
        didSet { UserDefaults.standard.set(autoSpeak, forKey: Self.autoSpeakKey) }
    }

    /// Speed multiplier for speech, 0.8...1.3.
    var rate: Double {
        didSet { UserDefaults.standard.set(rate, forKey: Self.rateKey) }
    }

    /// A chosen system voice identifier, or empty for "pick a voice for the tone".
    var voiceID: String {
        didSet { UserDefaults.standard.set(voiceID, forKey: Self.voiceKey) }
    }

    // Fish Audio voice ids picked in the sheet, one for each tone.
    private var fishVoices: [String: String] = [:]
    // One shared Fish Audio voice id from an older build. Used if a tone has no pick.
    private var sharedFishVoice = ""

    /// The Fish Audio voice id chosen in the sheet for a tone, or empty when none is chosen.
    func fishVoice(for tone: CoachTone) -> String {
        let picked = fishVoices[tone.rawValue] ?? ""
        return picked.isEmpty ? sharedFishVoice : picked
    }

    /// Saves a Fish Audio voice id for one tone. An empty id falls back to the env variable.
    func setFishVoice(_ id: String, for tone: CoachTone) {
        fishVoices[tone.rawValue] = id.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = try? JSONEncoder().encode(fishVoices) {
            UserDefaults.standard.set(data, forKey: Self.fishVoicesKey)
        }
    }

    private init() {
        let defaults = UserDefaults.standard
        let storedTone = defaults.string(forKey: Self.toneKey).flatMap(CoachTone.init(rawValue:)) ?? .calm
        tone = storedTone
        let storedRate = defaults.object(forKey: Self.rateKey) as? Double ?? 1.0
        rate = min(max(storedRate, 0.8), 1.3)
        // Speak by default so the debrief feels like a talk, not a form.
        autoSpeak = defaults.object(forKey: Self.autoSpeakKey) as? Bool ?? true
        voiceID = defaults.string(forKey: Self.voiceKey) ?? ""
        sharedFishVoice = defaults.string(forKey: Self.fishVoiceKey) ?? ""
        if let data = defaults.data(forKey: Self.fishVoicesKey),
           let saved = try? JSONDecoder().decode([String: String].self, from: data) {
            fishVoices = saved
        }
        // The stored tone must stay readable off the main actor for prompt building.
        UserDefaults.standard.set(storedTone.rawValue, forKey: Self.toneKey)
    }

    /// The tone from UserDefaults, safe to read from any thread.
    nonisolated static var storedTone: CoachTone {
        let raw = UserDefaults.standard.string(forKey: toneKey) ?? ""
        return CoachTone(rawValue: raw) ?? .calm
    }
}

// MARK: - Emphasis

/// Marks important words in a coach message so the bubble can show them in orange.
enum DebriefEmphasis {
    /// Plain words that usually deserve attention in a debrief question.
    static let keywords: Set<String> = [
        "notice", "noticed", "noticing", "said", "say", "ask", "asked", "reaction", "reacted",
        "felt", "feel", "clear", "words", "sentence", "pause", "paused", "nervous", "anxious",
        "calm", "smile", "smiled", "first", "directly", "explain", "share", "shared", "listen",
        "listened", "courage", "afraid", "scared", "held", "back", "setting", "around"
    ]

    /// Builds a styled string with the emphasis words in orange.
    static func attributed(_ text: String, extra: [String] = []) -> AttributedString {
        let extraWords = Set(extra.map { $0.lowercased() })
        let parts = text.split(separator: " ", omittingEmptySubsequences: false)
        var result = AttributedString()
        for (index, part) in parts.enumerated() {
            if index > 0 { result += AttributedString(" ") }
            let trimmed = part.trimmingCharacters(in: CharacterSet.punctuationCharacters.union(.whitespaces)).lowercased()
            var piece = AttributedString(String(part))
            if keywords.contains(trimmed) || extraWords.contains(trimmed) {
                piece.foregroundColor = MokoColor.tangerine
                // Make the orange word a little bold and bigger than the normal text.
                piece.font = .custom("AvenirNext-DemiBold", size: 17)
            }
            result += piece
        }
        return result
    }
}
