//
//  AFMDebriefCoach.swift
//  Moko
//
//  The AI debrief coach. It plugs into `QuestDebriefScreen(coach:)` through the same
//  `DebriefCoaching` protocol as `DummyDebriefCoach`, and hands the thinking to
//  `DebriefBrain` (plain Stat types, testable on its own).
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
            userName: userName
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

    /// Bank questions the user has already answered, so they are never asked.
    private var answeredQuestions: Set<Stat> = []

    /// What the last reply was, so a redirect can respond to it.
    private var lastKind: ReplyKind = .story

    /// True once the user said the mission didn't happen; later questions adapt to that.
    private var missionSkipped = false

    /// Moko's first message. Plain Swift (see DebriefBrain.opening), so it is instant.
    func greeting(for context: DebriefContext) async -> String {
        DebriefBrain.opening(context: context.afmContext)
    }

    /// Reads one reply. `transcript.last` is the question being answered plus this answer.
    func grade(answer: String, focus: DebriefParameter?, context: DebriefContext,
               transcript: [DebriefTurn]) async -> DebriefGrade {
        guard AFM.isAvailable else {
            return await fallbackCoach.grade(answer: answer, focus: focus, context: context, transcript: transcript)
        }

        let question = transcript.last?.coach ?? ""
        do {
            let reading = try await DebriefBrain.read(
                answer: answer, question: question, focus: focus?.stat,
                context: context.afmContext, earlier: observations, missionSkipped: missionSkipped
            )
            lastKind = reading.kind
            if reading.isOffTrack {
                return DebriefGrade(confidence: 0, score: 0, note: "", focus: focus, isOffTrack: true)
            }
            if focus == nil, reading.kind == .didNotDoIt { missionSkipped = true }
            answeredQuestions.formUnion(reading.answered)
            if !reading.observation.isEmpty {
                observations.append(reading.observation)
                DynamicParameterAnalysisStore.shared.remember(reading.observation, skills: Array(reading.scores.keys))
            }

            var parameterScores: [DebriefParameter: Int] = [:]
            for (stat, value) in reading.scores { parameterScores[stat.parameter] = value }
            let note = reading.note.isEmpty ? "Thanks — that helps me picture it." : reading.note
            return DebriefGrade(
                confidence: reading.confidence,
                // 0 = this reply showed nothing about the targeted skill; the chip is hidden then.
                score: focus.flatMap { parameterScores[$0] } ?? parameterScores.values.max() ?? 0,
                note: note,
                focus: focus,
                parameterScores: parameterScores
            )
        } catch {
            Logger.afm.warning("Debrief read fell back: \(error.localizedDescription, privacy: .public)")
            return await fallbackCoach.grade(answer: answer, focus: focus, context: context, transcript: transcript)
        }
    }

    /// Responds to an off-track reply and asks the same question again, more simply.
    func redirect(context: DebriefContext, transcript: [DebriefTurn]) async -> String {
        if AFM.isAvailable,
           let message = try? await DebriefBrain.redirect(context: context.afmContext, turns: transcript, kind: lastKind) {
            return message
        }
        return await fallbackCoach.redirect(context: context, transcript: transcript)
    }

    /// Follow-up 1...3: a reaction to the last reply, then a question about the skill Swift picks.
    func question(number: Int, context: DebriefContext, transcript: [DebriefTurn],
                  grades: [DebriefGrade]) async -> DebriefQuestion {
        var evidence: [Stat: [Int]] = [:]
        for grade in grades where !grade.isOffTrack {
            for (parameter, value) in grade.parameterScores { evidence[parameter.stat, default: []].append(value) }
        }
        let asked = grades.compactMap { $0.focus?.stat }
        let target = DebriefBrain.nextFocus(asked: asked, evidence: evidence,
                                            answered: missionSkipped ? [] : answeredQuestions)
        // The reaction builds on how the last reply was read: its skill and score.
        let last = grades.last { !$0.isOffTrack }
        let lastFocus = last?.focus?.stat
        let lastScore = last.flatMap { $0.parameterScores[lastFocus?.parameter ?? .courage] }
        // FoundationModels writes the question from this quest and the user's answers;
        // if it can't, `nil` makes nextMessage use the Mission Bank question instead.
        // A skipped mission keeps the vetted "next time" questions: the model kept asking
        // about the event that never happened.
        var written: String?
        if AFM.isAvailable, !missionSkipped {
            do {
                written = try await DebriefBrain.followUpQuestion(
                    context: context.afmContext, turns: transcript, target: target,
                    observations: observations)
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
        return DebriefQuestion(text: message, focus: target.parameter)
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

    /// Final 0–100 per skill, from the saved grades (so a resumed debrief scores the same).
    func finalScores(from grades: [DebriefGrade], context: DebriefContext) -> [DebriefParameter: Int] {
        let usable = grades.filter { !$0.isOffTrack }
        let perTurn = usable.map { grade in
            Dictionary(uniqueKeysWithValues: grade.parameterScores.map { ($0.key.stat, $0.value) })
        }
        let scores = DebriefBrain.finalScores(perTurn: perTurn, confidences: usable.map(\.confidence))
        return Dictionary(uniqueKeysWithValues: scores.map { ($0.key.parameter, $0.value) })
    }
}
