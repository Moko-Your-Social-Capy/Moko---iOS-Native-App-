//
//  DebriefBrain.swift
//  Moko
//
//  The debrief's thinking, with no UI types, so it can be tested on its own.
//  `AFMDebriefCoach` wraps it for the debrief screen.
//
//  Swift decides (never the model): which skill each question targets, whether a reply
//  is usable, how scores combine. The model writes and reads the language.
//
//  Every function throws when the model can't help; callers fall back to Mission Bank text.
//

import Foundation

/// What the coach learned from one reply.
struct TurnReading: Sendable {
    var kind: ReplyKind
    /// Short third-person summary, fed into later prompts and the Insights write-up.
    var observation: String
    /// Only skills the reply actually showed. A skill with no evidence gets no score.
    var scores: [Stat: Int]
    var confidence: Int
    var note: String
    /// Mission Bank questions this reply already answers, so they are never asked again.
    var answered: Set<Stat> = []

    /// True when the reply didn't answer the question (asked Moko something, off topic, unclear).
    var isOffTrack: Bool {
        switch kind {
        case .questionForCoach, .offTopic, .unclear: return true
        case .story, .didNotDoIt: return false
        }
    }
}

@MainActor
enum DebriefBrain {

    // MARK: - Choosing the next skill (plain Swift)

    /// Order used to break ties: the opening story usually covers Courage and Clarity,
    /// so Presence and Warmth come first.
    private static let tieOrder: [Stat] = [.presence, .warmth, .clarity, .courage]

    /// The skill the next follow-up should ask about: one not asked yet, with the least evidence so far,
    /// then the lowest score (the skill we are least sure about).
    static func nextFocus(asked: [Stat], evidence: [Stat: [Int]], answered: Set<Stat> = []) -> Stat {
        let fresh = tieOrder.filter { !asked.contains($0) }
        // Prefer skills whose bank question is still open; never re-ask an answered one if avoidable.
        let open = fresh.filter { !answered.contains($0) }
        let pool = !open.isEmpty ? open : (fresh.isEmpty ? tieOrder : fresh)
        func rank(_ stat: Stat) -> (Int, Int) {
            let scores = evidence[stat] ?? []
            return (scores.count, scores.isEmpty ? 0 : scores.reduce(0, +) / scores.count)
        }
        // `min(by:)` keeps the first of equal values, so `tieOrder` decides full ties.
        return pool.min { rank($0) < rank($1) } ?? .presence
    }

    /// Replies we can tell are unusable without spending a model call.
    static func obviouslyUnclear(_ answer: String) -> Bool {
        let letters = answer.filter(\.isLetter)
        guard letters.count >= 2 else { return true }
        let words = answer.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" })
        // "yes"/"no" are real answers to closed questions, so they are NOT in this list.
        let fillers: Set<String> = ["idk", "hmm", "hm", "um", "umm", "uh", "huh", "lol", "dunno", "asdf", "test", "blah"]
        if words.count == 1, let only = words.first, fillers.contains(String(only)) { return true }
        // Keyboard mash: every letter from one keyboard row ("asdfgh", "qwerty"), no vowels, or one repeated letter.
        let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        let compact = String(letters.lowercased())
        if compact.count >= 4, rows.contains(where: { row in compact.allSatisfy(row.contains) }) { return true }
        if compact.count >= 5, !compact.contains(where: { "aeiouy".contains($0) }) { return true }
        if compact.count >= 3, Set(compact).count == 1 { return true }
        return false
    }

    // MARK: - Reading a reply

    /// Reads the opening story (focus nil) or a follow-up reply (focus = the skill it targeted).
    static func read(answer: String,
                     question: String,
                     focus: Stat?,
                     context: AFMDebriefContext,
                     earlier: [String],
                     missionSkipped: Bool = false) async throws -> TurnReading {
        if obviouslyUnclear(answer) {
            return TurnReading(kind: .unclear, observation: "", scores: [:], confidence: 0, note: "")
        }

        guard let focus else {
            let r = try await AFM.generate(
                StoryReading.self,
                instructions: DebriefPrompts.readingInstructions,
                prompt: DebriefPrompts.storyPrompt(context, question: question, answer: answer),
                temperature: 0.1
            )
            var scores: [Stat: Int] = [:]
            scores[.courage] = weighted(r.courage, r.courageEvidence)
            scores[.clarity] = weighted(r.clarity, r.clarityEvidence)
            return TurnReading(kind: r.kind, observation: clean(r.whatHappened),
                               scores: r.kind == .story || r.kind == .didNotDoIt ? scores : [:],
                               confidence: clampConfidence(r.confidence),
                               note: trimmedNote(clean(r.note), best: scores.values.max() ?? 0),
                               answered: answeredSet(r.answersCourageQuestion, r.answersClarityQuestion,
                                                     r.answersPresenceQuestion, r.answersWarmthQuestion))
        }

        let r = try await AFM.generate(
            FollowUpReading.self,
            instructions: DebriefPrompts.readingInstructions,
            prompt: DebriefPrompts.followUpPrompt(context, stat: focus, question: question,
                                                  answer: answer, earlier: earlier),
            temperature: 0.1
        )
        var scores: [Stat: Int] = [:]
        scores[focus] = weighted(r.score, r.evidence)
        // Bank questions ask "did you…". A plain "no, I didn't" is an answer, so it scores low
        // instead of counting as no evidence.
        if scores[focus] == nil, r.kind == .story, startsWithNo(answer) {
            scores[focus] = 25
        }
        // The second skill only counts when the model gave it a real score.
        if let other = r.otherSkill.stat, other != focus, r.otherScore > 0 {
            scores[other] = weighted(r.otherScore, .partial)
        }
        let usable = r.kind == .story || r.kind == .didNotDoIt
        // After a skipped mission the replies are plans, not behavior, so they can't score high.
        if missionSkipped { scores = scores.mapValues { min($0, 60) } }
        return TurnReading(kind: r.kind == .didNotDoIt ? .story : r.kind, observation: clean(r.whatHappened),
                           scores: usable ? scores : [:],
                           confidence: clampConfidence(r.confidence),
                           note: trimmedNote(clean(r.note), best: scores.values.max() ?? 0),
                           answered: usable ? answeredSet(r.answersCourageQuestion, r.answersClarityQuestion,
                                                          r.answersPresenceQuestion, r.answersWarmthQuestion) : [])
    }

    /// Turns a raw score into a usable one: nothing for missing evidence, a cap for vague evidence.
    private static func weighted(_ score: Int, _ evidence: Evidence) -> Int? {
        switch evidence {
        case .missing: return nil
        case .partial: return score > 0 ? min(max(score, 30), 75) : nil
        case .clear: return score > 0 ? min(max(score, 20), 100) : nil
        }
    }

    /// True for replies that open with a plain "no" ("No.", "not really", "nope, I didn't…").
    static func startsWithNo(_ answer: String) -> Bool {
        let lower = answer.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        return ["no", "nope", "nah", "not really", "i didn't", "i did not", "didn't"].contains { lower == $0 || lower.hasPrefix($0 + " ") || lower.hasPrefix($0 + ",") || lower.hasPrefix($0 + ".") }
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

    private static func answeredSet(_ courage: Bool, _ clarity: Bool, _ presence: Bool, _ warmth: Bool) -> Set<Stat> {
        var set: Set<Stat> = []
        if courage { set.insert(.courage) }
        if clarity { set.insert(.clarity) }
        if presence { set.insert(.presence) }
        if warmth { set.insert(.warmth) }
        return set
    }

    private static func clampConfidence(_ value: Int) -> Int {
        min(max(value, 20), 98)
    }

    // MARK: - Writing Moko's messages

    /// The Mission Bank's vetted question for `target`: the topic hint for the model, and the fallback.
    static func bankQuestion(context: AFMDebriefContext, target: Stat, missionSkipped: Bool) -> String {
        (missionSkipped ? DebriefPrompts.skippedProbes[target] : context.template.followUps[target])
            ?? "What's one specific thing you did or noticed?"
    }

    /// The next question about `target`, written by the model from the mission and the user's replies.
    /// Throws when the model can't help or its question fails the checks; callers use `bankQuestion`.
    static func followUpQuestion(context: AFMDebriefContext, turns: [DebriefTurn], target: Stat,
                                 observations: [String]) async throws -> String {
        let example = bankQuestion(context: context, target: target, missionSkipped: false)
        let reply = try await AFM.generate(
            FollowUpQuestion.self,
            instructions: DebriefPrompts.followUpQuestionInstructions,
            prompt: DebriefPrompts.followUpQuestionPrompt(context, turns: turns, target: target, example: example,
                                                          observations: observations),
            temperature: 0.3
        )
        let question = clean(reply.question)
        guard isUsableQuestion(question) else {
            throw AFMError.generationFailed("Follow-up failed checks: \(question)")
        }
        // A question Moko already asked would feel like it wasn't listening. Short ones (the opener)
        // share a word with almost anything, so only real questions are compared.
        let asked = turns.map { contentWords(questionPart(of: $0.coach)) }
        let words = contentWords(question)
        if asked.contains(where: { $0.count >= 3 && Double($0.intersection(words).count) >= Double($0.count) * 0.5 }) {
            throw AFMError.generationFailed("Follow-up repeats an earlier question: \(question)")
        }
        return question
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

    /// Responds to an off-track reply and asks the last question again, more simply.
    static func redirect(context: AFMDebriefContext, turns: [DebriefTurn], kind: ReplyKind) async throws -> String {
        let reply = try await AFM.generate(
            RedirectReply.self,
            instructions: DebriefPrompts.redirectInstructions,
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

    /// Friendly goodbyes added after the model's reflection. Picked by the mission title, so the
    /// same mission always says the same thing and different missions vary.
    private static let sendOffs = [
        "See you on the next one.",
        "Enjoy the rest of your day — catch you on the next mission.",
        "Nice work showing up for this. See you next time.",
        "That's a wrap for today. Talk soon.",
    ]

    /// Moko's last message: the model's reflection plus a send-off.
    static func closing(context: AFMDebriefContext, turns: [DebriefTurn], observations: [String],
                        missionSkipped: Bool = false) async throws -> String {
        let line = try await AFM.generate(
            ClosingReflection.self,
            instructions: DebriefPrompts.closingInstructions,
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

    // MARK: - Final scores (plain Swift)

    /// Average per skill over every reply that showed it. A skill nothing showed gets a cautious
    /// estimate just under the others, so one quiet skill never reads as a failure.
    static func finalScores(perTurn: [[Stat: Int]], confidences: [Int]) -> [Stat: Int] {
        var result: [Stat: Int] = [:]
        for stat in Stat.allCases {
            let values = perTurn.compactMap { $0[stat] }
            if !values.isEmpty {
                result[stat] = values.reduce(0, +) / values.count
            }
        }
        let shown = Array(result.values)
        let fallback: Int
        if !shown.isEmpty {
            fallback = shown.reduce(0, +) / shown.count - 5
        } else if !confidences.isEmpty {
            fallback = confidences.reduce(0, +) / confidences.count - 10
        } else {
            fallback = 55
        }
        for stat in Stat.allCases where result[stat] == nil {
            result[stat] = fallback
        }
        return result.mapValues { min(max($0, 40), 98) }
    }
}
