//
//  SimulationScoreTools.swift
//  Moko
//
//  A temporary in-memory store for scoring and the AFM tools the scorer calls.
//  The scorer reads the logged turns, gets one rubric card and saves one score
//  per answer. Nothing here is saved to disk.
//

import Foundation
import FoundationModels
import Observation

// MARK: - Temporary store

/// One score saved by the `saveScore` tool.
struct SimulationSavedScore: Identifiable, Equatable, Sendable {
    let id = UUID()
    let index: Int
    let skill: String
    let level: Int
    let evidence: String
}

/// Temporary arrays of turns and scores, kept only while the scene scores.
// @Observable lets the debrief card see updates if needed.
@MainActor
@Observable
final class SimulationScoreStore {
    static let shared = SimulationScoreStore()

    // The turns to score in this run.
    private(set) var turns: [SimulationLoggedTurn] = []
    // The scores the tools saved for this run.
    private(set) var scores: [SimulationSavedScore] = []

    private init() {}

    /// Starts a new run with the logged turns and an empty score list.
    func begin(turns: [SimulationLoggedTurn]) {
        self.turns = turns
        scores = []
    }

    /// Empties both temporary arrays.
    func clear() {
        turns = []
        scores = []
    }

    /// One turn by index, if it exists.
    func turn(at index: Int) -> SimulationLoggedTurn? {
        guard turns.indices.contains(index) else { return nil }
        return turns[index]
    }

    /// Saves a score only when the quoted words are really in that answer.
    func save(skill: String, index: Int, level: Int, evidence: String) -> Bool {
        guard let turn = turn(at: index) else { return false }
        let quote = evidence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !quote.isEmpty, turn.answer.localizedCaseInsensitiveContains(quote) else { return false }
        scores.append(SimulationSavedScore(index: index, skill: skill, level: min(max(level, 0), 3), evidence: quote))
        return true
    }
}

// MARK: - Tool arguments

// Empty-ish arguments, because a tool must take a guided struct.
@Generable
struct ListTurnsArguments {
    @Guide(description: "Set to true to list the logged turns.")
    var list: Bool
}

@Generable
struct GetTurnArguments {
    @Guide(description: "Zero-based index of the logged turn.")
    var index: Int
}

@Generable
struct GetRubricArguments {
    @Guide(description: "The skill name from the rubric list.", .anyOf(SimulationRubrics.skillNames))
    var skill: String
}

@Generable
struct SaveScoreArguments {
    @Guide(description: "The skill name from the rubric list.", .anyOf(SimulationRubrics.skillNames))
    var skill: String
    @Guide(description: "Zero-based index of the turn being scored.")
    var index: Int
    @Guide(.range(0...3))
    var level: Int
    @Guide(description: "Exact words copied from the user's answer. Never invent words.")
    var evidence: String
}

// MARK: - Tools

/// Lists every logged turn with its index, skill, question and answer.
struct ListTurnsTool: Tool {
    let store: SimulationScoreStore
    var name: String { "listTurns" }
    var description: String { "Lists the logged practice turns with index, skill, question and answer. Call this first." }

    func call(arguments: ListTurnsArguments) async throws -> String {
        let text = await MainActor.run {
            store.turns.enumerated().map { index, turn in
                "\(index) | \(turn.skill) | Q: \(turn.question) | A: \(turn.answer)"
            }.joined(separator: "\n")
        }
        return text.isEmpty ? "No logged turns." : text
    }
}

/// Returns the question, answer and skill for one turn.
struct GetTurnTool: Tool {
    let store: SimulationScoreStore
    var name: String { "getTurn" }
    var description: String { "Returns the skill, question and answer for one logged turn by index." }

    func call(arguments: GetTurnArguments) async throws -> String {
        let text = await MainActor.run {
            guard let turn = store.turn(at: arguments.index) else { return "No turn at index \(arguments.index)." }
            return "Skill: \(turn.skill)\nQuestion: \(turn.question)\nAnswer: \(turn.answer)"
        }
        return text
    }
}

/// Returns one rubric card: the skill name and the words for levels 0 to 3.
struct GetRubricTool: Tool {
    var name: String { "getRubric" }
    var description: String { "Returns the rubric card for one skill: the words for levels 0, 1, 2 and 3." }

    func call(arguments: GetRubricArguments) async throws -> String {
        let card = SimulationRubrics.card(for: arguments.skill)
        let lines = card.levels.enumerated().map { "\($0.offset): \($0.element)" }
        return "Skill: \(card.skill)\n" + lines.joined(separator: "\n")
    }
}

/// Saves one score for one turn if the quoted evidence is in the answer.
struct SaveScoreTool: Tool {
    let store: SimulationScoreStore
    var name: String { "saveScore" }
    var description: String { "Saves one score (level 0-3) for one turn, with exact words copied from the user's answer as evidence." }

    func call(arguments: SaveScoreArguments) async throws -> String {
        let saved = await MainActor.run {
            store.save(
                skill: arguments.skill,
                index: arguments.index,
                level: arguments.level,
                evidence: arguments.evidence
            )
        }
        return saved ? "Saved." : "Rejected: the evidence is not in that answer or the index is wrong."
    }
}
