import SwiftUI
import FoundationModels

// A small in-memory store, like the app's score store. Holds responses in an array.
@MainActor
final class PlaygroundStore {
    static let shared = PlaygroundStore()
    var answers: [String] = []
    private init() {}
    func reset() { answers = [] }
    func add(_ text: String) { answers.append(text) }
}

// Tool argument with restrictions: anyOf limits the kind, range limits the score.
@Generable
struct StoreAnswerArgs {
    @Guide(description: "The answer text to store.")
    var text: String
    @Guide(description: "The kind of answer.", .anyOf(["story", "followup", "note"]))
    var kind: String
    @Guide(.range(0...3))
    var score: Int
}

// Tool that stores one response into the array.
struct StoreAnswerTool: Tool {
    var name: String { "storeAnswer" }
    var description: String { "Stores one answer with a kind and score into the array." }

    func call(arguments: StoreAnswerArgs) async throws -> String {
        let line = "\(arguments.kind): \(arguments.text) (score \(arguments.score))"
        await MainActor.run { PlaygroundStore.shared.add(line) }
        return "Stored."
    }
}

struct AFMToolCallingPlaygroundView: View {
    @State private var input = "I felt nervous but said hello."
    @State private var status = ""
    @State private var stored: [String] = []

    var body: some View {
        VStack(spacing: 16) {
            Text("AFM Tool Calling").font(.title2.bold())
            TextField("Answer", text: $input)
                .textFieldStyle(.roundedBorder)
            Button("Store via AFM") { Task { await run() } }
            Text(status).font(.caption)
            List(stored, id: \.self) { Text($0) }
            Spacer()
        }
        .padding()
    }

    func run() async {
        PlaygroundStore.shared.reset()
        status = "Running..."
        let tools: [any Tool] = [StoreAnswerTool()]
        _ = try? await AFM.runWithTools(
            tools,
            instructions: "Store the user's answer with storeAnswer using kind 'story' and a score 0-3, then say done.",
            prompt: "The user said: \(input)"
        )
        stored = PlaygroundStore.shared.answers
        status = "Done. Stored \(stored.count) answer(s)."
    }
}

#Preview {
    AFMToolCallingPlaygroundView()
}
