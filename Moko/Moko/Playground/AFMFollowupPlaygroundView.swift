import SwiftUI
import FoundationModels

@Generable
struct ClarifyReply {
    @Guide(description: "One short clarifying question based on the stored answers.")
    var question: String
}

struct AFMFollowupPlaygroundView: View {
    @State private var answers: [String] = ["I said hello.", "I felt nervous."]
    @State private var question = ""
    @State private var isRunning = false

    var body: some View {
        VStack(spacing: 16) {
            Text("AFM Follow-up").font(.title2.bold())
            ForEach(answers, id: \.self) { Text($0) }
            Button(isRunning ? "Running..." : "Clarify") { Task { await run() } }
                .disabled(isRunning)
            if !question.isEmpty { Text(question).padding() }
            Spacer()
        }
        .padding()
    }

    func run() async {
        isRunning = true
        question = ""
        let stored = answers.joined(separator: "\n")
        if let result = try? await AFM.generate(
            ClarifyReply.self,
            instructions: "You ask one short clarifying question about the stored answers. Keep it kind.",
            prompt: "Stored answers:\n\(stored)\nAsk one clarifying question."
        ) {
            question = result.question
        } else {
            question = "Could not generate. AFM unavailable?"
        }
        isRunning = false
    }
}

#Preview {
    AFMFollowupPlaygroundView()
}
