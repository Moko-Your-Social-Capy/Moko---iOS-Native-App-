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
//  Honest scoring: every reply is read for all four skills. Each skill collects evidence
//  (clear = 1, partial = 0.5); the next question goes to the skill with the least evidence, and
//  the final score is the evidence-weighted average, pulled toward the user's previous score
//  only as much as the evidence is thin. No floors, no invented scores.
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
    /// How much each score counts: 1 for clear evidence, 0.5 for partial.
    var evidence: [Stat: Double] = [:]
    var confidence: Int
    var note: String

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

    /// Evidence a skill needs before its score is trusted: one clear reply, or two vague ones.
    static let scoredEvidence = 1.0

    /// The skill the next follow-up should ask about. Skills that can't be scored yet come first;
    /// among them the one asked about least (so one quiet skill isn't asked three times in a row),
    /// then the one with the least evidence, then `tieOrder`. Once every skill is scored, the
    /// least-evidenced one is asked to firm it up.
    static func nextFocus(evidence: [Stat: Double], asked: [Stat]) -> Stat {
        func rank(_ stat: Stat) -> (Int, Int, Double, Int) {
            let amount = evidence[stat] ?? 0
            let scored = amount >= scoredEvidence
            // Times asked only matters while a skill is unscored; scored skills go by evidence alone.
            return (scored ? 1 : 0, scored ? 0 : asked.filter { $0 == stat }.count, amount,
                    tieOrder.firstIndex(of: stat) ?? 0)
        }
        return tieOrder.min { rank($0) < rank($1) } ?? .presence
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

    /// Reads the opening story (focus nil) or a follow-up reply (focus = the skill it targeted),
    /// for all four skills.
    static func read(answer: String,
                     question: String,
                     focus: Stat?,
                     context: AFMDebriefContext,
                     earlier: [String],
                     missionSkipped: Bool = false) async throws -> TurnReading {
        if obviouslyUnclear(answer) {
            return TurnReading(kind: .unclear, observation: "", scores: [:], confidence: 0, note: "")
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

        var scores: [Stat: Int] = [:]
        var evidence: [Stat: Double] = [:]
        for (stat, reading) in r.skills {
            guard let weight = weight(of: reading.evidence),
                  grounded(reading.quote, in: answer, stat: stat, focus: focus) else { continue }
            scores[stat] = honest(reading.score, reading.evidence)
            evidence[stat] = weight
        }
        // Follow-ups ask "did you…". A plain "no, I didn't" answers it, so it scores low
        // instead of counting as no evidence, even when the model called it missing.
        // The model sometimes labels "not really" as didNotDoIt, so both kinds count here.
        if let focus, scores[focus] == nil, r.kind == .story || r.kind == .didNotDoIt, startsWithNo(answer) {
            scores[focus] = 20
            evidence[focus] = 1
        }
        // After a skipped mission the replies are plans, not behavior, so they can't score high.
        if missionSkipped || (focus == nil && r.kind == .didNotDoIt) {
            scores = scores.mapValues { min($0, 60) }
        }
        let usable = r.kind == .story || r.kind == .didNotDoIt
        return TurnReading(kind: focus != nil && r.kind == .didNotDoIt ? .story : r.kind,
                           observation: clean(r.whatHappened),
                           scores: usable ? scores : [:],
                           evidence: usable ? evidence : [:],
                           confidence: clampConfidence(r.confidence),
                           note: trimmedNote(clean(r.note), best: scores.values.max() ?? 0))
    }

    /// True when the model's quote proves the evidence: its words are really in the reply, and a
    /// Courage or Clarity quote is about the USER ("I said…"), not only the other person ("she
    /// paused"). The skill the question asked about is exempt from the "I" rule, so short answers
    /// like "one sentence" or "yes" still count for it.
    static func grounded(_ quote: String, in answer: String, stat: Stat, focus: Stat?) -> Bool {
        func words(_ text: String) -> [String] {
            text.lowercased().replacingOccurrences(of: "’", with: "'")
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
        }
        let quoted = words(quote)
        guard !quoted.isEmpty else { return false }
        let said = Set(words(answer))
        // Speech-to-text and the model's copying both slip a little, so most (not all) words must match.
        guard Double(quoted.filter(said.contains).count) >= Double(quoted.count) * 0.6 else { return false }
        guard stat == .courage || stat == .clarity, stat != focus else { return true }
        // Only "I"/"we" as the one acting: "me"/"my" also turn up in the other person's words ("finally you ask me").
        let firstPerson: Set<String> = ["i", "i'm", "i'd", "i've", "i'll", "we", "we're", "we'd"]
        return quoted.contains(where: firstPerson.contains)
    }

    /// How much one reading counts toward a skill's score; nil when there is no evidence.
    static func weight(of evidence: Evidence) -> Double? {
        switch evidence {
        case .missing: return nil
        case .partial: return 0.5
        case .clear: return 1
        }
    }

    /// The model's score as given, except vague evidence can't claim top marks. No floors:
    /// a reply that shows a skill went badly keeps its low score.
    static func honest(_ score: Int, _ evidence: Evidence) -> Int {
        let score = min(max(score, 0), 100)
        return evidence == .partial ? min(score, 75) : score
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

    /// How much the user's previous score counts, in the same units as evidence (clear = 1).
    /// One clear reply outweighs it 2:1; a single vague one only nudges it.
    // shortcut: a fixed prior weight; tune against real debriefs if scores move too much or too little.
    static let priorWeight = 0.5

    /// Final 0–100 per skill: the evidence-weighted average of every reply that showed it,
    /// blended with `previous` (the user's last Insights score) by how much evidence there is.
    /// A skill nothing showed keeps its previous score: no evidence, no change.
    /// With no evidence and no history the skill is left out; the caller decides what to show.
    static func finalScores(perTurn: [(scores: [Stat: Int], evidence: [Stat: Double])],
                            previous: [Stat: Int]) -> [Stat: Int] {
        var result: [Stat: Int] = [:]
        for stat in Stat.allCases {
            var weight = 0.0, total = 0.0
            for turn in perTurn {
                guard let score = turn.scores[stat] else { continue }
                // Grades saved before evidence existed count as clear.
                let w = turn.evidence[stat] ?? 1
                weight += w
                total += Double(score) * w
            }
            switch (weight > 0, previous[stat]) {
            case (true, let prior?):
                result[stat] = Int(((total + Double(prior) * priorWeight) / (weight + priorWeight)).rounded())
            case (true, nil):
                result[stat] = Int((total / weight).rounded())
            case (false, let prior?):
                result[stat] = prior
            case (false, nil):
                break
            }
        }
        return result.mapValues { min(max($0, 0), 100) }
    }
}
