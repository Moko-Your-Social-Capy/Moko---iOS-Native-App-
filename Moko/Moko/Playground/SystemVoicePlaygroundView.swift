import SwiftUI
import AVFoundation

struct SystemVoicePlaygroundView: View {
    @State private var text = "Hello, I am Moko."
    @State private var isSpeaking = false

    var body: some View {
        VStack(spacing: 16) {
            Text("System Voice Playground").font(.title2.bold())
            TextField("Text", text: $text)
                .textFieldStyle(.roundedBorder)
            Button(isSpeaking ? "Speaking..." : "Speak") {
                speak()
            }
            Spacer()
        }
        .padding()
    }

    func speak() {
        let synth = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        synth.speak(utterance)
        isSpeaking = true
        Task {
            while synth.isSpeaking { try? await Task.sleep(for: .milliseconds(100)) }
            isSpeaking = false
        }
    }
}

#Preview {
    SystemVoicePlaygroundView()
}
