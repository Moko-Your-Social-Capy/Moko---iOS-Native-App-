//
//  Scoring.swift
//  Moko
//
//  Unified Scoring System (v3.0) — single source of truth for all scoring in Moko:
//    1. Debrief reply classification, quote grounding, evidence weights & score validation
//    2. Current-debrief evidence-weighted aggregation (no priors, no default 50s, no floors)
//    3. Per-skill observation persistence (DebriefStatObservation) with source & version provenance
//    4. Historical Insights & weakest-stat queries (modelDebrief only)
//    5. Onboarding baseline scoring (OnboardingScoring) & Band classification
//
//  Core contract: no assessable evidence means no score.
//

import Foundation
import SwiftData
#if canImport(UIKit)
// UIKit is used solely for UITextChecker (Apple's on-device dictionary), which has no SwiftUI equivalent.
import UIKit
#endif

// MARK: - Scoring configuration & provenance

/// Version and calibration gates for the unified scoring system.
enum ScoringConfig {
    /// Stored on every observation so future versions never mix incompatible scales.
    static let version = "v3.0"

    /// Calibration gate (Spec §8): kept false until relevanceConfidence is validated
    /// against human relevance judgments. When false, relevanceFactor is 1.0.
    static let isRelevanceWeightingCalibrated = false

    /// Pull-toward-50 gate (Spec §9.4): disabled initially until validated.
    static let priorPullEnabled = false

    /// Evidence weights (Spec §7.1).
    static let partialWeight = 0.6
    static let clearWeight = 1.0

    /// Maximum score allowed when evidence is only partial (Spec §7.3).
    static let partialScoreCap = 75

    /// Minimum fraction of normalized quote tokens that must appear in the user's reply (Spec §7.2).
    static let minimumQuoteOverlap = 0.6
}

/// Where a stored skill observation came from (Spec §10.3).
nonisolated enum ObservationSource: String, Codable, CaseIterable, Sendable {
    /// Scored from a real debrief using Apple Foundation Models.
    case modelDebrief
    /// Derived from the 8-question onboarding self-report.
    case onboardingBaseline
    /// Recorded when AFM was unavailable (contains no official numeric score).
    case guidedFallback
    /// Migrated legacy InsightsModel rows without provenance.
    case legacyUnknown
}

/// Completion and scoring outcome for a debrief session (Spec §16).
enum DebriefCompletionState: String, Codable, Sendable {
    /// Debrief finished and at least one applicable skill had valid evidence.
    case completedScored
    /// Debrief finished, but no applicable skill had sufficient evidence.
    case completedInsufficientEvidence
    /// Debrief was left before finishing.
    case incomplete
    /// A model or validation error prevented safe scoring.
    case scoringError
}

// MARK: - Reply classification (Spec §4)

/// What kind of reply the user sent during a debrief.
enum ReplyClassification: String, Codable, Sendable {
    case substantive
    case didNotDoIt
    case needsClarification
    case questionForCoach
    case offTopic
    case insufficientEvidence
    case refusal
    case gibberish
    case modelError

    /// True only when the reply may contain assessable behavioural evidence.
    var isAssessable: Bool {
        self == .substantive || self == .didNotDoIt
    }

    /// True when the coach should gently re-ask or clarify once.
    var shouldRedirect: Bool {
        switch self {
        case .needsClarification, .questionForCoach, .offTopic, .gibberish:
            return true
        case .substantive, .didNotDoIt, .insufficientEvidence, .refusal, .modelError:
            return false
        }
    }
}

// MARK: - Validated turn & skill readings

/// One validated, grounded skill score extracted from a single user reply.
struct ValidatedSkillReading: Equatable, Sendable {
    let skill: Stat
    let quote: String
    let evidence: Evidence
    /// 0...100 after deterministic caps (partial capped at 75).
    let score: Int
    let rationale: String
    let evidenceWeight: Double
    let relevanceFactor: Double
    /// Effective weight used in the weighted mean (`evidenceWeight * relevanceFactor`).
    let turnWeight: Double
    /// Internal calibration signal only; never shown to users.
    var relevanceConfidence: Int? = nil
}

/// The validated result of reading one user reply.
struct ValidatedTurnReading: Sendable {
    let classification: ReplyClassification
    /// Neutral third-person summary of what happened (empty if none).
    let observation: String
    /// Only skills with grounded, validated evidence. Missing skills are absent.
    let skillReadings: [Stat: ValidatedSkillReading]
    /// Internal calibration signal only (0...100); never shown to users.
    let relevanceConfidence: Int
    /// One-sentence coach note shown when expanding a bubble.
    let note: String
    /// Grounded cue words per skill: only words that really appear in the user's reply.
    var skillWords: [Stat: [String]] = [:]

    /// Convenience map of validated skill scores for this turn.
    var scores: [Stat: Int] {
        skillReadings.mapValues(\.score)
    }

    /// Convenience map of effective weights for this turn.
    var weights: [Stat: Double] {
        skillReadings.mapValues(\.turnWeight)
    }
}

// MARK: - SwiftData observation model (Spec §10.1)

/// One per-skill observation saved in SwiftData.
/// Storing skills individually avoids inventing values for unobserved skills.
@Model
final class DebriefStatObservation: Identifiable {
    var id: UUID
    var debriefID: UUID
    var questID: UUID
    var date: Date
    /// Raw value of `Stat` ("courage", "clarity", "presence", "warmth").
    var skillRaw: String
    var score: Int
    /// "partial" or "clear".
    var evidenceLevelRaw: String
    var evidenceWeight: Double
    /// Internal calibration value only; never displayed to the user.
    var relevanceConfidence: Int?
    var quote: String?
    /// Raw value of `ObservationSource`.
    var sourceRaw: String
    var scoringVersion: String
    var missionType: String
    var applicable: Bool

    var skill: Stat? { Stat(rawValue: skillRaw) }
    var source: ObservationSource { ObservationSource(rawValue: sourceRaw) ?? .legacyUnknown }

    init(
        id: UUID = UUID(),
        debriefID: UUID,
        questID: UUID,
        date: Date = .now,
        skill: Stat,
        score: Int,
        evidenceLevel: Evidence,
        evidenceWeight: Double,
        relevanceConfidence: Int? = nil,
        quote: String? = nil,
        source: ObservationSource = .modelDebrief,
        scoringVersion: String = ScoringConfig.version,
        missionType: String = "",
        applicable: Bool = true
    ) {
        self.id = id
        self.debriefID = debriefID
        self.questID = questID
        self.date = date
        self.skillRaw = skill.rawValue
        self.score = min(max(score, 0), 100)
        self.evidenceLevelRaw = evidenceLevel == .partial ? "partial" : "clear"
        self.evidenceWeight = evidenceWeight
        self.relevanceConfidence = relevanceConfidence
        self.quote = quote
        self.sourceRaw = source.rawValue
        self.scoringVersion = scoringVersion
        self.missionType = missionType
        self.applicable = applicable
    }
}

// MARK: - Deterministic Debrief Scoring Engine

/// All deterministic debrief validation, grounding, and aggregation logic.
enum DebriefScoring {

    // MARK: Pre-filter & quality checks (Spec §4.2, §4.3)

    /// Cheap early check for unusable or non-evidence replies before calling the model.
    /// Returns nil when the reply should be sent to the model for full semantic reading.
    static func prefilterClassification(_ answer: String) -> ReplyClassification? {
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let letters = trimmed.filter(\.isLetter)
        guard letters.count >= 2 else { return .gibberish }

        let lowered = trimmed.lowercased()
        let words = lowered.split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)

        // Lone fillers that carry no behavioural information.
        let fillers: Set<String> = [
            "idk", "hmm", "hm", "um", "umm", "uh", "huh", "lol", "dunno", "asdf", "test", "blah"
        ]
        if words.count == 1, let only = words.first, fillers.contains(only) {
            return .gibberish
        }

        // Check each word individually for gibberish regardless of position in the message.
        let greetings: Set<String> = ["hi", "hey", "hello", "yo", "ok", "okay", "um", "uh"]
        let rawWords = trimmed.split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
        let gibberishWords = rawWords.filter { isGibberishWord($0) }
        if !gibberishWords.isEmpty {
            let nonGreetingWords = rawWords.filter { !greetings.contains($0.lowercased()) }
            if nonGreetingWords.isEmpty || gibberishWords.count * 2 >= nonGreetingWords.count {
                return .gibberish
            }
            // Even in a longer sentence, any unrecognisable non-word with no dictionary match is gibberish.
            if gibberishWords.contains(where: { hasNoDictionaryMatch($0) }) {
                return .gibberish
            }
        }

        // Refusal phrases: respect the user's choice without scoring.
        let normalized = words.joined(separator: " ")
        let refusals: Set<String> = [
            "i don't want to answer", "don't want to answer", "i do not want to answer",
            "prefer not to say", "i prefer not to say", "rather not say",
            "i'd rather not say", "skip this", "no comment"
        ]
        if refusals.contains(normalized) {
            return .refusal
        }

        // Ambiguous lone "nothing" needs clarification.
        if normalized == "nothing" {
            return .needsClarification
        }

        // Natural-language non-evidence phrases (Spec §4.3).
        let noEvidencePhrases: Set<String> = [
            "i don't know", "don't know", "i do not know",
            "i really don't know what to say", "i don't know what to say",
            "can't remember", "i can't remember", "cannot remember", "i cannot remember",
            "not sure", "i'm not sure", "i am not sure", "no idea", "i have no idea"
        ]
        if noEvidencePhrases.contains(normalized) {
            return .insufficientEvidence
        }

        return nil
    }

    /// Detects a single gibberish word (keyboard row mash, no vowels, repeated letter, or 5+ consecutive consonants).
    private static func isGibberishWord(_ word: String) -> Bool {
        let letters = word.filter(\.isLetter)
        guard letters.count >= 3 else { return false }
        let compact = String(letters.lowercased())
        let rows = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        if compact.count >= 4, rows.contains(where: { row in compact.allSatisfy(row.contains) }) {
            return true
        }
        if compact.count >= 5, !compact.contains(where: { "aeiouy".contains($0) }) {
            return true
        }
        if compact.count >= 3, Set(compact).count == 1 {
            return true
        }
        // 3+ consecutive identical letters (e.g. "Aaaaaaaaaaaaahhugigig") or 5+ consecutive consonants.
        let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]
        var consonantRun = 0
        var vowelCount = 0
        var repeatRun = 1
        var previousChar: Character?
        for ch in compact {
            if ch == previousChar {
                repeatRun += 1
                if repeatRun >= 3 { return true }
            } else {
                repeatRun = 1
                previousChar = ch
            }
            if vowels.contains(ch) {
                vowelCount += 1
                consonantRun = 0
            } else {
                consonantRun += 1
                if consonantRun >= 5 { return true }
            }
        }
        if compact.count >= 7, Double(vowelCount) / Double(compact.count) < 0.22 {
            return true
        }
        // Any word of 4+ letters that is not in the on-device English dictionary and isn't a short capitalized name.
        let isCapitalizedName = word.first?.isUppercase == true && compact.count <= 10
        if compact.count >= 4, !isCapitalizedName, isMisspelledInDictionary(word) {
            return true
        }
        return false
    }

    /// True when the on-device English dictionary does not recognise `word`.
    private static func isMisspelledInDictionary(_ word: String) -> Bool {
        #if canImport(UIKit)
        let checker = UITextChecker()
        let range = NSRange(location: 0, length: word.utf16.count)
        let misspelled = checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: "en")
        return misspelled.location != NSNotFound
        #else
        return false
        #endif
    }

    /// True when a misspelled word has no close English dictionary suggestions (pure gibberish rather than a minor typo).
    private static func hasNoDictionaryMatch(_ word: String) -> Bool {
        #if canImport(UIKit)
        let checker = UITextChecker()
        let range = NSRange(location: 0, length: word.utf16.count)
        let misspelled = checker.rangeOfMisspelledWord(in: word, range: range, startingAt: 0, wrap: false, language: "en")
        guard misspelled.location != NSNotFound else { return false }
        let guesses = checker.guesses(forWordRange: misspelled, in: word, language: "en") ?? []
        return guesses.isEmpty
        #else
        return false
        #endif
    }

    // MARK: Weights & relevance factor (Spec §7.1, §8)

    /// Returns 0.6 for partial evidence, 1.0 for clear evidence, or nil for missing.
    static func evidenceWeight(of evidence: Evidence) -> Double? {
        switch evidence {
        case .missing: return nil
        case .partial: return ScoringConfig.partialWeight
        case .clear: return ScoringConfig.clearWeight
        }
    }

    /// Relevance multiplier (0.5...1.0). Returns 1.0 until calibration passes.
    static func relevanceFactor(for relevanceConfidence: Int) -> Double {
        guard ScoringConfig.isRelevanceWeightingCalibrated else { return 1.0 }
        let clamped = min(max(relevanceConfidence, 0), 100)
        return 0.5 + (Double(clamped) / 200.0)
    }

    /// Effective weight for one skill reading (`0.0` when evidence is missing).
    static func turnWeight(evidence: Evidence, relevanceConfidence: Int) -> Double {
        guard let base = evidenceWeight(of: evidence) else { return 0.0 }
        return base * relevanceFactor(for: relevanceConfidence)
    }

    // MARK: Quote grounding & validation (Spec §5, §7.2, §7.3)

    /// Normalizes text into lowercase alphanumeric/apostrophe tokens for quote matching.
    static func normalizedTokens(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" })
            .map(String.init)
    }

    /// True when the quote is non-empty, matches >= 60% of tokens in the user's answer,
    /// and (for non-targeted Courage/Clarity) references the user's own action.
    static func isQuoteGrounded(_ quote: String, in answer: String, stat: Stat, focus: Stat?) -> Bool {
        let quoted = normalizedTokens(quote)
        guard !quoted.isEmpty else { return false }

        let said = Set(normalizedTokens(answer))
        let matches = quoted.filter(said.contains).count
        guard Double(matches) >= Double(quoted.count) * ScoringConfig.minimumQuoteOverlap else {
            return false
        }

        // Courage and Clarity must describe the user's own behaviour unless directly asked about.
        guard stat == .courage || stat == .clarity, stat != focus else { return true }
        let firstPerson: Set<String> = ["i", "i'm", "i'd", "i've", "i'll", "we", "we're", "we'd"]
        return quoted.contains(where: firstPerson.contains)
    }

    /// Validates a single model `SkillReading` against Swift invariants.
    /// Fails closed (returns nil) if evidence/score/quote/rationale are inconsistent.
    static func validateSkillReading(
        _ reading: SkillReading,
        stat: Stat,
        focus: Stat?,
        in answer: String
    ) -> ValidatedSkillReading? {
        // Missing evidence must never produce a score.
        guard let baseWeight = evidenceWeight(of: reading.evidence) else {
            return nil
        }

        // Partial/clear evidence requires a non-nil integer score in 0...100.
        guard let rawScore = reading.rawScore, (0...100).contains(rawScore) else {
            return nil
        }

        let cleanQuote = reading.quote.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRationale = reading.rationale.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanQuote.isEmpty, !cleanRationale.isEmpty else {
            return nil
        }

        guard isQuoteGrounded(cleanQuote, in: answer, stat: stat, focus: focus) else {
            return nil
        }

        // Enforce the partial-evidence cap of 75 in Swift.
        let cappedScore = reading.evidence == .partial
            ? min(rawScore, ScoringConfig.partialScoreCap)
            : rawScore

        return ValidatedSkillReading(
            skill: stat,
            quote: cleanQuote,
            evidence: reading.evidence,
            score: cappedScore,
            rationale: cleanRationale,
            evidenceWeight: baseWeight,
            relevanceFactor: 1.0,
            turnWeight: baseWeight
        )
    }

    /// Keeps only words from `raw` that really appear in the user's reply, so cue words stay grounded.
    static func groundedWords(_ raw: String, in answer: String) -> [String] {
        let said = Set(normalizedTokens(answer))
        var seen = Set<String>()
        var words: [String] = []
        for piece in raw.split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init) {
            let tokens = normalizedTokens(piece)
            guard let token = tokens.first, token.count >= 3, said.contains(token) else { continue }
            if seen.insert(token).inserted { words.append(piece) }
        }
        return Array(words.prefix(6))
    }

    /// Validates a full `ReplyReading` proposal from the model.
    static func validateTurnReading(
        _ reading: ReplyReading,
        answer: String,
        focus: Stat?,
        cleanText: (String) -> String
    ) -> ValidatedTurnReading {
        let classification = reading.kind.classification
        let relevance = min(max(reading.relevanceConfidence, 0), 100)
        let relFactor = relevanceFactor(for: relevance)
        var cue: [Stat: [String]] = [:]
        for (stat, raw) in reading.cueWords {
            let grounded = groundedWords(raw, in: answer)
            if !grounded.isEmpty { cue[stat] = grounded }
        }

        guard classification.isAssessable else {
            return ValidatedTurnReading(
                classification: classification,
                observation: "",
                skillReadings: [:],
                relevanceConfidence: relevance,
                note: cleanText(reading.note),
                skillWords: cue
            )
        }

        var validated: [Stat: ValidatedSkillReading] = [:]
        for (stat, rawSkill) in reading.skills {
            guard var item = validateSkillReading(rawSkill, stat: stat, focus: focus, in: answer) else {
                continue
            }
            item = ValidatedSkillReading(
                skill: item.skill,
                quote: item.quote,
                evidence: item.evidence,
                score: item.score,
                rationale: item.rationale,
                evidenceWeight: item.evidenceWeight,
                relevanceFactor: relFactor,
                turnWeight: item.evidenceWeight * relFactor
            )
            validated[stat] = item
        }

        return ValidatedTurnReading(
            classification: classification,
            observation: cleanText(reading.whatHappened),
            skillReadings: validated,
            relevanceConfidence: relevance,
            note: cleanText(reading.note),
            skillWords: cue
        )
    }

    // MARK: Current-debrief aggregation (Spec §9)

    /// Computes final 0...100 scores for the current debrief using only current-debrief evidence.
    /// Skills with zero total weight are omitted (never defaulted to 50 or copied from prior scores).
    static func finalScores(
        perTurn: [(scores: [Stat: Int], weights: [Stat: Double])],
        applicableStats: Set<Stat> = Set(Stat.allCases)
    ) -> [Stat: Int] {
        var result: [Stat: Int] = [:]
        for stat in Stat.allCases where applicableStats.contains(stat) {
            var totalWeight = 0.0
            var weightedSum = 0.0
            for turn in perTurn {
                guard let score = turn.scores[stat], let weight = turn.weights[stat], weight > 0 else {
                    continue
                }
                totalWeight += weight
                weightedSum += Double(score) * weight
            }
            guard totalWeight > 0 else { continue }
            let rounded = Int((weightedSum / totalWeight).rounded())
            result[stat] = min(max(rounded, 0), 100)
        }
        return result
    }

    /// Overall average across required stats, or nil if any required stat lacks a valid score (Spec §17).
    static func overallAverage(
        from scores: [Stat: Int],
        requiredStats: Set<Stat> = Set(Stat.allCases)
    ) -> Int? {
        guard !requiredStats.isEmpty else { return nil }
        var sum = 0
        for stat in requiredStats {
            guard let value = scores[stat] else { return nil }
            sum += value
        }
        return Int((Double(sum) / Double(requiredStats.count)).rounded())
    }

    // MARK: Historical Insights & Weakest-Skill Queries (Spec §10.2, §18)

    /// Evidence-weighted mean for a single skill across eligible observations.
    /// Returns nil when no eligible observation exists for that skill.
    static func historicalEstimate(
        for skill: Stat,
        observations: [DebriefStatObservation],
        allowedSources: Set<ObservationSource> = [.modelDebrief]
    ) -> Double? {
        var totalWeight = 0.0
        var weightedSum = 0.0
        for obs in observations where obs.applicable
            && obs.skill == skill
            && allowedSources.contains(obs.source)
            && obs.evidenceWeight > 0 {
            totalWeight += obs.evidenceWeight
            weightedSum += Double(obs.score) * obs.evidenceWeight
        }
        guard totalWeight > 0 else { return nil }
        return weightedSum / totalWeight
    }

    /// Computes per-skill historical estimates independently (missing skills stay absent).
    static func historicalScores(
        observations: [DebriefStatObservation],
        allowedSources: Set<ObservationSource> = [.modelDebrief]
    ) -> [Stat: Double] {
        var result: [Stat: Double] = [:]
        for stat in Stat.allCases {
            if let value = historicalEstimate(for: stat, observations: observations, allowedSources: allowedSources) {
                result[stat] = value
            }
        }
        return result
    }

    /// Finds the weakest skill over recent `modelDebrief` sessions (Spec §18).
    /// Returns nil when there is insufficient history (never uses onboarding or fallback).
    static func weakestStat(
        in modelContext: ModelContext,
        recentDebriefLimit: Int = 5
    ) -> (stat: Stat, score: Int)? {
        var descriptor = FetchDescriptor<DebriefStatObservation>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = recentDebriefLimit * Stat.allCases.count
        guard let rows = try? modelContext.fetch(descriptor) else { return nil }
        let eligible = rows.filter { $0.source == .modelDebrief && $0.applicable }
        guard !eligible.isEmpty else { return nil }

        // Keep only observations belonging to the most recent `recentDebriefLimit` debriefs.
        var seenDebriefs: [UUID] = []
        for row in eligible where !seenDebriefs.contains(row.debriefID) {
            seenDebriefs.append(row.debriefID)
            if seenDebriefs.count >= recentDebriefLimit { break }
        }
        let recentIDs = Set(seenDebriefs)
        let recentRows = eligible.filter { recentIDs.contains($0.debriefID) }

        let estimates = historicalScores(observations: recentRows, allowedSources: [.modelDebrief])
        return estimates
            .map { (stat: $0.key, score: Int($0.value.rounded())) }
            .min { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score < rhs.score }
                let lhsIndex = Stat.allCases.firstIndex(of: lhs.stat) ?? 0
                let rhsIndex = Stat.allCases.firstIndex(of: rhs.stat) ?? 0
                return lhsIndex < rhsIndex
            }
    }
}

// MARK: - Onboarding Scoring & Bands (separate from modelDebrief Insights)

/// One onboarding answer, ready for deterministic baseline scoring.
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

    /// Creates `.onboardingBaseline` observations so onboarding stays separate from `modelDebrief`.
    func makeBaselineObservations(debriefID: UUID = UUID(), questID: UUID = UUID(), date: Date = .now) -> [DebriefStatObservation] {
        Stat.allCases.map { stat in
            DebriefStatObservation(
                debriefID: debriefID,
                questID: questID,
                date: date,
                skill: stat,
                score: self[stat],
                evidenceLevel: .clear,
                evidenceWeight: 1.0,
                source: .onboardingBaseline,
                scoringVersion: ScoringConfig.version,
                missionType: "onboarding"
            )
        }
    }
}

/// Which "band" a score falls into: 70+ strength, 50–69 steady, below 50 growth.
enum Band {
    case strength, steady, growth
    init(score: Int) { self = score >= 70 ? .strength : (score >= 50 ? .steady : .growth) }
}

/// Turns the 8 yes/no onboarding answers into starting baseline scores. No AI involved.
enum OnboardingScoring {
    /// Which stat a question affects, and how much (1.0 = main stat, 0.4 = side stat).
    struct Tag { let stat: Stat; let weight: Double }

    /// From "Moko — Onboarding Item Tagging". Primary = 1.0, secondary = 0.4.
    /// Q8 is a tentative Presence item at 0.6.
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

    /// Computes baseline 25...90 scores from onboarding answers.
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

    /// Convenience overload accepting `[Int: OnboardingAnswer]`.
    static func scores(from answers: [Int: OnboardingAnswer]) -> StatScores {
        let list = answers.map { OnboardingScoredAnswer(questionID: $0.key, yes: $0.value == .yes) }
        return scores(from: list)
    }
}
