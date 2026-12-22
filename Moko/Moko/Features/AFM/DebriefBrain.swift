//
//  DebriefBrain.swift
//  Moko
//
//  Purpose: Orchestrates debrief conversation turns, follow-up selection, text checks, and
//  Moko's reactions without any UI dependencies.
//  Contents:
//    - DebriefBrain: nextFocus, read, trimmedNote, followUpQuestion, nextMessage, redirect,
//      closing, and finalScores (delegating validation & scoring math to Scoring.swift)
//    - Text & opening helpers: openers, casualName, gerund, combine, isUsableQuestion, flowing, clean
//    - Reaction helpers: ReactionLevel, reaction lines, fresh, and message assembly
//

import Foundation

@MainActor
enum DebriefBrain {

    // MARK: - Choosing the next skill (plain Swift)

    /// Order used to break ties: the opening story usually covers Courage and Clarity,
    /// so Presence and Warmth come first.
    private static let tieOrder: [Stat] = [.presence, .warmth, .clarity, .courage]

    /// Evidence a skill needs before its score is trusted: one clear reply, or two partial ones.
    static let scoredEvidence = ScoringConfig.clearWeight

    /// The skill the next follow-up should ask about. Excludes non-applicable skills.
    /// Skills without enough evidence come first; among them the one asked about least,
    /// then the one with the least cumulative evidence weight, then `tieOrder`.
    static func nextFocus(
        evidence: [Stat: Double],
        asked: [Stat],
        applicable: Set<Stat> = Set(Stat.allCases)
    ) -> Stat {
        let candidates = tieOrder.filter { applicable.contains($0) }
        func rank(_ stat: Stat) -> (Int, Int, Double, Int) {
            let amount = evidence[stat] ?? 0
            let scored = amount >= scoredEvidence
            return (scored ? 1 : 0, scored ? 0 : asked.filter { $0 == stat }.count, amount,
                    tieOrder.firstIndex(of: stat) ?? 0)
        }
        return candidates.min { rank($0) < rank($1) } ?? candidates.first ?? .presence
    }

    // MARK: - Reading a reply

    /// Reads the opening story (focus nil) or a follow-up reply (focus = the skill it targeted)
    /// and validates the model's proposal through `DebriefScoring`.
    static func read(answer: String,
                     question: String,
                     focus: Stat?,
                     context: AFMDebriefContext,
                     earlier: [String]) async throws -> ValidatedTurnReading {
        if let quick = DebriefScoring.prefilterClassification(answer) {
            return ValidatedTurnReading(
                classification: quick,
                observation: "",
                skillReadings: [:],
                relevanceConfidence: 0,
                note: ""
            )
        }

        let prompt = focus.map {
            DebriefPrompts.followUpPrompt(context, stat: $0, question: question, answer: answer, earlier: earlier)
        } ?? DebriefPrompts.storyPrompt(context, question: question, answer: answer)
        let r = try await AFM.generate(
            ReplyReading.self,
            instructions: DebriefPrompts.readingInstructions(tone: context.tone),
            prompt: prompt,
            temperature: 0.1
        )

        var validated = DebriefScoring.validateTurnReading(r, answer: answer, focus: focus, cleanText: clean)
        if !validated.note.isEmpty {
            let best = validated.scores.values.max() ?? 0
            validated = ValidatedTurnReading(
                classification: validated.classification,
                observation: validated.observation,
                skillReadings: validated.skillReadings,
                relevanceConfidence: validated.relevanceConfidence,
                note: trimmedNote(validated.note, best: best),
                skillWords: validated.skillWords
            )
        }
        return validated
    }

    /// A strong answer gets praise only: the model sometimes tacks "try … next time" onto it.
    static func trimmedNote(_ note: String, best: Int) -> String {
        guard best >= 70 else { return note }
        let lower = note.lowercased()
        guard let tip = [" try ", "—try", "next time"].compactMap({ lower.range(of: $0)?.lowerBound }).min() else {
            return note
        }
        // Cut at the last separator before the tip ("…idea — next time, try…" → "…idea.").
        let head = note[..<tip]
        guard let cut = head.lastIndex(where: { ",;—.-".contains($0) }) else { return note }
        let kept = note[..<cut].trimmingCharacters(in: .whitespaces)
        return kept.count >= 12 ? kept + "." : note
    }

    // MARK: - Writing Moko's messages

    /// The Mission Bank's vetted question for `target`: the topic hint for the model, and the fallback.
    static func bankQuestion(context: AFMDebriefContext, target: Stat, missionSkipped: Bool) -> String {
        (missionSkipped ? DebriefPrompts.skippedProbes[target] : context.template.followUps[target])
            ?? "What's one specific thing you did or noticed?"
    }

    /// The next question about `target`, written by the model from the mission and the user's replies.
    /// Returns the question and 1-2 emphasis words to show in orange.
    /// Throws when the model can't help or its question fails the checks; callers use `bankQuestion`.
    static func followUpQuestion(context: AFMDebriefContext, turns: [DebriefTurn], target: Stat,
                                 observations: [String]) async throws -> (question: String, emphasis: [String]) {
        let example = bankQuestion(context: context, target: target, missionSkipped: false)
        let reply = try await AFM.generate(
            FollowUpQuestion.self,
            instructions: DebriefPrompts.followUpQuestionInstructions(tone: context.tone),
            prompt: DebriefPrompts.followUpQuestionPrompt(context, turns: turns, target: target, example: example,
                                                          observations: observations),
            temperature: 0.3
        )
        let question = clean(reply.question)
        let loweredQuestion = question.lowercased()
        let bannedFollowUpAngles = ["wait quietly", "stay quiet", "stay quietly"]
        guard isUsableQuestion(question),
              !bannedFollowUpAngles.contains(where: loweredQuestion.contains) else {
            throw AFMError.generationFailed("Follow-up failed checks: \(question)")
        }
        // A question Moko already asked would feel like it wasn't listening. Short ones (the opener)
        // share a word with almost anything, so only real questions are compared.
        let asked = turns.map { contentWords(questionPart(of: $0.coach)) }
        let words = contentWords(question)
        if asked.contains(where: { $0.count >= 3 && Double($0.intersection(words).count) >= Double($0.count) * 0.5 }) {
            throw AFMError.generationFailed("Follow-up repeats an earlier question: \(question)")
        }
        let emphasis = reply.emphasis
            .split(whereSeparator: { !$0.isLetter && $0 != "'" })
            .map(String.init)
            .filter { $0.count >= 3 && loweredQuestion.contains($0.lowercased()) }
        return (question, Array(emphasis.prefix(2)))
    }

    /// A reaction to the last reply plus the next question about `target`. The reaction is plain Swift
    /// built on how the model READ the reply (see DebriefReactions.swift). `question` is the model's
    /// follow-up; nil means use the Mission Bank's vetted one.
    static func nextMessage(context: AFMDebriefContext,
                            lastAnswer: String,
                            lastFocus: Stat?,
                            lastScore: Int?,
                            target: Stat,
                            missionSkipped: Bool,
                            skippedJustNow: Bool,
                            question: String? = nil,
                            alreadySaid: String = "") -> String {
        let question = question ?? bankQuestion(context: context, target: target, missionSkipped: missionSkipped)
        let reaction = reaction(focus: lastFocus, score: lastScore, missionSkipped: missionSkipped,
                                skippedJustNow: skippedJustNow, seed: lastAnswer, alreadySaid: alreadySaid)
        return message(reaction: reaction, question: question, seed: lastAnswer + question,
                       alreadySaid: alreadySaid)
    }

    /// Responds to an off-track or ambiguous reply and asks the last question again, more simply.
    static func redirect(context: AFMDebriefContext, turns: [DebriefTurn], kind: ReplyClassification) async throws -> String {
        let reply = try await AFM.generate(
            RedirectReply.self,
            instructions: DebriefPrompts.redirectInstructions(tone: context.tone),
            prompt: DebriefPrompts.redirectPrompt(context, turns: turns, kind: kind),
            temperature: 0.4
        )
        // The re-asked question must still be the same question; otherwise repeat the original.
        let previous = turns.last.map { questionPart(of: $0.coach) } ?? ""
        var candidate = clean(reply.question)
        if candidate.hasPrefix("Hey"), let bang = candidate.firstIndex(of: "!") {
            candidate = String(candidate[candidate.index(after: bang)...]).trimmingCharacters(in: .whitespaces)
        }
        let overlap = contentWords(candidate).intersection(contentWords(previous)).count
        let sameQuestion = !previous.isEmpty && Double(overlap) >= Double(contentWords(previous).count) * 0.4
        return try combine(reaction: reply.reaction, question: sameQuestion ? candidate : previous,
                           fallbackQuestion: previous)
    }

    /// Friendly, conversational goodbyes added after the model's reflection.
    private static let sendOffs = [
        "Thanks for talking that through with me — catch you on the next one.",
        "Appreciate you sharing that. Enjoy the rest of your day, and we'll chat again soon.",
        "Glad we got to unpack that together. See you next time.",
        "Thanks for checking in today — talk soon.",
    ]

    /// Moko's last message: the model's reflection plus a send-off.
    static func closing(context: AFMDebriefContext, turns: [DebriefTurn], observations: [String],
                        missionSkipped: Bool = false) async throws -> String {
        let line = try await AFM.generate(
            ClosingReflection.self,
            instructions: DebriefPrompts.closingInstructions(tone: context.tone),
            prompt: DebriefPrompts.closingPrompt(context, turns: turns, observations: observations,
                                                 missionSkipped: missionSkipped),
            temperature: 0.4
        )
        var reflection = clean(line.reflection)
        guard (12...240).contains(reflection.count), !reflection.contains("?") else {
            throw AFMError.generationFailed("Closing failed checks: \(reflection)")
        }
        if !".!".contains(reflection.last ?? ".") { reflection += "." }
        // "You asked…" → "Leo, you asked…" so it speaks to the user by name.
        if !context.userName.isEmpty, reflection.hasPrefix("You ") {
            reflection = "\(context.userName), you " + reflection.dropFirst(4)
        }
        return "\(reflection) \(sendOffs[pick(context.title, sendOffs.count)])"
    }

    // MARK: - Final scores (delegated to Scoring.swift)

    /// Final 0–100 per skill from current-debrief evidence only. Unobserved skills are omitted.
    static func finalScores(perTurn: [(scores: [Stat: Int], weights: [Stat: Double])]) -> [Stat: Int] {
        DebriefScoring.finalScores(perTurn: perTurn)
    }
}


// MARK: - Opening & Text Checks

extension DebriefBrain {

    // MARK: - Opening (plain Swift)

    /// Warm, conversational ways to open the debrief. They start with the setting, not the quest title,
    /// so Moko first learns where the user was and what was around them.
    static let openers = [
        "Glad you're here. Let's set the scene first: where were you for %@, and what was going on around you?",
        "Welcome back. Before we talk about %@ — where were you, and what was the place like?",
        "Good to see you. Start with the setting: where did %@ happen, and who or what was around you?",
    ]

    /// Moko's first message, e.g. "Hey Ankit! Glad you're here. Let's set the scene first: where were you for introducing yourself, and what was going on around you?".
    static func opening(context: AFMDebriefContext) -> String {
        greeting(name: context.userName) + " " + String(format: openers[pick(context.title, openers.count)],
                                                        casualName(of: context.title))
    }

    /// Turns an imperative mission title into a natural "-ing" phrase ("Introduce Yourself" → "introducing yourself").
    /// Noun-phrase titles ("Dinner Suggestion", "Coffee Chat") stay natural ("your dinner suggestion").
    static func casualName(of title: String) -> String {
        let parts = title.split(separator: " ").map(String.init)
        guard let first = parts.first else { return title.lowercased() }
        let lowerFirst = first.lowercased()
        let rest = parts.dropFirst().joined(separator: " ").lowercased()

        let knownVerbs: Set<String> = [
            "ask", "say", "speak", "tell", "share", "invite", "suggest", "introduce", "decline",
            "correct", "check", "call", "text", "message", "greet", "talk", "set", "raise", "bring",
            "make", "give", "start", "join", "reach", "open", "admit", "turn", "follow", "plan",
            "stand", "sit", "stop", "keep", "show", "try", "meet", "order", "return", "swap",
            "send", "write", "post", "visit", "catch", "hang", "go", "walk", "thank", "listen",
            "name", "end", "own"
        ]
        if MissionBank.all.contains(where: { $0.title == title }) || knownVerbs.contains(lowerFirst) {
            let ing = lowerFirst.hasSuffix("ing") ? lowerFirst : gerund(lowerFirst)
            return ing + (rest.isEmpty ? "" : " " + rest)
        }
        if lowerFirst.hasSuffix("ing") {
            return title.lowercased()
        }
        return "your " + title.lowercased()
    }

    /// "share" → "sharing", "set" → "setting", "ask" → "asking".
    static func gerund(_ verb: String) -> String {
        let doubles: Set<String> = ["set", "admit", "get", "put", "stop", "plan", "chat", "sit", "run", "hit",
                                    "let", "begin", "commit", "submit", "forget", "regret", "shop", "drop", "grab"]
        if doubles.contains(verb), let last = verb.last { return verb + String(last) + "ing" }
        if verb.hasSuffix("ie") { return String(verb.dropLast(2)) + "ying" }
        if verb.hasSuffix("e"), !verb.hasSuffix("ee"), !verb.hasSuffix("ye"), !verb.hasSuffix("oe") {
            return String(verb.dropLast()) + "ing"
        }
        return verb + "ing"
    }

    /// "Hey Leo!" or just "Hey!".
    static func greeting(name: String) -> String {
        name.isEmpty ? "Hey!" : "Hey \(name)!"
    }

    /// A stable choice per mission title, so the same mission always phrases things the same way.
    static func pick(_ seed: String, _ count: Int) -> Int {
        seed.unicodeScalars.reduce(0) { $0 + Int($1.value) } % max(count, 1)
    }

    // MARK: - Text checks

    /// Words that turn a debrief into rumination or therapy (non-rumination rule).
    // "feel" alone also catches "did it feel right?", which the model slips into re-asked questions.
    static let bannedQuestionPhrases = ["feel", "why did you", "why do you", "why didn't you"]

    /// Joins reaction + question after checking both. Falls back to `fallbackQuestion` when only the
    /// question is bad; throws when nothing usable is left.
    static func combine(reaction rawReaction: String, question rawQuestion: String,
                        fallbackQuestion: String?) throws -> String {
        var reaction = clean(rawReaction)
        let question = clean(rawQuestion)

        // A reaction must be a statement; a question inside it would make two questions.
        // Angle brackets mean a template placeholder leaked ("<teammate>").
        if reaction.contains("?") || reaction.count > 170 || reaction.contains("<") { reaction = "" }

        let finalQuestion: String
        if isUsableQuestion(question) {
            finalQuestion = question
        } else if let fallbackQuestion, !fallbackQuestion.isEmpty {
            finalQuestion = fallbackQuestion
        } else {
            throw AFMError.generationFailed("Reply failed checks: \(reaction) | \(question)")
        }
        // Every reaction ends like a sentence, so it never runs into the question.
        if !reaction.isEmpty, !".!—".contains(reaction.last ?? ".") { reaction += "." }
        return reaction.isEmpty ? finalQuestion : "\(reaction) \(finalQuestion)"
    }

    /// One real question: a single "?", a sane length, no leaked placeholder, no therapy wording.
    static func isUsableQuestion(_ question: String) -> Bool {
        let lowered = question.lowercased()
        return question.hasSuffix("?")
            && question.filter({ $0 == "?" }).count == 1
            && (10...200).contains(question.count)
            && !question.contains("<")
            && !bannedQuestionPhrases.contains(where: lowered.contains)
    }

    /// Leads into a bank question the way people talk ("And did you…?") instead of a cold form
    /// question. The connector is picked from the reaction, so it varies but never flickers.
    static func flowing(_ question: String, seed: String, alreadySaid: String = "") -> String {
        guard let first = question.split(separator: " ").first,
              ["Did", "What", "Who", "How", "Was", "Were", "When", "Which", "Is"].contains(String(first)) else {
            return question
        }
        // The last lead used is skipped, so the same "Quick one —" never comes twice in a row.
        let leads = ["And ", "So, ", "Quick one — ", "Out of curiosity, "]
        let lastUsed = leads.filter { alreadySaid.contains(". " + $0) }
        let lead = fresh(leads, seed: seed, alreadySaid: lastUsed.isEmpty ? "" : lastUsed.joined())
        return lead + question.prefix(1).lowercased() + question.dropFirst()
    }

    /// Lower-cased words of 3+ letters, minus common words, ignoring punctuation.
    static func contentWords(_ text: String) -> Set<String> {
        Set(text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
            .filter { $0.count > 2 && !stopWords.contains($0) })
    }

    static let stopWords: Set<String> = [
        "the", "and", "you", "your", "did", "how", "what", "for", "with", "that", "was", "were", "they",
        "them", "their", "her", "his", "him", "she", "about", "have", "this", "when", "then", "from",
        "just", "into", "out", "our", "are", "but", "not", "any", "can", "got", "get", "had", "has",
        "its", "one", "who", "why", "did", "does", "doing", "done", "too", "very", "really", "go", "went",
    ]

    /// The question at the end of a coach message ("Nice. Did you…?" → "Did you…?").
    /// Splits only at sentence ends, so "…hanging out — you or them?" stays whole.
    static func questionPart(of message: String) -> String {
        guard message.hasSuffix("?") else { return message }
        let sentenceEnds = [". ", "! "].compactMap { message.range(of: $0, options: .backwards)?.upperBound }
        guard let start = sentenceEnds.max() else { return message }
        return String(message[start...]).trimmingCharacters(in: .whitespaces)
    }

    /// Strips quotes, speaker labels and stray whitespace the model sometimes adds.
    static func clean(_ text: String) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["Moko:", "Coach:", "reaction:", "question:", "Reaction:", "Question:"] where s.hasPrefix(prefix) {
            s = String(s.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        let quotes: Set<Character> = ["\"", "“", "”"]
        if let first = s.first, let last = s.last, quotes.contains(first), quotes.contains(last), s.count > 1 {
            s = String(s.dropFirst().dropLast())
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}


// MARK: - Reactions

extension DebriefBrain {

    /// How strongly a reply showed the skill it was about.
    enum ReactionLevel {
        case strong, some, little, unknown

        init(score: Int?) {
            switch score {
            case .some(70...): self = .strong
            case .some(45..<70): self = .some
            case .some(1..<45): self = .little
            default: self = .unknown
            }
        }
    }

    /// Lines per skill and level. Plain words, no grades like "that shows clarity",
    /// no guessed feelings, nothing that needs the user's details to make sense.
    private static let lines: [Stat: [ReactionLevel: [String]]] = [
        .courage: [
            .strong: ["Going first like that takes guts.",
                      "Honestly, jumping in is the hardest part.",
                      "Nice — you didn't wait for the perfect moment."],
            .some: ["Nice, you still went for it.",
                    "That counts — the first try is always the hardest."],
            .little: ["That's a tough one to push through, honestly.",
                      "Holding back happens to everyone — trying still counts."],
        ],
        .clarity: [
            .strong: ["Short and clear — love that.",
                      "Nice, no over-explaining at all.",
                      "That's about as clear as it gets."],
            .some: ["Fair — getting it out at all is the main thing.",
                    "Nice, the point still came across."],
            .little: ["Restarting happens to everyone, honestly.",
                      "Totally normal when you're put on the spot."],
        ],
        .presence: [
            .strong: ["Good eye — that's easy to miss in the moment.",
                      "Nice, you were really tuned in to them.",
                      "That's a sharp catch."],
            .some: ["Makes sense — a lot happens at once in moments like that.",
                    "Nice, you caught some of it."],
            .little: ["Honestly, most people are in their own head right then.",
                      "Totally normal — it's hard to notice much while you're figuring out what to say."],
        ],
        .warmth: [
            .strong: ["That's a really considerate touch.",
                      "Love that — it makes it feel two-way.",
                      "Nice, that's the kind of thing people remember."],
            .some: ["Nice, that keeps it friendly.",
                    "Fair — that still comes across as kind."],
            .little: ["Fair, that's an easy one to skip in the moment.",
                      "Makes sense — it's easy to forget when you're focused on the ask."],
        ],
    ]

    /// When the user said the mission didn't happen.
    private static let skippedStory = ["No judgment — skipping one happens to everyone.",
                                       "Fair enough, that one's harder than it sounds."]
    /// Replies after a skipped mission are plans, so Moko reacts to the plan.
    private static let skippedPlan = ["That sounds doable.", "Makes sense — small steps count."]
    /// When the reply didn't show the skill either way.
    private static let neutral = ["Got it —", "Okay —", "Makes sense —", "Right —"]

    /// Moko's reaction to the last reply. `focus` is the skill it was about (nil for the story,
    /// which is read for Courage), `score` the model's score for it, `seed` the user's words.
    static func reaction(focus: Stat?, score: Int?, missionSkipped: Bool, skippedJustNow: Bool,
                         seed: String, alreadySaid: String = "") -> String {
        let options: [String]
        if skippedJustNow {
            options = skippedStory
        } else if missionSkipped {
            options = skippedPlan
        } else {
            let level = ReactionLevel(score: score)
            options = lines[focus ?? .courage]?[level] ?? neutral
        }
        return fresh(options, seed: seed, alreadySaid: alreadySaid)
    }

    /// The seed's pick, or the next option Moko hasn't used in this chat yet.
    static func fresh(_ options: [String], seed: String, alreadySaid: String) -> String {
        let start = pick(seed, options.count)
        for offset in 0..<options.count {
            let option = options[(start + offset) % options.count]
            if !alreadySaid.contains(option) { return option }
        }
        return options[start]
    }

    /// The reaction followed by the next question, flowing like speech:
    /// "Going first like that takes guts. And what was your manager's reaction…?"
    static func message(reaction: String, question: String, seed: String, alreadySaid: String = "") -> String {
        if reaction.hasSuffix("—") {
            return reaction + " " + question.prefix(1).lowercased() + question.dropFirst()
        }
        return reaction + " " + flowing(question, seed: seed, alreadySaid: alreadySaid)
    }
}
