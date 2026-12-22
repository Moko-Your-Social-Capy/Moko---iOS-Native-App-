//
//  QuestBriefStore.swift
//  Moko
//
//  Remembers each quest's briefing (scene, who, goal and its Mission Bank situation).
//
//  Why: the briefing used to be regenerated every time the quest screen opened, and the
//  debrief guessed the situation again from the title. The user could read one thing and
//  then be debriefed about another. Now the briefing is written once, saved here, and both
//  screens read the same copy.
//
//  UserDefaults (like DebriefDraftStore), so no SwiftData schema change is needed.
//

import Foundation

/// One saved briefing.
struct SavedQuestBrief: Codable, Equatable {
    var scene: String
    var who: String
    var goal: String
    /// The Mission Bank situation the briefing came from, for the debrief's questions.
    var templateID: String
    /// Ways to do the quest (small, steady, bold). Optional so old saved briefings still load.
    var options: [QuestGoalOption]? = nil
    /// True for missions DailyMissionService made, so they are never mistaken for the user's own quest.
    /// Optional so briefings saved before this field existed still load.
    var isDailyMission: Bool? = nil
}

enum QuestBriefStore {
    private static let prefix = "moko.questBrief."

    private static func key(for questID: UUID) -> String {
        prefix + questID.uuidString
    }

    static func save(_ brief: SavedQuestBrief, for questID: UUID) {
        guard let data = try? JSONEncoder().encode(brief) else { return }
        UserDefaults.standard.set(data, forKey: key(for: questID))
    }

    static func load(for questID: UUID) -> SavedQuestBrief? {
        guard let data = UserDefaults.standard.data(forKey: key(for: questID)) else { return nil }
        return try? JSONDecoder().decode(SavedQuestBrief.self, from: data)
    }

    /// Forgets one quest's briefing, e.g. after the user edits what the quest is about.
    static func remove(for questID: UUID) {
        UserDefaults.standard.removeObject(forKey: key(for: questID))
    }

    /// Wipes every briefing — used when the signed-in account is deleted.
    static func clearAll() {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }
}

extension SavedQuestBrief {
    init(_ card: QuestCard) {
        self.init(scene: card.scene, who: card.who, goal: card.goal, templateID: card.templateID)
    }
}
