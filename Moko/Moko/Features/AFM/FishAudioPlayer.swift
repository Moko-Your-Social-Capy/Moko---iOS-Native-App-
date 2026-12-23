//
//  FishAudioPlayer.swift
//  Moko
//
//  Purpose: Plays Fish Audio streaming PCM bytes with AVAudioEngine, as in the AVTest notes.
//  Contents:
//    - FishAudioService: API key lookup, request, and streamed 16-bit mono PCM playback
//    - FishAudioError: simple error reasons
//
//  The service returns raw PCM bytes in the response body (44100 Hz, 16-bit LE, mono).
//  We play each 4096-byte chunk while the rest still arrives. One stream plays at a time.
//

import AVFoundation
import Foundation
import OSLog

// MARK: - Errors

enum FishAudioError: LocalizedError {
    case missingKey
    case badResponse(Int)
    case noAudio

    var errorDescription: String? {
        switch self {
        case .missingKey: return "Fish Audio key is missing."
        case .badResponse(let code): return "Fish Audio returned status \(code)."
        case .noAudio: return "Fish Audio returned no audio bytes."
        }
    }
}

// MARK: - Streaming player

@MainActor
final class FishAudioPlayer {

    // The audio engine and the node that plays the PCM chunks.
    private let engine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()

    // Counts buffers still playing. `playerNode.isPlaying` stays true after the audio ends.
    private var pendingBuffers = 0
    // Changes on every new stream or stop, so an old stream stops reading its bytes.
    private var streamID = 0
    // True after the engine and node started for the current stream.
    private var hasStartedPlayback = false
    // The PCM format of Fish Audio: 44100 Hz, mono, 16-bit samples converted to Float32.
    private let format = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: 44100,
        channels: 1,
        interleaved: false
    )

    init() {
        engine.attach(playerNode)
        if let format {
            engine.connect(playerNode, to: engine.mainMixerNode, format: format)
        }
    }

    /// True while at least one buffer is still playing.
    var isPlaying: Bool { hasStartedPlayback && pendingBuffers > 0 }

    /// Streams `text` as PCM bytes and plays them. Calls `onStart` when the first audio plays.
    func stream(text: String, voiceID: String, apiKey: String,
                onStart: @escaping @MainActor () -> Void) async throws {
        // Stop any older stream first; this one gets its own id.
        stop()
        streamID += 1
        let myID = streamID

        var request = URLRequest(url: URL(string: "https://api.fish.audio/v1/tts") ?? URL(fileURLWithPath: "/"))
        request.httpMethod = "POST"
        request.timeoutInterval = 8
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("s3-pro-free", forHTTPHeaderField: "model")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "text": text,
            "format": "pcm",
            "sample_rate": 44100,
            "latency": "balanced"
        ]
        if !voiceID.isEmpty { body["reference_id"] = voiceID }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        // Bytes arrive while the server speaks. We read them piece by piece.
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw FishAudioError.badResponse(0)
        }
        guard http.statusCode == 200 else {
            throw FishAudioError.badResponse(http.statusCode)
        }

        var pending: [UInt8] = []
        pending.reserveCapacity(8192)
        var didPlay = false

        for try await byte in bytes {
            if Task.isCancelled || myID != streamID { return }
            pending.append(byte)
            // 4096 bytes is an even count, so every chunk holds whole 16-bit samples.
            if pending.count >= 4096 {
                let chunk = Array(pending.prefix(4096))
                pending.removeFirst(4096)
                if schedule(chunk, myID: myID) {
                    if !didPlay {
                        didPlay = true
                        onStart()
                    }
                }
            }
        }

        // Flush the last partial chunk, keeping an even byte count for 16-bit samples.
        if pending.count >= 2, !Task.isCancelled, myID == streamID {
            let evenCount = pending.count - (pending.count % 2)
            if schedule(Array(pending.prefix(evenCount)), myID: myID), !didPlay {
                didPlay = true
                onStart()
            }
        }
        if !didPlay { throw FishAudioError.noAudio }
    }

    /// Stops playback and marks the current stream as old, so its reader stops.
    func stop() {
        streamID += 1
        playerNode.stop()
        if engine.isRunning { engine.stop() }
        pendingBuffers = 0
        hasStartedPlayback = false
    }

    /// Converts one Int16 LE chunk to a float buffer and schedules it. Returns true on success.
    private func schedule(_ chunk: [UInt8], myID: Int) -> Bool {
        let sampleCount = chunk.count / 2
        guard sampleCount > 0, let format,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sampleCount)),
              let channel = buffer.floatChannelData?[0] else { return false }
        buffer.frameLength = AVAudioFrameCount(sampleCount)

        // Rebuild each 16-bit little-endian sample as a float between -1 and 1.
        chunk.withUnsafeBytes { raw in
            for index in 0..<sampleCount {
                let lo = UInt16(raw[index * 2])
                let hi = UInt16(raw[index * 2 + 1])
                let value = Int16(bitPattern: lo | (hi << 8))
                channel[index] = Float(value) / 32768.0
            }
        }

        if !hasStartedPlayback {
            // Playback audio session: lets the coach voice play even with the silent switch on.
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try? session.setActive(true, options: .notifyOthersOnDeactivation)
            engine.prepare()
            do {
                try engine.start()
            } catch {
                Logger.audio.error("Fish Audio engine start failed: \(error.localizedDescription, privacy: .public)")
                return false
            }
            hasStartedPlayback = true
        }

        pendingBuffers += 1
        // The completion callback fires when this buffer has really been heard.
        playerNode.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                guard let self, myID == self.streamID else { return }
                self.pendingBuffers = max(0, self.pendingBuffers - 1)
            }
        }
        if !playerNode.isPlaying { playerNode.play() }
        return true
    }
}

// MARK: - Prefetch helpers

extension FishAudioPlayer {
    /// Downloads the full audio bytes for a text without playing them.
    static func fetchAudio(text: String, voiceID: String, apiKey: String) async throws -> Data {
        var request = URLRequest(url: URL(string: "https://api.fish.audio/v1/tts") ?? URL(fileURLWithPath: "/"))
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("s3-pro-free", forHTTPHeaderField: "model")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = [
            "text": text,
            "format": "pcm",
            "sample_rate": 44100,
            "latency": "balanced"
        ]
        if !voiceID.isEmpty { body["reference_id"] = voiceID }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw FishAudioError.badResponse((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
        }
        guard !data.isEmpty else { throw FishAudioError.noAudio }
        return data
    }

    /// Plays already-downloaded PCM bytes without any network call.
    func playCached(_ data: Data, onStart: @escaping @MainActor () -> Void) async {
        stop()
        streamID += 1
        let myID = streamID

        var pending: [UInt8] = Array(data)
        var didPlay = false
        // Feed in 4096-byte chunks, like the streaming path.
        while pending.count >= 4096 {
            if Task.isCancelled || myID != streamID { return }
            let chunk = Array(pending.prefix(4096))
            pending.removeFirst(4096)
            if schedule(chunk, myID: myID) {
                if !didPlay {
                    didPlay = true
                    onStart()
                }
            }
        }
        if pending.count >= 2, !Task.isCancelled, myID == streamID {
            let evenCount = pending.count - (pending.count % 2)
            if schedule(Array(pending.prefix(evenCount)), myID: myID), !didPlay {
                didPlay = true
                onStart()
            }
        }
        if !didPlay { /* no audio */ }
    }
}


// MARK: - Key lookup

enum FishAudioService {
    /// The API key from the scheme environment or Info.plist. Never put it in source code.
    static var apiKey: String? {
        value(for: "FISH_API_KEY")
    }

    /// The environment variable that holds the voice id for a tone.
    /// Calm: FISH_VOICE_CALM, Warm: FISH_VOICE_WARM, Playful: FISH_VOICE_PLAYFUL, Direct: FISH_VOICE_DIRECT.
    static func voiceVariableName(for tone: CoachTone) -> String {
        "FISH_VOICE_\(tone.rawValue.uppercased())"
    }

    /// The voice id for a tone from the environment or Info.plist.
    /// It checks the tone variable first, then FISH_VOICE_ID, then returns empty for the server default.
    static func voiceID(for tone: CoachTone) -> String {
        if let own = value(for: voiceVariableName(for: tone)) { return own }
        return value(for: "FISH_VOICE_ID") ?? ""
    }

    /// Reads a setting from the scheme environment first, then Info.plist. Returns nil if empty.
    private static func value(for key: String) -> String? {
        let env = ProcessInfo.processInfo.environment[key]
        if let env, !env.isEmpty { return env }
        let plist = Bundle.main.object(forInfoDictionaryKey: key) as? String
        if let plist, !plist.isEmpty { return plist }
        return nil
    }
}
