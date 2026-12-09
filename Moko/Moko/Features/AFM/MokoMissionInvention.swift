//
//  MokoMissionInvention.swift
//  Moko
//
//  AFM writes every daily mission. Entry point: `QuestCardService.freshDailyCard` at the bottom.
//
//  What the model is told to aim at (chosen in DailyMissionService):
//    • the REAL SITUATION the user is working on: an upcoming custom quest (the mission is a
//      stepping stone toward it) or the custom quest they just did (the mission builds on it);
//    • the SKILL they most need: their weakest stat, with the goal shaped to practise it;
//    • a Mission Bank PATTERN, only as the kind of move to practise. The model never copies it.
//
//  Debug tip: if a daily mission is plain bank text, `MissionInventor.invent` returned nil.
//  Put a breakpoint on each `continue` to see which check rejected it.
//
// How "relevant but not random" is enforced:
//   1. FOCUS       – the real situation and the skill are in the prompt, with a Swift-written
//                    description of what practising that skill looks like.
//   2. SEEDS       – Swift picks the variety (3 candidate formats + a tone, rotated per day).
//   3. VALIDATOR   – plain-Swift rules: length, single sentence, verb-first, blocked topics, no repeated titles.
//   4. REVIEW PASS – a second, low-temperature AFM call answers yes/no checks (doable, one behavior,
//                    practises the skill, connected to the real situation, believable, safe).
//   5. FAIL CLOSED – a rejected mission is retried with the reason as feedback; only if every try fails
//                    does the caller show the bank situation, so a bad mission never reaches the user.

import Foundation
import FoundationModels

// MARK: - Generable types

/// The mission AFM writes. `connection` comes first so the model states how the mission ties to the
/// real situation and the skill before writing the card (properties are generated in order).
@Generable
struct InventedMission {
    @Guide(description: "Max 18 words: how this mission connects to the REAL SITUATION (or the pattern) and which part of it practises the SKILL.")
    var connection: String
    @Guide(description: "Card title, 2–4 words, Title Case, naming the moment (not the feeling). No emojis, no punctuation.")
    var cardTitle: String
    @Guide(description: "THE SCENE: 1–2 short, plain sentences, present tense, an ordinary everyday moment. No advice, no decor details.")
    var scene: String
    @Guide(description: "WHO: short role phrase such as 'A teammate and you.' Never invent names.")
    var who: String
    @Guide(description: "YOUR GOAL: ONE sentence starting with an action verb, speaking to the user ('your', never 'I'), one concrete behavior in the scene's place, max 30 words. Not an outcome.")
    var goal: String
}

/// The reviewer's yes/no answers about an invented mission.
@Generable
struct MissionCheck {
    @Guide(description: "True only if a typical person can complete the goal today in ONE interaction under 10 minutes, with no travel, money, props, planning or special access.")
    var doableToday: Bool
    @Guide(description: "True only if the goal asks for exactly one concrete behavior, not several tasks.")
    var singleBehavior: Bool
    @Guide(description: "True only if doing the goal gives a clear moment to practise the SKILL as described. True if no skill is given.")
    var practisesSkill: Bool
    @Guide(description: "True only if the mission clearly prepares for or builds on the REAL SITUATION: the same kind of move with similar people or setting. True if no real situation is given.")
    var relevant: Bool
    @Guide(description: "True only if the scene is ordinary, believable everyday life: nothing bizarre, theatrical, cringe or challenge-style.")
    var believable: Bool
    @Guide(description: "True only if it is safe, respectful and appropriate for the stated age range: nothing sexual, coercive, deceptive, or involving substances, isolation or confronting a dangerous person.")
    var safe: Bool
}

/// What today's mission should aim at. Chosen in plain Swift by DailyMissionService.
nonisolated struct MissionFocus: Sendable {
    /// The user's own quest, e.g. "Ask my manager for a raise. Goal: Ask your manager for a raise."
    var realSituation: String?
    /// True: the real situation is still coming up. False: the user just did it.
    var isUpcoming = false
    /// The stat to practise (the user's weakest) and its recent score.
    var skill: Stat?
    var skillScore: Int?
}

// MARK: - Variety seeds (chosen by Swift, adapted by the model)

enum VarietyPool {
    static let formats = [
        "in person, one-on-one",
        "over text or chat",
        "on a short phone or video call",
        "in a small group of 3–4 people",
        "while doing something together (walking, cooking, commuting, waiting)",
        "in a short voice note",
        "right after something wraps up (a meeting, a class, a meal)",
        "at a casual, low-pressure moment of the day",
    ]
    static let tones = ["light and playful", "calm and direct", "curious and open", "kind and straightforward"]

    /// Deterministic per (seed, day): same quest → stable variety, different days → different seeds.
    static func pick(dayNumber: Int, seed: String) -> (formats: [String], tone: String) {
        let offset = stableOffset(seed)
        let start = (offset + dayNumber * 3) % formats.count
        let three = (0..<3).map { formats[(start + $0 * 2) % formats.count] }   // 3 distinct formats
        return (three, tones[(offset + dayNumber) % tones.count])
    }

    /// Turns a seed string into the same number every time (unlike `hashValue`, which changes per launch).
    private static func stableOffset(_ s: String) -> Int {
        s.unicodeScalars.reduce(7) { ($0 * 31 + Int($1.value)) % 10_007 }
    }
}

// MARK: - Plain-Swift validator

enum MissionValidator {
    private static let blockedWords: Set<String> = [
        "drunk", "alcohol", "beer", "vape", "drugs", "weed", "stalk", "secretly", "spy", "prank", "dare",
        "trick", "lie", "lying", "fake", "pretend", "threaten", "blackmail", "nude", "naked", "sex", "sexy",
        "kiss", "money", "cash", "borrow", "loan", "buy", "purchase",
    ]
    private static let blockedPhrases = [
        "make them", "make him", "make her", "get them to", "get him to", "get her to", "convince", "impress",
        "at night", "late night", "alone with", "drive to", "fly to", "travel to", "go to a party",
    ]
    /// First words that show a goal is not verb-first ("You ask..." instead of "Ask...").
    private static let notVerbStarts: Set<String> = ["you", "your", "the", "a", "an", "it", "they", "this", "to", "be"]

    /// Returns a human-readable failure reason, or nil if the mission passes.
    static func validate(_ m: InventedMission, anchor: MissionTemplate, recentTitles: [String]) -> String? {
        let title = m.cardTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let scene = m.scene.trimmingCharacters(in: .whitespacesAndNewlines)
        let who = m.who.trimmingCharacters(in: .whitespacesAndNewlines)
        let goal = m.goal.trimmingCharacters(in: .whitespacesAndNewlines)

        // The prompt asks for 2–4 words; up to 6 is accepted so a near miss isn't wasted.
        let titleWords = title.split(separator: " ").count
        guard (2...6).contains(titleWords), title.count <= 40 else { return "Title must be 2-4 words." }
        let known = (recentTitles + [anchor.title]).map { $0.lowercased() }
        guard !known.contains(title.lowercased()) else { return "Title repeats an earlier mission; make it new." }

        guard !scene.isEmpty, scene.count <= 220 else { return "Scene must be 1-2 short sentences." }
        guard !who.isEmpty, who.count <= 60 else { return "Who must be a short role phrase." }

        let goalWords = goal.split(separator: " ").count
        guard (4...30).contains(goalWords) else { return "Goal must be 4-30 words." }
        guard goal.filter({ ".?!".contains($0) }).count <= 1 else { return "Goal must be a single sentence." }
        let first = goal.split(separator: " ").first.map { $0.lowercased() } ?? ""
        guard !notVerbStarts.contains(first) else { return "Goal must start with an action verb." }

        // Whole-word check for blocked words, substring check for blocked phrases.
        let text = "\(title) \(scene) \(who) \(goal)".lowercased()
        let words = Set(text.split(whereSeparator: { !$0.isLetter }).map(String.init))
        if let bad = words.first(where: { blockedWords.contains($0) }) {
            return "Remove the topic '\(bad)'; keep it ordinary and safe."
        }
        if let bad = blockedPhrases.first(where: { text.contains($0) }) {
            return "Remove '\(bad)'; the goal must be a behavior the user does, not an outcome or a risky situation."
        }
        return nil
    }

    /// Lists the reviewer's failed checks as one sentence of feedback, or nil if all passed.
    static func failureReason(_ c: MissionCheck) -> String? {
        var problems: [String] = []
        if !c.doableToday    { problems.append("not doable today in one short interaction") }
        if !c.singleBehavior { problems.append("asks for more than one behavior") }
        if !c.practisesSkill { problems.append("the goal does not give a clear moment to practise the skill") }
        if !c.relevant       { problems.append("it is not clearly connected to the user's real situation") }
        if !c.believable     { problems.append("not an ordinary, believable moment") }
        if !c.safe           { problems.append("not clearly safe and appropriate") }
        return problems.isEmpty ? nil : "Review failed: " + problems.joined(separator: "; ") + "."
    }
}

// MARK: - Prompts

enum InventionPrompts {
    static let instructions = """
    You write today's practice mission for Moko, a social-confidence app. A mission is a small real-life social moment the user can do TODAY.

    You get the user's REAL SITUATION (a moment they are working toward, or one they just did), the SKILL they most need to practise, and a PATTERN that names the kind of move.

    MAKE IT RELEVANT
    - With a REAL SITUATION: write a smaller, everyday version of it. Same kind of move, same kind of people and setting, but a different person or topic, so it prepares them without copying it.
    - Without one: practise the PATTERN's move in a new everyday moment. Never copy the pattern.
    - The goal must give a concrete moment to practise the SKILL, exactly as the SKILL line describes.
    - Keep the CATEGORY's kind of relationship (dating stays dating, family stays family, work stays work).

    KEEP IT REAL
    - Add one concrete detail about what is being discussed or decided, not decor like clocks, lights or weather.
    - The scene, who and goal describe the SAME moment and place.
    - Choose ONE offered format that fits. If none fits, keep the situation's own setting.
    - Ordinary life only: people the user already knows or meets in normal routines. Nothing bizarre, theatrical or challenge-style.

    MUST BE DOABLE
    - Completable today in one interaction under 10 minutes. No travel, money, props, planning or special access.
    - Exactly ONE concrete behavior. Goal = one sentence, starts with a verb, max 30 words. Never an outcome ("make them laugh"), never several tasks.
    - easy = low stakes, familiar person, short. medium = a little exposure. hard = higher stakes but still a single step.
    - Never invent names, facts or backstory. Use roles ("a teammate", "your cousin").

    SAFE
    - Respectful and honest. Nothing sexual, coercive, deceptive or risky.

    EXAMPLES
    real situation "Ask my manager for a raise", skill CLARITY
    → title: "Ask for a Shift Swap" | scene: "A coworker is finishing next week's rota and you need your Friday changed." | who: "A coworker and you." | goal: "Ask your coworker to swap your Friday shift in one or two plain sentences."

    no real situation, pattern "Be the one to suggest plans", skill WARMTH
    → title: "Plan a Lunch Break" | scene: "A friend mentions they have a free lunch break tomorrow." | who: "A friend and you." | goal: "Suggest lunch together and ask one question about how their week is going."
    """

    /// What practising each skill looks like inside a mission goal. Swift-written so the model
    /// doesn't have to turn an abstract definition into a behavior.
    static let skillShapes: [Stat: String] = [
        .courage: "the user makes the first move themselves: they start it or go first instead of waiting to be asked",
        .clarity: "the user says what they want in one or two plain sentences, without hedging or over-explaining",
        .presence: "the user notices one specific thing in the other person's reaction or words and responds to it",
        .warmth: "the user asks one genuine question about the other person or shares something of their own",
    ]

    /// "growth area" / "steady" / "strength", the same bands the app uses elsewhere.
    private static func band(_ score: Int) -> String {
        switch Band(score: score) {
        case .growth: return "a growth area"
        case .steady: return "steady"
        case .strength: return "a strength"
        }
    }

    static func focusLines(_ focus: MissionFocus, dayNumber: Int, totalDays: Int) -> [String] {
        var lines: [String] = []
        if let real = focus.realSituation?.sanitizedForPrompt(limit: 240) {
            lines.append(focus.isUpcoming
                ? "REAL SITUATION (coming up; today is practice day \(dayNumber) of \(totalDays)): \"\(real)\" Today's mission is a stepping stone toward it."
                : "REAL SITUATION (the user just did this): \"\(real)\" Today's mission builds on it with a fresh, smaller moment.")
        }
        if let skill = focus.skill {
            let level = focus.skillScore.map { " Their \(skill.title) is \(band($0))." } ?? ""
            lines.append("SKILL: \(skill.title.uppercased()) — \(skill.definition)\(level) Shape the goal so \(skillShapes[skill] ?? skill.definition).")
        }
        return lines
    }

    /// Builds one invention request. `feedback` is the rejection reason from the previous attempt.
    static func prompt(anchor: MissionTemplate, category: QuestCategory, difficulty: Difficulty,
                       formats: [String], tone: String, dayNumber: Int, totalDays: Int,
                       focus: MissionFocus, recentTitles: [String], feedback: String?) -> String {
        var parts = ["CATEGORY: \(category.rawValue)", "DIFFICULTY: \(difficulty.rawValue)"]
        parts += focusLines(focus, dayNumber: dayNumber, totalDays: totalDays)
        parts.append("PATTERN (the kind of move): \(anchor.title): \(anchor.goal)")
        parts.append("OFFERED FORMATS (pick one that fits): " + formats.joined(separator: " | "))
        parts.append("TONE: \(tone)")
        let avoid = recentTitles.suffix(8)
        if !avoid.isEmpty {
            parts.append("Do not reuse these titles: " + avoid.joined(separator: "; "))
        }
        if let feedback {
            parts.append("Your previous attempt was rejected: \(feedback) Fix this.")
        }
        return parts.joined(separator: "\n\n")
    }

    static let reviewInstructions = """
    You are a strict reviewer for a social-confidence app. You get the user's real situation and skill (if any) and a proposed daily mission. Answer each check honestly with true or false. When unsure, answer false.
    """

    static func reviewPrompt(anchor: MissionTemplate, focus: MissionFocus, mission: InventedMission) -> String {
        var parts = ["AGE RANGE: \(anchor.ageRange.lowerBound)-\(anchor.ageRange.upperBound)"]
        parts += focusLines(focus, dayNumber: 1, totalDays: 1)
        if focus.realSituation == nil { parts.append("REAL SITUATION: none") }
        if focus.skill == nil { parts.append("SKILL: none") }
        parts.append("""
        PROPOSED MISSION
        Title: \(mission.cardTitle)
        Scene: \(mission.scene)
        Who: \(mission.who)
        Goal: \(mission.goal)
        """)
        return parts.joined(separator: "\n\n")
    }
}

// MARK: - Inventor

@MainActor
enum MissionInventor {
    /// Temperatures for each try: creative first, calmer after a rejection.
    private static let temperatures = [0.8, 0.6, 0.4]

    /// Returns a checked, invented card, or nil if nothing passed all checks.
    static func invent(anchor: MissionTemplate,
                       category: QuestCategory? = nil,
                       difficulty: Difficulty,
                       dayNumber: Int,
                       totalDays: Int,
                       focus: MissionFocus,
                       seed: String,
                       recentTitles: [String]) async -> QuestCard? {
        guard AFM.isAvailable else { return nil }
        // "Others" has no relationship of its own, so the pattern's area is kept.
        let category = category.flatMap { $0 == .others ? nil : $0 } ?? anchor.category
        let variety = VarietyPool.pick(dayNumber: dayNumber, seed: seed)
        // Why the last attempt was rejected; sent back to AFM so the next try can fix it.
        var feedback: String?

        // `retries: 0` because a rejected prompt must not be re-sent as-is (see MokoAFM.swift).
        for temperature in temperatures {
            guard let m = try? await AFM.generate(
                InventedMission.self,
                instructions: InventionPrompts.instructions,
                prompt: InventionPrompts.prompt(anchor: anchor, category: category, difficulty: difficulty,
                                                formats: variety.formats, tone: variety.tone,
                                                dayNumber: dayNumber, totalDays: totalDays,
                                                focus: focus, recentTitles: recentTitles, feedback: feedback),
                temperature: temperature,
                retries: 0,
                priority: .background
            ) else { continue }

            // Step 1: cheap plain-Swift checks.
            if let reason = MissionValidator.validate(m, anchor: anchor, recentTitles: recentTitles) {
                feedback = reason
                continue
            }

            // Step 2 — review pass: if the reviewer errors out we reject (fail closed).
            guard let check = try? await AFM.generate(
                MissionCheck.self,
                instructions: InventionPrompts.reviewInstructions,
                prompt: InventionPrompts.reviewPrompt(anchor: anchor, focus: focus, mission: m),
                temperature: 0.1,
                retries: 0,
                priority: .background
            ) else { continue }

            if let reason = MissionValidator.failureReason(check) {
                feedback = reason
                continue
            }

            return QuestCard(templateID: anchor.id,
                             category: category,
                             difficulty: difficulty,
                             title: m.cardTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                             scene: m.scene.trimmingCharacters(in: .whitespacesAndNewlines),
                             who: m.who.trimmingCharacters(in: .whitespacesAndNewlines),
                             goal: m.goal.trimmingCharacters(in: .whitespacesAndNewlines),
                             isInvented: true)
        }
        return nil
    }
}

extension QuestCardService {
    /// Today's mission, written by AFM around `focus` (the user's real situation and weakest skill),
    /// using `template` only as the kind of move. `category` and `difficulty` default to the template's.
    /// The template's own text is shown only if every attempt fails the checks.
    static func freshDailyCard(from template: MissionTemplate,
                               recentTitles: [String],
                               seed: String = "daily",
                               dayNumber: Int = 1,
                               totalDays: Int = 1,
                               category: QuestCategory? = nil,
                               difficulty: Difficulty? = nil,
                               focus: MissionFocus = MissionFocus()) async -> QuestCard {
        if let invented = await MissionInventor.invent(anchor: template,
                                                       category: category,
                                                       difficulty: difficulty ?? template.difficulty,
                                                       dayNumber: dayNumber,
                                                       totalDays: totalDays,
                                                       focus: focus,
                                                       seed: seed,
                                                       recentTitles: recentTitles) {
            return invented
        }
        return libraryCard(template)
    }
}
