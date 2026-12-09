//
//  DebriefBrain+Text.swift
//  Moko
//
//  The plain-Swift side of Moko's words: the opener (no model needed), and checks on what the
//  model writes — strip stray labels and quotes, and block therapy-style questions.
//

import Foundation

extension DebriefBrain {

    // MARK: - Opening (plain Swift)

    /// Ways to ask "how did it go?". Plain Swift on purpose: the opener must never presume how it
    /// went or ask about feelings, and the model kept doing both (see CHANGELOG 2026-11-28).
    static let openers = [
        "So, %@ — how did it go?",
        "How did %@ go?",
        "I've been curious — how did %@ go?",
    ]

    /// Moko's first message, e.g. "Hey Leo! So, declining extra work — how did it go?".
    static func opening(context: AFMDebriefContext) -> String {
        greeting(name: context.userName) + " " + String(format: openers[pick(context.title, openers.count)],
                                                        casualName(of: context.title))
    }

    /// A Mission Bank title as an -ing phrase ("Send the First Message" → "sending the first message").
    /// Any other title (custom or invented) is quoted as written, so names keep their capitals.
    static func casualName(of title: String) -> String {
        guard MissionBank.all.contains(where: { $0.title == title }),
              let first = title.split(separator: " ").first else {
            return "“\(title)”"
        }
        let rest = title.split(separator: " ").dropFirst().joined(separator: " ").lowercased()
        return gerund(String(first).lowercased()) + (rest.isEmpty ? "" : " " + rest)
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
