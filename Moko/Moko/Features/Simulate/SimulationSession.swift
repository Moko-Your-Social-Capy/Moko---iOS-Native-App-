//
//  SimulationSession.swift
//  Moko
//
//  The voice-and-text rehearsal engine for the Simulate tab.
//  Moko listens via Speech, answers with on-device AFM, and speaks with the
//  bundled Chutki voice clip (no synthesised text-to-speech).
//

import AVFoundation
import Foundation
import FoundationModels
import Observation
import Speech

// MARK: - Provided Moko voice

/// Plays the bundled Chutki voice clip. The clip is Moko's real voice, so the
/// scene never falls back to an AI text-to-speech reader.
@MainActor
enum PracticeSound {
    // Keeps the active audio player alive until playback ends.
    private static var player: AVAudioPlayer?

    /// Plays the provided clip once. Returns how long it should take.
    @discardableResult
    static func playVoice(volume: Float = 0.6) -> TimeInterval {
        guard let url = Bundle.main.url(forResource: "moko-chutki", withExtension: "mp3") else { return 0 }
        do {
            let audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer.volume = volume
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            player = audioPlayer
            return min(3.0, max(0.6, audioPlayer.duration))
        } catch {
            // Sound is optional; practice continues normally if playback fails.
            return 0
        }
    }

    static func stop() {
        player?.stop()
        player = nil
    }
}

// MARK: - What AFM writes for one scene turn

/// One in-character reply plus two things the user could say back.
@Generable
struct SimulationTurnReply {
    @Guide(description: "One short line, max 22 words, spoken by the other person. Stay in character, react to what the user just said, and keep the scene going with a natural follow-up or question. Never end the scene or say goodbye.")
    var line: String

    @Guide(description: "A short sample reply the user could say next, max 12 words. Natural spoken language.")
    var suggestionOne: String

    @Guide(description: "A second, different sample reply the user could say next, max 12 words.")
    var suggestionTwo: String
}

/// One in-character opening line for a scene.
@Generable
struct SimulationOpeningLine {
    @Guide(description: "One short line, max 22 words, spoken by the other person to start the scene. Warm, natural, and in character. End with a small opening question.")
    var line: String
}

// MARK: - Session

/// Runs a low-pressure situation rehearsal without any score.
/// The other person replies through AFM and the scene continues until the
/// user chooses to finish — there is no fixed three-turn ending.
// @Observable tells SwiftUI to redraw the scene whenever these properties change.
@MainActor
@Observable
final class PracticeCallSession {

    enum Phase: Equatable {
        case speaking
        case thinking
        case ready
        case listening
        case wrapUp
        case finished
    }

    private(set) var phase: Phase = .speaking
    private(set) var currentLine = ""
    private(set) var lastUserLine = ""
    private(set) var level: Double = 0
    private(set) var isRecording = false
    private(set) var timeline: [String] = []
    private(set) var turnCount = 0
    private(set) var currentSuggestions: [String] = []
    var permissionDenied = false
    var isVoiceMuted = false

    let goal: String
    let situation: SimulationSituation

    private let transcriber = AudioTranscriber()
    private var isActive = true
    // Keeps the chat short enough for the on-device model's small context.
    private var history: [(speaker: String, text: String)] = []
    // Used only when AFM is unavailable: keeps the scene going without ending.
    private var fallbackTurn = 0

    init(situation: SimulationSituation) {
        self.situation = situation
        self.goal = situation.goal
        self.currentLine = situation.beats.first?.line ?? ""
        self.currentSuggestions = situation.beats.first?.suggestions ?? []
    }

    var currentBeat: PracticeBeat {
        // The view reads suggestions from here; keep it filled for every turn.
        PracticeBeat(label: "Turn", line: currentLine, suggestions: currentSuggestions)
    }

    var progressText: String {
        turnCount == 0 ? "Practice" : "Turn \(turnCount + 1)"
    }

    func start() {
        transcriber.onAudioLevelUpdate = { [weak self] value in
            self?.level = value
        }
        transcriber.onTranscriptUpdate = { [weak self] text in
            guard let self, !text.isEmpty else { return }
            self.lastUserLine = text
        }
        history = [("Moko", currentLine)]
        Task {
            // Let AFM write a fresh opening when it is available.
            // Otherwise the scene opens with its written first beat.
            if AFM.isAvailable {
                await generateOpening()
            } else {
                await speak(currentLine)
                guard isActive else { return }
                phase = .ready
            }
        }
    }

    func toggleMute() {
        isVoiceMuted.toggle()
        if isVoiceMuted {
            PracticeSound.stop()
            if phase == .speaking { phase = .ready }
        }
    }

    func toggleListening() async {
        if isRecording {
            await finishListening()
            return
        }
        guard await hasPermissions() else {
            permissionDenied = true
            return
        }
        await beginListening()
    }

    func useSuggestion(_ text: String) {
        submit(typed: text)
    }

    func submit(typed text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, phase != .finished else { return }
        PracticeSound.stop()
        lastUserLine = clean
        Task { await advance(after: clean) }
    }

    /// Skips the user's turn but keeps the scene going.
    func advanceWithoutReply() {
        guard phase != .finished else { return }
        PracticeSound.stop()
        Task { await advance(after: "They nodded and waited for your next line.") }
    }

    /// Ends the scene only when the user asks to.
    func skipToWrapUp() {
        PracticeSound.stop()
        Task { await showWrapUp() }
    }

    func stop() {
        isActive = false
        PracticeSound.stop()
        transcriber.cancel()
        isRecording = false
        level = 0
    }

    // MARK: - Conversation

    private func generateOpening() async {
        phase = .thinking
        let prompt = """
        SCENE: \(situation.locationTitle). You are \(situation.speakerRole).
        GOAL FOR THE USER: \(situation.goal)
        Start the conversation in character.
        """
        let reply = try? await AFM.generate(
            SimulationOpeningLine.self,
            instructions: SimulationPrompts.instructions,
            prompt: prompt,
            temperature: 0.8,
            priority: .interactive
        )
        guard isActive else { return }
        if let reply, !reply.line.isEmpty {
            currentLine = reply.line
            history = [("Moko", reply.line)]
            currentSuggestions = fallbackSuggestions(for: turnCount)
            await speak(reply.line)
        } else {
            await speak(currentLine)
        }
        guard isActive else { return }
        phase = .ready
    }

    private func advance(after answer: String) async {
        timeline.append(answer)
        history.append(("User", answer))
        turnCount += 1
        phase = .thinking

        let reply = await nextReply(userSaid: answer)
        guard isActive else { return }

        currentLine = reply.line
        currentSuggestions = reply.suggestions
        history.append(("Moko", reply.line))
        // Keep only the last few exchanges so the on-device context stays small.
        if history.count > 9 { history = Array(history.suffix(9)) }

        await speak(reply.line)
        guard isActive else { return }
        phase = .ready
    }

    private struct NextReply {
        let line: String
        let suggestions: [String]
    }

    private func nextReply(userSaid: String) async -> NextReply {
        if AFM.isAvailable {
            let transcript = history
                .map { "\($0.speaker): \($0.text)" }
                .joined(separator: "\n")
            let prompt = """
            SCENE: \(situation.locationTitle). You are \(situation.speakerRole).
            THE USER'S GOAL: \(situation.goal)
            CONVERSATION SO FAR:
            \(transcript)
            The user just said: "\(userSaid)"
            Reply in character. Keep the scene going; do not wrap up or say goodbye.
            """
            if let reply = try? await AFM.generate(
                SimulationTurnReply.self,
                instructions: SimulationPrompts.instructions,
                prompt: prompt,
                temperature: 0.75,
                priority: .interactive
            ) {
                let suggestions = [reply.suggestionOne, reply.suggestionTwo]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                if !reply.line.isEmpty {
                    return NextReply(
                        line: reply.line,
                        suggestions: suggestions.isEmpty ? fallbackSuggestions(for: turnCount) : suggestions
                    )
                }
            }
        }
        return fallbackReply(for: userSaid)
    }

    private func fallbackReply(for answer: String) -> NextReply {
        fallbackTurn += 1
        let base = situation.beats
        if fallbackTurn < base.count {
            let beat = base[fallbackTurn]
            return NextReply(line: beat.line, suggestions: beat.suggestions)
        }

        // Never end automatically; keep a calm, open-ended reply going.
        let openers = [
            "That makes sense. Tell me a little more about that.",
            "I hear you. What would you like to say next?",
            "Okay. And how are you feeling about it now?",
            "Got it. What's the next thing you'd like to try?",
            "Thanks for saying that. What else is on your mind?"
        ]
        let line = openers[(fallbackTurn - base.count) % openers.count]
        return NextReply(line: line, suggestions: fallbackSuggestions(for: turnCount))
    }

    private func fallbackSuggestions(for turn: Int) -> [String] {
        let pool = [
            "That sounds good to me.",
            "Could I ask you something?",
            "Thanks, I appreciate that.",
            "I'd like that, yes.",
            "Let me think about it for a second."
        ]
        let first = pool[turn % pool.count]
        let second = pool[(turn + 2) % pool.count]
        return [first, second]
    }

    private func showWrapUp() async {
        guard isActive else { return }
        phase = .wrapUp
        currentLine = "Thanks for practising with me. Take one small piece of this into real life whenever you're ready."
        await speak(currentLine)
        guard isActive else { return }
        phase = .finished
    }

    // MARK: - Voice

    /// Plays the provided Chutki clip as Moko's voice while the subtitle shows
    /// the words. No AI text-to-speech reading is used.
    private func speak(_ text: String) async {
        if isVoiceMuted {
            phase = .ready
            return
        }
        phase = .speaking
        let duration = PracticeSound.playVoice()
        let readingTime = max(0.8, min(3.0, Double(text.count) * 0.035))
        try? await Task.sleep(for: .seconds(max(duration, readingTime)))
    }

    // MARK: - Listening

    private func beginListening() async {
        guard isActive, !isRecording else { return }
        do {
            lastUserLine = ""
            try await transcriber.start()
            isRecording = true
            phase = .listening
        } catch {
            phase = .ready
        }
    }

    private func finishListening() async {
        let text = await transcriber.stop()
        isRecording = false
        level = 0
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            phase = .ready
            return
        }
        lastUserLine = clean
        await advance(after: clean)
    }

    // MARK: - Permissions

    private func hasPermissions() async -> Bool {
        // AVAudioApplication checks if the microphone is allowed without deprecated APIs.
        let micGranted: Bool
        switch AVAudioApplication.shared.recordPermission {
        case .granted: micGranted = true
        case .undetermined: micGranted = await AVAudioApplication.requestRecordPermission()
        case .denied: micGranted = false
        @unknown default: micGranted = await AVAudioApplication.requestRecordPermission()
        }
        guard micGranted else { return false }

        // SFSpeechRecognizer asks Apple's speech engine for on-device transcription access.
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }
}

// MARK: - Prompts

private enum SimulationPrompts {
    static let instructions = """
    You are the other person in a gentle social rehearsal for someone with social anxiety.
    Stay fully in character for the scene you are given.
    Keep every line short (one or two sentences), warm, natural and spoken aloud.
    Always react to what the user actually said, then add a small natural follow-up or question.
    Never mention that this is a rehearsal, never score the user, and never end the scene or say goodbye.
    The user may be nervous: do not pressure them, tease them, or give advice.
    """
}
