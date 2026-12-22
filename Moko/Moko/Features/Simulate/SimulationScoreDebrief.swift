//
//  SimulationScoreDebrief.swift
//  Moko
//
//  The scoring debrief file from the design notes. It scores the user's
//  answers after the scene with AFM tool calls: list the turns, get one
//  rubric card, save one score with quoted evidence. Totals are computed
//  in Swift. Nerves/SUDS ratings are never scored here.
//

import Foundation
import FoundationModels

@MainActor
enum SimulationScoreDebrief {

    /// Scores every logged turn and returns the short report.
    static func score(turns: [SimulationLoggedTurn]) async -> SimulationReport {
        guard !turns.isEmpty else {
            return SimulationJudge.makeReport(levelsBySkill: [:])
        }

        let store = SimulationScoreStore.shared
        // Start with a fresh temporary array of turns and an empty score array.
        store.begin(turns: turns)

        // Let AFM use the tools when the on-device model is available.
        if AFM.isAvailable {
            let tools: [any Tool] = [
                ListTurnsTool(store: store),
                GetTurnTool(store: store),
                GetRubricTool(),
                SaveScoreTool(store: store)
            ]
            _ = try? await AFM.runWithTools(
                tools,
                instructions: instructions,
                prompt: "Score every logged turn now. Use the tools only, then say done."
            )
        }

        // Keep the saved tool scores, and score any turn the model missed.
        var levelsBySkill: [String: [Int]] = [:]
        var scoredIndexes = Set<Int>()
        for saved in store.scores {
            levelsBySkill[saved.skill, default: []].append(saved.level)
            scoredIndexes.insert(saved.index)
        }

        for (index, turn) in turns.enumerated() where !scoredIndexes.contains(index) {
            let card = SimulationRubrics.card(for: turn.skill)
            let level = await SimulationJudge.judge(card: card, question: turn.question, answer: turn.answer) ?? 0
            levelsBySkill[turn.skill, default: []].append(level)
        }

        // The temporary arrays are no longer needed after the report is built.
        store.clear()
        return SimulationJudge.makeReport(levelsBySkill: levelsBySkill)
    }

    private static let instructions = """
    You score a practice conversation for speaking skills only, one answer at a time.
    Steps:
    1. Call listTurns to see every logged turn with its index, skill, question and answer.
    2. For each turn, call getRubric with the turn's skill to read that card.
    3. Call saveScore for that turn with the skill, the turn index, a level 0-3 from the card, and exact words copied from the user's answer as evidence.
    Rules:
    - Use only the words of the matching card to pick the level.
    - Never invent evidence. Copy exact words from the answer.
    - Score each turn once.
    - Do not score nerves, anxiety or SUDS ratings.
    - Do not change the user's words, and never coach or judge the user as a person.
    - A short, kind reply when all turns are saved.
    """
}
