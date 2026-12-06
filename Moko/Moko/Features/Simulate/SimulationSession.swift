//
//  SimulationSession.swift
//  Moko
//
//  The voice-and-text rehearsal engine for the Simulate tab.
//  Moko speaks each situation turn aloud, listens via Speech, or accepts taps/typing.
//

import AVFoundation
import Foundation
import Observation
import Speech

/// Plays the short Chutki greeting chime when a practice starts.
@MainActor
enum PracticeSound {
    // Keeps the active audio player alive until playback ends.
    private static var player: AVAudioPlayer?

    static func playGreeting() {
        // AVAudioPlayer plays the bundled chime so the scene feels alive right away.
        guard let url = Bundle.main.url(forResource: "moko-chutki", withExtension: "mp3") else { return }
        do {
            let audioPlayer = try AVAudioPlayer(contentsOf: url)
            audioPlayer.volume = 0.45
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            player = audioPlayer
        } catch {
            // Sound is optional; practice continues normally if playback fails.
        }
    }

    static func stop() {
        player?.stop()
        player = nil
    }
}

/// Speaks Moko's lines out loud using ElevenLabs if configured, else Apple speech.
@MainActor
private final class PracticeVoice {
    // Apple's built-in text-to-speech engine so practice always works offline.
    private let apple = AVSpeechSynthesizer()
    private var audioPlayer: AVAudioPlayer?

    private var elevenLabsKey: String? {
        let value = Bundle.main.object(forInfoDictionaryKey: "ELEVENLABS_API_KEY") as? String
        return (value?.isEmpty == false) ? value : nil
    }

    private var elevenLabsVoiceID: String? {
        let value = Bundle.main.object(forInfoDictionaryKey: "ELEVENLABS_VOICE_ID") as? String
        return (value?.isEmpty == false) ? value : nil
    }

    func speak(_ text: String) async {
        stop()
        if let key = elevenLabsKey,
           let voiceID = elevenLabsVoiceID,
           let data = await fetchElevenLabs(text: text, key: key, voiceID: voiceID) {
            do {
                let player = try AVAudioPlayer(data: data)
                audioPlayer = player
                player.prepareToPlay()
                player.play()
                while player.isPlaying {
                    try? await Task.sleep(for: .milliseconds(120))
                }
                return
            } catch {
                // Fall back to Apple voice if audio playback fails.
            }
        }
        await speakApple(text)
    }

    func stop() {
        apple.stopSpeaking(at: .immediate)
        audioPlayer?.stop()
        audioPlayer = nil
    }

    private func speakApple(_ text: String) async {
        // AVSpeechUtterance turns Moko's written line into gentle spoken audio.
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-IN") ?? AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.48
        utterance.pitchMultiplier = 1.04
        apple.speak(utterance)

        let seconds = max(1.4, Double(text.count) * 0.048)
        try? await Task.sleep(for: .seconds(seconds))
    }

    private func fetchElevenLabs(text: String, key: String, voiceID: String) async -> Data? {
        guard let url = URL(string: "https://api.elevenlabs.io/v1/text-to-speech/\(voiceID)") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "xi-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("audio/mpeg", forHTTPHeaderField: "Accept")

        let payload: [String: Any] = [
            "text": text,
            "model_id": "eleven_multilingual_v2"
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  !data.isEmpty else { return nil }
            return data
        } catch {
            return nil
        }
    }
}

/// Runs a low-pressure situation rehearsal step by step without any score.
// @Observable tells SwiftUI to redraw the scene whenever these properties change.
@MainActor
@Observable
final class PracticeCallSession {

    enum Phase: Equatable {
        case speaking
        case ready
        case listening
        case wrapUp
        case finished
    }

    private(set) var phase: Phase = .speaking
    private(set) var beatIndex = 0
    private(set) var currentLine = ""
    private(set) var lastUserLine = ""
    private(set) var level: Double = 0
    private(set) var isRecording = false
    private(set) var timeline: [String] = []
    var permissionDenied = false
    var isVoiceMuted = false

    let beats: [PracticeBeat]
    let goal: String

    private let voice = PracticeVoice()
    private let transcriber = AudioTranscriber()
    private var isActive = true

    init(situation: SimulationSituation) {
        self.goal = situation.goal
        self.beats = situation.beats
        self.currentLine = situation.beats.first?.line ?? ""
    }

    var currentBeat: PracticeBeat {
        beats[min(beatIndex, max(0, beats.count - 1))]
    }

    var progressText: String {
        "\(min(beatIndex + 1, beats.count)) of \(beats.count)"
    }

    func start() {
        transcriber.onAudioLevelUpdate = { [weak self] value in
            self?.level = value
        }
        transcriber.onTranscriptUpdate = { [weak self] text in
            guard let self, !text.isEmpty else { return }
            self.lastUserLine = text
        }
        if !isVoiceMuted {
            PracticeSound.playGreeting()
        }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            await speakCurrentBeat()
        }
    }

    func toggleMute() {
        isVoiceMuted.toggle()
        if isVoiceMuted {
            PracticeSound.stop()
            voice.stop()
            if phase == .speaking {
                phase = .ready
            }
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
        if phase == .speaking {
            voice.stop()
        }
        lastUserLine = clean
        Task { await advance(after: clean) }
    }

    func advanceWithoutReply() {
        guard phase != .finished else { return }
        voice.stop()
        Task {
            await advance(after: "Tried it quietly")
        }
    }

    func skipToWrapUp() {
        voice.stop()
        Task { await showWrapUp() }
    }

    func stop() {
        isActive = false
        PracticeSound.stop()
        voice.stop()
        transcriber.cancel()
        isRecording = false
        level = 0
    }

    // MARK: - Flow

    private func speakCurrentBeat() async {
        guard isActive else { return }
        let beat = currentBeat
        currentLine = beat.line
        lastUserLine = ""

        if isVoiceMuted {
            phase = .ready
            return
        }

        phase = .speaking
        await voice.speak(beat.line)
        guard isActive else { return }
        phase = .ready
    }

    private func advance(after answer: String) async {
        timeline.append("\(currentBeat.label): \(answer)")
        if beatIndex < beats.count - 1 {
            beatIndex += 1
            await speakCurrentBeat()
        } else {
            await showWrapUp()
        }
    }

    private func showWrapUp() async {
        guard isActive else { return }
        phase = .wrapUp
        currentLine = "That was a calm run-through. Take one small piece of that into real life whenever you're ready."
        if !isVoiceMuted {
            await voice.speak(currentLine)
        }
        guard isActive else { return }
        phase = .finished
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
