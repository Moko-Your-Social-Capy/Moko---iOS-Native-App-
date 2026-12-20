// MokoServices.swift
// Glue between the app and AFM:
//   Quest cards (custom + daily) – AFM writes title/scene/who/goal, app owns difficulty + category image
//   (All scoring lives in Scoring.swift; debrief language lives in DebriefBrain.swift and DebriefPrompts.swift.)

import Foundation

// ═══════════════════════════════════════════════════════════════
// MARK: QUEST CARDS
// ═══════════════════════════════════════════════════════════════

/// What the user typed when creating a custom quest.
struct CustomQuestInput: Sendable {
    var title: String
    var notes: String
    var category: QuestCategory   // drives the card image (app-side, not AFM)
    var difficulty: Difficulty    // chosen by the user (not AFM)
    var date: Date                // the day of the real event

    init(title: String, notes: String, category: QuestCategory, difficulty: Difficulty, date: Date) {
        self.title = title
        self.notes = notes
        self.category = category
        self.difficulty = difficulty
        self.date = date
    }

}

/// The text shown on a mission card.
struct QuestCard: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var templateID: String        // links the card to its Mission Bank entry → follow-up questions at debrief time
    var category: QuestCategory
    var difficulty: Difficulty
    var title: String
    var scene: String
    var who: String
    var goal: String
    var isInvented = false        // true when AFM wrote a brand-new situation (vs. rewording a bank one)
}

@MainActor
enum QuestCardService {

    // Custom quest → matched bank template + card
    static func customCard(_ quest: CustomQuestInput) async -> (card: QuestCard, template: MissionTemplate) {
        let template = await closestTemplate(title: quest.title, notes: quest.notes, category: quest.category)
        let seed = CardSeed(userTitle: quest.title, userNotes: quest.notes.trimmingCharacters(in: .whitespacesAndNewlines),
                            template: template, difficulty: quest.difficulty)
        return (await makeCard(seed), template)
    }

    // Quest library items need no AFM for the card: the bank text is already final.
    static func libraryCard(_ t: MissionTemplate) -> QuestCard {
        QuestCard(templateID: t.id, category: t.category, difficulty: t.difficulty,
                  title: t.title, scene: t.scene, who: t.who, goal: t.goal)
    }

    // MARK: internals

    /// The bank situation that trains the same social move as the user's quest. AFM names the move
    /// (a closed choice), Swift picks the situation; without AFM, the closest by words is used.
    private static func closestTemplate(title: String, notes: String, category: QuestCategory) async -> MissionTemplate {
        if let choice = try? await AFM.generate(
            SocialMoveChoice.self,
            instructions: QuestPrompts.moveInstructions,
            prompt: QuestPrompts.movePrompt(title: title, notes: notes),
            temperature: 0.1
        ), let template = MissionBank.template(for: choice.move, category: category) {
            return template
        }
        return MissionBank.closestTemplate(title: title, text: notes, category: category)
    }

    /// A goal speaks to the user, but it is often copied from their own words:
    /// "Ask Dad to help fix my bike" → "Ask Dad to help fix your bike".
    static func secondPerson(_ text: String) -> String {
        let swaps = ["i'm": "you're", "i've": "you've", "i'll": "you'll", "i": "you", "me": "you",
                     "my": "your", "mine": "yours", "myself": "yourself"]
        var result = ""
        var word = ""
        func flush() {
            if let swap = swaps[word.lowercased()] {
                result += word.first?.isUppercase == true && result.isEmpty ? swap.prefix(1).uppercased() + swap.dropFirst() : swap
            } else {
                result += word
            }
            word = ""
        }
        for ch in text {
            if ch.isLetter || ch == "'" || ch == "’" { word.append(ch == "’" ? "'" : ch) } else { flush(); result.append(ch) }
        }
        flush()
        return result
    }

    /// Builds the card from the user's own words first (the fallback), then lets AFM fill in each
    /// field only if its version passes the checks. The title is always the user's.
    private static func makeCard(_ seed: CardSeed) async -> QuestCard {
        let t = seed.template
        let title = seed.userTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        // Plain fallbacks from the user's words. The bank situation's own scene and people are
        // never used here: they belong to a different story.
        var card = QuestCard(templateID: t.id, category: t.category, difficulty: seed.difficulty,
                             title: title.isEmpty ? t.title : title,
                             scene: seed.userNotes.isEmpty ? "A real moment coming up: \(title)." : seed.userNotes,
                             who: "You and the people involved.",
                             goal: title.isEmpty ? t.goal : secondPerson("\(title)."))

        guard let g = try? await AFM.generate(
            QuestCardText.self,
            instructions: QuestPrompts.cardInstructions,
            prompt: QuestPrompts.cardPrompt(seed),
            temperature: 0.4
        ) else { return card }

        // Returns the trimmed text, or nil if it is empty or longer than `max` characters.
        func ok(_ s: String, max: Int) -> String? {
            let v = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return (!v.isEmpty && v.count <= max) ? v : nil
        }
        // "speak clearly about it" → "Speak clearly about it."
        func sentence(_ s: String) -> String {
            let v = s.prefix(1).uppercased() + s.dropFirst()
            return ".!?".contains(v.last ?? ".") ? v : v + "."
        }
        if let v = ok(g.scene, max: 220) { card.scene = sentence(v) }
        if let v = ok(g.who, max: 60) { card.who = v.prefix(1).uppercased() + v.dropFirst() }
        // One action: one sentence, no "then", a sensible length.
        if let v = ok(g.goal, max: 200),
           v.filter({ ".!?".contains($0) }).count <= 1,
           !v.lowercased().contains(" then "),
           (4...25).contains(v.split(separator: " ").count) {
            card.goal = secondPerson(v)
        }
        return card
    }
}
