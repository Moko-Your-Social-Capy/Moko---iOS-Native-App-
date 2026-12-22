//
//  Coach.swift
//  Moko
//
//  Live microphone recording and the success sound used by the debrief.
//  The coaching logic lives in Features/AFM.
//

import AVFoundation
import Foundation
import OSLog
import QuartzCore
import Speech
import SwiftUI

// ==========================================================================
// MARK: - AudioTranscriber
// ==========================================================================


// MARK: - Errors

enum AudioTranscriberError: LocalizedError {
    case engineFailed(String)
    case recognizerUnavailable

    var errorDescription: String? {
        switch self {
        case .engineFailed(let message):
            return "Audio engine error: \(message)"
        case .recognizerUnavailable:
            return "Speech recognition is currently unavailable."
        }
    }
}

// MARK: - Transcriber

@MainActor
final class AudioTranscriber {

    // MARK: Callbacks (called on the main actor)

    /// Called when the final transcript is ready after recording stops.
    var onTranscriptUpdate: ((String) -> Void)?
    /// Called with the current loudness (0.08...1.0) about 10 times a second.
    var onAudioLevelUpdate: ((Double) -> Void)?
    /// Called once per second with the elapsed recording time in seconds.
    var onTimerTick: ((Int) -> Void)?

    // MARK: State

    private(set) var isRecording = false
    /// The most recent final transcript.
    private(set) var latestTranscript = ""

    // MARK: Private

    // The file recorder. It writes a temporary WAV file with linear PCM.
    private var recorder: AVAudioRecorder?
    // The temporary WAV file path, read by the speech analyzer after stop.
    private var recordingURL: URL?
    // Drives the meter and the elapsed time while recording.
    private var timerTask: Task<Void, Never>?

    // MARK: Start

    /// Opens the microphone and starts recording to a temporary WAV file.
    func start() async throws {
        guard !isRecording else { return }

        // Play and record lets us use the mic and still play coach audio later.
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .measurement,
            options: [.duckOthers, .defaultToSpeaker, .allowBluetooth]
        )
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        // A fresh file for this answer, so old audio never mixes in.
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("moko-debrief-\(UUID().uuidString).wav")

        // 44100 Hz, two channels, 16-bit linear PCM, as in the AVTest notes.
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 44100.0,
            AVNumberOfChannelsKey: 2,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]

        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.isMeteringEnabled = true
        recorder.prepareToRecord()
        guard recorder.record() else {
            throw AudioTranscriberError.engineFailed("The voice recorder could not start.")
        }

        self.recorder = recorder
        self.recordingURL = url
        isRecording = true
        latestTranscript = ""

        // Update the waveform 10 times a second and the timer once a second.
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            var ticks = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, !Task.isCancelled, self.isRecording else { break }
                self.recorder?.updateMeters()
                // Turn dB (-160...0) into a friendly 0.08...1.0 level.
                let db = Double(self.recorder?.averagePower(forChannel: 0) ?? -60)
                let level = min(1.0, max(0.08, (db + 50) / 50))
                self.onAudioLevelUpdate?(level)
                ticks += 1
                if ticks % 10 == 0 {
                    self.onTimerTick?(ticks / 10)
                }
            }
        }
    }

    // MARK: Stop

    /// Stops recording, transcribes the file, and returns the text.
    func stop() async -> String {
        guard isRecording else {
            return latestTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        timerTask?.cancel()
        timerTask = nil
        isRecording = false

        recorder?.stop()
        recorder = nil
        let url = recordingURL
        recordingURL = nil

        defer {
            // Remove the temporary audio after we read it.
            if let url { try? FileManager.default.removeItem(at: url) }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }

        // A very fast tap can leave an empty file. Skip it instead of failing.
        guard let url,
              let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber,
              size.intValue > 44 else {
            return ""
        }

        var text = ""
        do {
            text = try await transcribeFile(at: url)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            Logger.audio.error("SpeechAnalyzer failed: \(error.localizedDescription, privacy: .public)")
        }

        // The simulator has no SpeechAnalyzer model. Use SFSpeechRecognizer there.
        if text.isEmpty {
            text = await transcribeWithSFSpeech(at: url)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        latestTranscript = text
        if !text.isEmpty { onTranscriptUpdate?(text) }
        return text
    }

    // MARK: Fallback transcription

    // True after the fallback request has resumed its continuation once.
    private var fallbackDone = false

    /// Transcribes a WAV file with the older SFSpeechRecognizer, for devices and
    /// the simulator where SpeechTranscriber is not available.
    private func transcribeWithSFSpeech(at url: URL) async -> String {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else { return "" }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable else {
            Logger.audio.error("SFSpeechRecognizer is not available.")
            return ""
        }

        let request = SFSpeechURLRecognitionRequest(url: url)
        request.shouldReportPartialResults = false
        request.requiresOnDeviceRecognition = false
        fallbackDone = false

        return await withCheckedContinuation { continuation in
            recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self, !self.fallbackDone else { return }
                    if let result, result.isFinal {
                        self.fallbackDone = true
                        continuation.resume(returning: result.bestTranscription.formattedString)
                    } else if let error {
                        Logger.audio.error("SFSpeechRecognizer failed: \(error.localizedDescription, privacy: .public)")
                        self.fallbackDone = true
                        continuation.resume(returning: "")
                    }
                }
            }
        }
    }

    // MARK: Cancel

    /// Stops recording and throws away the audio and transcript.
    func cancel() {
        timerTask?.cancel()
        timerTask = nil
        isRecording = false

        recorder?.stop()
        recorder = nil
        if let url = recordingURL {
            try? FileManager.default.removeItem(at: url)
        }
        recordingURL = nil
        latestTranscript = ""
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Transcription

    /// Transcribes a recorded WAV file with the new SpeechAnalyzer API.
    private func transcribeFile(at url: URL) async throws -> String {
        guard SpeechTranscriber.isAvailable else {
            Logger.audio.error("SpeechTranscriber is not available on this device.")
            throw AudioTranscriberError.recognizerUnavailable
        }

        // Use the phone's language when Apple supports it, else US English.
        let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
            ?? Locale(identifier: "en-US")
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)

        // Download the speech model once if the phone does not have it yet.
        if await AssetInventory.status(forModules: [transcriber]) != .installed,
           let request = try? await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])

        // Collect results in a task that runs while the file is analyzed.
        let collect = Task {
            var text = ""
            for try await result in transcriber.results where result.isFinal {
                text += String(result.text.characters)
            }
            return text
        }

        // Open the WAV file and send it through the analyzer.
        let audioFile = try AVAudioFile(forReading: url)
        if let last = try await analyzer.analyzeSequence(from: audioFile) {
            try await analyzer.finalizeAndFinish(through: last)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await collect.value
    }
}

// ==========================================================================
// MARK: - DebriefSoundPlayer
// ==========================================================================


/// Shared player for the debrief-completion sound bundled in Assets.xcassets.
final class DebriefSoundPlayer {
    static let shared = DebriefSoundPlayer()

    private var player: AVAudioPlayer?

    private init() {}

    /// Play the bundled `google-pay-success.mp3` once. Safe to call from any thread.
    func playSuccess() {
        guard let url = Self.soundURL else { return }
        do {
            // Create a fresh player each time so rapid repeats don't cut each other off.
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            player.play()
            self.player = player  // keep it alive until playback finishes
        } catch {
            Logger.audio.error("Failed to play success sound: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Location of `google-pay-success.mp3` inside the app bundle.
    private static var soundURL: URL? {
        // The mp3 lives in Assets.xcassets/google-pay-success.dataset/. Try the
        // direct resource name first, then fall back to the dataset folder path.
        if let url = Bundle.main.url(forResource: "google-pay-success", withExtension: "mp3") {
            return url
        }
        if let url = Bundle.main.url(
            forResource: "google-pay-success",
            withExtension: "mp3",
            subdirectory: "google-pay-success.dataset"
        ) {
            return url
        }
        return nil
    }
}
