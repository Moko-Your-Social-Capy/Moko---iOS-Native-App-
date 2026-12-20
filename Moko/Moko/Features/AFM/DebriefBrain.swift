//
//  `DebriefBrain.swift`
//  Moko
//
//  The debrief's language orchestration, with no UI types, so it can be tested on its own.
//  All deterministic scoring, grounding, weights, and aggregation live in `Scoring.swift`.
//
//  Every function throws when the model can't help; callers fail closed without inventing scores.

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
            instructions: DebriefPrompts.readingInstructions,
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
                note: trimmedNote(validated.note, best: best)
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

    /// Responds to an off-track or ambiguous reply and asks the last question again, more simply.
    static func redirect(context: AFMDebriefContext, turns: [DebriefTurn], kind: ReplyClassification) async throws -> String {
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

    // MARK: - Final scores (delegated to Scoring.swift)

    /// Final 0–100 per skill from current-debrief evidence only. Unobserved skills are omitted.
    static func finalScores(perTurn: [(scores: [Stat: Int], weights: [Stat: Double])]) -> [Stat: Int] {
        DebriefScoring.finalScores(perTurn: perTurn)
    }
}
