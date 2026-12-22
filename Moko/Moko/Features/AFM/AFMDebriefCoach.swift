//
//  AFMDebriefCoach.swift
//  Moko
//
//  Purpose: Connects the debrief UI (`DebriefCoaching` protocol) to `DebriefBrain` and `Scoring.swift`.
//  Contents:
//    - Stat <-> DebriefParameter and DebriefContext -> AFMDebriefContext bridges
//    - AFMDebriefCoach: greeting, fail-closed grading, redirect, follow-up selection, closing, and finalScores
//
//  Every method tries AFM first. If AFM is unavailable or its text fails a check,
//  the method falls back to Mission Bank text, so the debrief always continues.
//

import Foundation
import OSLog

// MARK: - Stat <-> DebriefParameter Bridge

// `Stat` (AFM side) and `DebriefParameter` (screen side) have the same four cases.
extension Stat {
    var parameter: DebriefParameter {
        switch self {
        case .courage: return .courage
        case .clarity: return .clarity
        case .presence: return .presence
        case .warmth: return .warmth
        }
    }
}

extension DebriefParameter {
    var stat: Stat {
        switch self {
        case .courage: return .courage
        case .clarity: return .clarity
        case .presence: return .presence
        case .warmth: return .warmth
        }
    }
}

// MARK: - Mission context

extension DebriefContext {
    /// The mission as the AFM prompts see it. Uses the saved briefing when there is one, so the
    /// debrief talks about exactly what the quest screen showed.
    var afmContext: AFMDebriefContext {
        let template = briefTemplateID.flatMap { MissionBank.template(id: $0) }
            ?? MissionBank.closestTemplate(title: questTitle, text: questNotes, category: category)
        let notes = questNotes.trimmingCharacters(in: .whitespacesAndNewlines)
        return AFMDebriefContext(
            title: questTitle,
            scene: briefScene ?? (notes.isEmpty ? template.scene : notes),
            who: briefWho ?? template.who,
            goal: briefGoal ?? (notes.isEmpty ? template.goal : ""),
            template: template,
            userName: userName,
            tone: CoachTone.current,
            persona: UserPersona.current
        )
    }
}

// MARK: - Coach

@MainActor
final class AFMDebriefCoach: DebriefCoaching {
    /// Used whenever AFM can't help.
    private let fallbackCoach = DummyDebriefCoach()

    /// Short notes about what the user did, fed into later prompts and the Insights write-up.
    private var observations: [String] = []

    /// What the last reply was, so a redirect can respond to it.
    private var lastKind: ReplyClassification = .substantive

    /// True once the user said the mission didn't happen; later questions adapt to that.
    private var missionSkipped = false

    /// The context card for this mission, written once by AFM for the off-context check.
    private var relevanceContext: DebriefContextCard?
    /// The short note from the last off-context reply, shown by the redirect.
    private var lastRelevanceNote: String?

    /// Moko's first message. Plain Swift (see DebriefBrain.opening), so it is instant.
    func greeting(for context: DebriefContext) async -> String {
        DebriefBrain.opening(context: context.afmContext)
    }

    /// Reads one reply. `transcript.last` is the question being answered plus this answer.
    /// Fails closed (returns no scores) if AFM is unavailable or validation fails.
    func grade(answer: String, focus: DebriefParameter?, context: DebriefContext,
               transcript: [DebriefTurn]) async -> DebriefGrade {
        guard AFM.isAvailable else {
            if let quick = DebriefScoring.prefilterClassification(answer), quick.shouldRedirect {
                return DebriefGrade(score: nil, note: "", focus: focus, isOffTrack: true)
            }
            return DebriefGrade(
                score: nil,
                note: "Thanks for sharing that — let's keep going.",
                focus: focus
            )
        }

        let question = transcript.last?.coach ?? ""

        // Check the reply fits this mission before scoring it.
        if relevanceContext == nil {
            relevanceContext = await DebriefRelevanceService.context(for: context.afmContext)
        }
        if let relevanceContext {
            let relevance = await DebriefRelevanceService.check(
                answer: answer,
                question: question,
                context: relevanceContext
            )
            if !relevance.isRelevant {
                // Off-topic or gibberish: do not score it. The redirect shows the note.
                lastKind = .offTopic
                lastRelevanceNote = relevance.note
                return DebriefGrade(score: nil, note: "", focus: focus, isOffTrack: true)
            }
            lastRelevanceNote = nil
        }

        do {
            let reading = try await DebriefBrain.read(
                answer: answer,
                question: question,
                focus: focus?.stat,
                context: context.afmContext,
                earlier: observations
            )
            lastKind = reading.classification

            if reading.classification.shouldRedirect {
                return DebriefGrade(score: nil, note: "", focus: focus, isOffTrack: true)
            }

            if focus == nil, reading.classification == .didNotDoIt {
                missionSkipped = true
            }

            if !reading.observation.isEmpty {
                observations.append(reading.observation)
                if !reading.scores.isEmpty {
                    DynamicParameterAnalysisStore.shared.remember(
                        reading.observation,
                        skills: Array(reading.scores.keys)
                    )
                }
            }

            var parameterScores: [DebriefParameter: Int] = [:]
            var parameterEvidence: [DebriefParameter: Double] = [:]
            var parameterQuotes: [DebriefParameter: String] = [:]
            var parameterEvidenceLevels: [DebriefParameter: String] = [:]
            var parameterWords: [DebriefParameter: [String]] = [:]

            for (stat, validated) in reading.skillReadings {
                let param = stat.parameter
                parameterScores[param] = validated.score
                parameterEvidence[param] = validated.turnWeight
                parameterQuotes[param] = validated.quote
                parameterEvidenceLevels[param] = validated.evidence == .partial ? "partial" : "clear"
            }
            for (stat, words) in reading.skillWords {
                parameterWords[stat.parameter] = words
            }

            let fallbackNote = reading.classification.isAssessable
                ? "Thanks — that helps me picture it."
                : "Got it — no pressure."
            let note = reading.note.isEmpty ? fallbackNote : reading.note

            return DebriefGrade(
                score: focus.flatMap { parameterScores[$0] } ?? parameterScores.values.max(),
                note: note,
                focus: focus,
                parameterScores: parameterScores,
                parameterEvidence: parameterEvidence,
                parameterQuotes: parameterQuotes,
                parameterEvidenceLevels: parameterEvidenceLevels,
                relevanceConfidence: reading.relevanceConfidence,
                parameterWords: parameterWords
            )
        } catch {
            // Fail closed: never substitute fallback or guessed scores on model/validation error.
            Logger.afm.warning("Debrief read failed (failing closed, no score): \(error.localizedDescription, privacy: .public)")
            return DebriefGrade(
                score: nil,
                note: "Couldn't score that reply cleanly — let's keep going.",
                focus: focus
            )
        }
    }

    /// Responds to an off-track reply and asks the same question again, more simply.
    func redirect(context: DebriefContext, transcript: [DebriefTurn]) async -> String {
        // The off-context check already wrote a kind try-again note: use it.
        if let note = lastRelevanceNote {
            lastRelevanceNote = nil
            return note
        }
        if AFM.isAvailable,
           let message = try? await DebriefBrain.redirect(context: context.afmContext, turns: transcript, kind: lastKind) {
            return message
        }
        return await fallbackCoach.redirect(context: context, transcript: transcript)
    }

    /// Follow-up 1...4: a reaction to the last reply, then a question about the skill with the
    /// least evidence so far, i.e. the one the coach can't score yet.
    func question(number: Int, context: DebriefContext, transcript: [DebriefTurn],
                  grades: [DebriefGrade]) async -> DebriefQuestion {
        let target = DebriefBrain.nextFocus(evidence: Self.evidence(in: grades),
                                            asked: grades.compactMap { $0.focus?.stat })
        // The reaction builds on how the last reply was read: its skill and score.
        let last = grades.last { !$0.isOffTrack }
        let lastFocus = last?.focus?.stat
        let lastScore = last.flatMap { $0.parameterScores[lastFocus?.parameter ?? .courage] }
        // FoundationModels writes the question from this quest and the user's answers;
        // if it can't, `nil` makes nextMessage use the Mission Bank question instead.
        // A skipped mission keeps the vetted "next time" questions: the model kept asking
        // about the event that never happened.
        var written: String?
        var emphasis: [String] = []
        if AFM.isAvailable, !missionSkipped {
            do {
                let reply = try await DebriefBrain.followUpQuestion(
                    context: context.afmContext, turns: transcript, target: target,
                    observations: observations)
                written = reply.question
                emphasis = reply.emphasis
            } catch {
                Logger.afm.warning("Debrief question fell back: \(error.localizedDescription, privacy: .public)")
            }
        }
        let message = DebriefBrain.nextMessage(
            context: context.afmContext,
            lastAnswer: transcript.last?.user ?? "",
            lastFocus: lastFocus,
            lastScore: lastScore,
            target: target,
            missionSkipped: missionSkipped,
            // The story was just read as "didn't do it": react to that, not to a plan.
            skippedJustNow: missionSkipped && lastFocus == nil,
            question: written,
            alreadySaid: transcript.map(\.coach).joined(separator: " ")
        )
        return DebriefQuestion(
            text: message,
            focus: target.parameter,
            emphasis: emphasis.filter { message.localizedCaseInsensitiveContains($0) },
            checkIn: DebriefCheckIn.forQuestion(number: number, focus: target.parameter)
        )
    }

    /// Moko's last message: a reflection on what the user did, plus a send-off.
    func closing(for context: DebriefContext, transcript: [DebriefTurn], grades: [DebriefGrade]) async -> String {
        if AFM.isAvailable,
           let message = try? await DebriefBrain.closing(context: context.afmContext, turns: transcript,
                                                         observations: observations,
                                                         missionSkipped: missionSkipped) {
            return message
        }
        return await fallbackCoach.closing(for: context, transcript: transcript, grades: grades)
    }

    /// How much evidence each skill has so far (clear = 1.0, partial = 0.6).
    static func evidence(in grades: [DebriefGrade]) -> [Stat: Double] {
        var total: [Stat: Double] = [:]
        for grade in grades where !grade.isOffTrack {
            for parameter in grade.parameterScores.keys {
                total[parameter.stat, default: 0] += grade.parameterEvidence[parameter] ?? ScoringConfig.clearWeight
            }
        }
        return total
    }

    /// Final 0–100 per skill from current-debrief evidence only.
    /// Skills with no valid evidence are omitted (never defaulted to 50 or carried forward).
    func finalScores(from grades: [DebriefGrade], context: DebriefContext) -> [DebriefParameter: Int] {
        let perTurn = grades.filter { !$0.isOffTrack }.map { grade in
            (scores: Dictionary(uniqueKeysWithValues: grade.parameterScores.map { ($0.key.stat, $0.value) }),
             weights: Dictionary(uniqueKeysWithValues: grade.parameterEvidence.map { ($0.key.stat, $0.value) }))
        }
        let scores = DebriefBrain.finalScores(perTurn: perTurn)
        var result: [DebriefParameter: Int] = [:]
        for (stat, value) in scores {
            result[stat.parameter] = value
        }
        return result
    }
}
