import SwiftUI
import FoundationModels

@Generable
struct PlaygroundReply {
    @Guide(description: "A short friendly reply, one or two sentences.")
    var text: String
}

struct AFMPlaygroundView: View {
    @State private var prompt = "Say hi to Moko"
    @State private var reply = ""
    @State private var isRunning = false
    @State private var errorText = ""

    var body: some View {
        VStack(spacing: 16) {
            Text("AFM Playground").font(.title2.bold())
            TextField("Prompt", text: $prompt)
                .textFieldStyle(.roundedBorder)
            Button(isRunning ? "Running..." : "Generate") {
                Task { await run() }
            }
            .disabled(isRunning)
            if !reply.isEmpty { Text(reply).padding() }
            if !errorText.isEmpty { Text(errorText).foregroundStyle(.red) }
            Spacer()
        }
        .padding()
    }

    func run() async {
        isRunning = true
        errorText = ""
        reply = ""
        do {
            let result = try await AFM.generate(
                PlaygroundReply.self,
                instructions: "You are Moko, a friendly capybara coach. Keep it short.",
                prompt: prompt
            )
            reply = result.text
        } catch {
            errorText = error.localizedDescription
        }
        isRunning = false
    }
}

#Preview {
    AFMPlaygroundView()
}
