// MokoServices.swift
// Glue between the app and AFM:
//   1) Onboarding: deterministic scoring (the AFM insight copy lives in MokoAFM/ReflectionView)
//   2) Quest cards (custom + daily) – AFM writes title/scene/who/goal, app owns difficulty + category image
//   (The debrief lives in DebriefBrain.swift, DebriefPrompts.swift and AFMDebriefCoach.swift.)

import Foundation

// MARK: 1) ONBOARDING

/// One onboarding answer, ready for scoring.
struct OnboardingScoredAnswer: Codable, Equatable, Sendable {
    let questionID: Int   // 1...8
    let yes: Bool         // every question is phrased so that "yes" = the harder behavior
}

/// The four social stats, each 0–100.
struct StatScores: Codable, Equatable, Sendable {
    var courage = 0, clarity = 0, presence = 0, warmth = 0

    /// Lets code read or write a stat by name, e.g. `scores[.warmth] = 70`.
    subscript(_ stat: Stat) -> Int {
        get {
            switch stat {
            case .courage: return courage
            case .clarity: return clarity
            case .presence: return presence
            case .warmth: return warmth
            }
        }
        set {
            switch stat {
            case .courage: courage = newValue
            case .clarity: clarity = newValue
            case .presence: presence = newValue
            case .warmth: warmth = newValue
            }
        }
    }

    init(courage: Int = 0, clarity: Int = 0, presence: Int = 0, warmth: Int = 0) {
        self.courage = courage
        self.clarity = clarity
        self.presence = presence
        self.warmth = warmth
    }

    func makeInsightsModel(date: Date = .now) -> InsightsModel {
        InsightsModel(courage: courage, clarity: clarity, presence: presence, warmth: warmth, date: date)
    }
}

/// Which "band" a score falls into: 70+ strength, 50–69 steady, below 50 growth.
enum Band {
    case strength, steady, growth
    init(score: Int) { self = score >= 70 ? .strength : (score >= 50 ? .steady : .growth) }
}

/// Turns the 8 yes/no onboarding answers into starting stat scores. No AI involved.
enum OnboardingScoring {
    /// Which stat a question affects, and how much (1.0 = main stat, 0.4 = side stat).
    struct Tag { let stat: Stat; let weight: Double }

    /// From "Moko — Onboarding Item Tagging". Primary = 1.0, secondary = 0.4.
    /// Q8 is only a tentative Presence item in the doc, so it counts 0.6 there until validated/reworded.
    static let tags: [Int: [Tag]] = [
        1: [.init(stat: .warmth, weight: 1),   .init(stat: .courage, weight: 0.4)],
        2: [.init(stat: .warmth, weight: 1),   .init(stat: .courage, weight: 0.4)],
        3: [.init(stat: .courage, weight: 1),  .init(stat: .clarity, weight: 0.4)],
        4: [.init(stat: .courage, weight: 1)],
        5: [.init(stat: .clarity, weight: 1),  .init(stat: .courage, weight: 0.4)],
        6: [.init(stat: .clarity, weight: 1),  .init(stat: .courage, weight: 0.4)],
        7: [.init(stat: .presence, weight: 1), .init(stat: .clarity, weight: 0.4)],
        8: [.init(stat: .presence, weight: 0.6), .init(stat: .courage, weight: 0.4), .init(stat: .clarity, weight: 0.4)],
    ]

    /// Baseline range: a self-report should never land on a hard 0 or 100.
    static let minScore = 25.0, maxScore = 90.0

    /// For each stat: add up the weight of every question tagged with it (`possible`),
    /// and the weight of the ones answered "yes" (`lost`). More "yes" → lower score,
    /// always inside `minScore...maxScore`.
    static func scores(from answers: [OnboardingScoredAnswer]) -> StatScores {
        let yes = Set(answers.filter { $0.yes }.map { $0.questionID })
        var result = StatScores()
        for stat in Stat.allCases {
            var possible = 0.0, lost = 0.0
            for (q, ts) in tags {
                for t in ts where t.stat == stat {
                    possible += t.weight
                    if yes.contains(q) { lost += t.weight }
                }
            }
            let ratio = possible > 0 ? lost / possible : 0
            result[stat] = Int((maxScore - ratio * (maxScore - minScore)).rounded())
        }
        return result
    }

    /// Convenience overload accepting the app's existing `[Int: OnboardingAnswer]` map.
    static func scores(from answers: [Int: OnboardingAnswer]) -> StatScores {
        let list = answers.map { OnboardingScoredAnswer(questionID: $0.key, yes: $0.value == .yes) }
        return scores(from: list)
    }
}

// ═══════════════════════════════════════════════════════════════
// MARK: 2) QUEST CARDS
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
