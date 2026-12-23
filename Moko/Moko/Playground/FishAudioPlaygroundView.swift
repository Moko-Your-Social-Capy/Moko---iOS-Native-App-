import SwiftUI

struct FishAudioPlaygroundView: View {
    @State private var text = "Hello, I am Moko."
    @State private var isPlaying = false
    @State private var status = ""

    var body: some View {
        VStack(spacing: 16) {
            Text("Fish Audio Playground").font(.title2.bold())
            TextField("Text", text: $text)
                .textFieldStyle(.roundedBorder)
            Button(isPlaying ? "Playing..." : "Play") {
                Task { await play() }
            }
            .disabled(isPlaying)
            Text(status).font(.caption)
            Spacer()
        }
        .padding()
    }

    func play() async {
        guard let key = FishAudioService.apiKey else {
            status = "No FISH_API_KEY set"
            return
        }
        isPlaying = true
        status = "Streaming..."
        let player = FishAudioPlayer()
        let voice = FishAudioService.voiceID(for: .calm)
        do {
            try await player.stream(text: text, voiceID: voice, apiKey: key) {
                status = "Started playing"
            }
            status = "Done"
        } catch {
            status = error.localizedDescription
        }
        isPlaying = false
    }
}

#Preview {
    FishAudioPlaygroundView()
}
