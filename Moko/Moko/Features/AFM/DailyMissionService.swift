//
//  DailyMissionService.swift
//  Moko
//
//  Purpose: Ensures the Overview always has today's mission and seeds daily category variety.
//  Contents:
//    - DailyMissionService: weakest-stat targeting (via Scoring.swift), preparation difficulty ramp,
//      custom-quest anchoring, and daily mission creation/seeding using MissionCardService.swift.
//
//  How today's mission is chosen (AFM writes it; see MokoMissionInvention.swift):
//    • Real situation: the user's upcoming custom quest (the mission is a stepping stone toward it,
//      starting easy and reaching the quest's own difficulty the day before), else the custom quest
//      they did in the last week (the mission builds on it). The quest's matched bank situation
//      only names the kind of move.
//    • Skill: always the user's WEAKEST stat over their recent debriefs, with the goal shaped to
//      practise it. With no real situation, its difficulty follows that score
//      (growth → easy, steady → medium, strength → hard).
//    • The debrief still scores all four stats equally either way.
//
//  Called from `MokoRootView`'s `.task`. Debug tip: if missions appear twice,
//  check that nothing else calls `ensureDailyMission` without awaiting it.
//

import Foundation
import SwiftData

@MainActor
enum DailyMissionService {

    /// Life areas rotated per day for the given user profile (never work/dating where ineligible).
    private static func categoryRotation(for persona: UserPersona) -> [QuestCategory] {
        let allowed = persona.allowedDailyCategories
        return allowed.isEmpty ? [.friends, .family] : allowed
    }

    /// Which bank missions practise each stat best across job, college, business, friends, dating and family.
    private static let templateIDsByStat: [Stat: [String]] = [
        .courage: ["college-speak-up-seminar", "college-introduce-new-class",
                   "work-speak-up-meeting", "work-introduce-new-job",
                   "business-follow-up-client", "dating-first-message", "dating-partner-appreciation",
                   "friends-suggest-hangout", "family-share-small"],
        .clarity: ["college-decline-extra-task", "work-decline-extra", "business-decline-scope-creep",
                   "dating-suggest-place", "dating-end-it",
                   "friends-turn-down-plan", "family-ask-help", "family-visit-boundary"],
        .presence: ["college-clarify-project-role", "work-correct-boss", "business-clarify-delivery",
                    "friends-admit-dont-know", "family-correct-narrative",
                    "dating-exclusivity", "dating-partner-appreciation"],
        .warmth: ["college-feedback-professor", "dating-name-what-you-felt", "dating-partner-appreciation",
                  "friends-bring-up-distance", "family-unspoken-thing",
                  "friends-say-hurt", "work-feedback-after-mistake", "business-follow-up-client"],
    ]

    // MARK: - Date helpers

    /// A custom quest done within this many days still shapes the daily mission.
    private static let recentQuestDays = 7

    /// How many recent Insights records decide the weakest stat. Older ones (and the onboarding
    /// baseline) stop counting, so the daily mission follows how the user is doing now.
    private static let recentInsightsCount = 5

    /// 1 on 1 January, 365 (or 366) on 31 December. Used to rotate missions day by day.
    private static func dayOfYear(_ date: Date = .now, calendar: Calendar = .current) -> Int {
        calendar.ordinality(of: .day, in: .year, for: date) ?? 1
    }

    /// Whole days from today until `quest`'s day, never less than 1.
    private static func daysUntil(_ quest: Quest, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: .now)
        let end = calendar.startOfDay(for: quest.date)
        return max(1, calendar.dateComponents([.day], from: start, to: end).day ?? 1)
    }

    // MARK: - Template choice

    /// Returns templates that fit `persona` and contain none of its forbidden role/relationship terms.
    private static func safeTemplates(for persona: UserPersona, category: QuestCategory?) -> [MissionTemplate] {
        let base = MissionBank.eligibleTemplates(for: persona, category: category)
        let clean = base.filter {
            persona.violatedTerm(in: "\($0.title) \($0.scene) \($0.who) \($0.goal)") == nil
        }
        return clean.isEmpty ? base : clean
    }

    /// The template for a day when there is nothing more specific to practise,
    /// strictly filtered to the user's life stage, relationship status and age.
    private static func templateForDay(_ dayOfYear: Int, persona: UserPersona = .current) -> MissionTemplate {
        let rotation = categoryRotation(for: persona)
        let category = rotation[dayOfYear % rotation.count]
        let pool = safeTemplates(for: persona, category: category)
        if !pool.isEmpty {
            return pool[dayOfYear % pool.count]
        }
        let fallbackPool = safeTemplates(for: persona, category: nil)
        return fallbackPool[dayOfYear % max(1, fallbackPool.count)]
    }

    /// The weakest stat and its average over the most recent `modelDebrief` observations,
    /// or nil if there is insufficient debrief history (never uses onboarding or fallback).
    static func weakestStat(in modelContext: ModelContext) -> (stat: Stat, score: Int)? {
        DebriefScoring.weakestStat(in: modelContext, recentDebriefLimit: recentInsightsCount)
    }

    /// The stat with the lowest average across `records`. Ties go to `Stat.allCases` order.
    static func weakestStat(of records: [[Stat: Int]]) -> (stat: Stat, score: Int)? {
        guard !records.isEmpty else { return nil }
        let averages = Stat.allCases.map { stat in
            (stat, records.reduce(0) { $0 + ($1[stat] ?? 0) } / records.count)
        }
        return averages.min { $0.1 < $1.1 }.map { (stat: $0.0, score: $0.1) }
    }

    /// The difficulty that fits a score: growth → easy, steady → medium, strength → hard.
    static func difficulty(forScore score: Int) -> Difficulty {
        switch Band(score: score) {
        case .growth: return .easy
        case .steady: return .medium
        case .strength: return .hard
        }
    }

    /// Practice days start easy and reach the quest's own difficulty on the last day, never above it.
    static func preparationDifficulty(quest: Difficulty, daysRemaining: Int) -> Difficulty {
        let ramp: Difficulty = daysRemaining <= 1 ? .hard : (daysRemaining == 2 ? .medium : .easy)
        return rank(ramp) < rank(quest) ? ramp : quest
    }

    private static func rank(_ difficulty: Difficulty) -> Int {
        Difficulty.allCases.firstIndex(of: difficulty) ?? 0
    }

    /// From `pool`, the templates closest to `difficulty`, rotated day by day.
    static func pick(from pool: [MissionTemplate], near difficulty: Difficulty, dayOfYear: Int) -> MissionTemplate? {
        let distance = { (t: MissionTemplate) in abs(rank(t.difficulty) - rank(difficulty)) }
        guard let best = pool.map(distance).min() else { return nil }
        let nearest = pool.filter { distance($0) == best }
        return nearest[dayOfYear % nearest.count]
    }

    /// A bank mission that practises `stat` at a difficulty that fits `score`,
    /// filtered strictly to `persona` (life stage, relationship status and age).
    static func templateForStat(_ stat: Stat, score: Int, dayOfYear: Int, persona: UserPersona = .current) -> MissionTemplate {
        let ids = Set(templateIDsByStat[stat] ?? [])
        let matching = safeTemplates(for: persona, category: nil)
            .filter { ids.contains($0.id) }
        return pick(from: matching, near: difficulty(forScore: score), dayOfYear: dayOfYear)
            ?? templateForDay(dayOfYear, persona: persona)
    }

    /// True when an auto-generated daily mission contradicts the user's current profile or age.
    /// Never flags user-written custom quests or completed/debriefed quests.
    private static func isStalePersonaMismatch(_ quest: Quest, persona: UserPersona) -> Bool {
        guard isDailyMission(quest), !quest.isCompleted, !quest.debriefRecorded else { return false }
        if !persona.allowedDailyCategories.contains(quest.category) { return true }
        if let brief = QuestBriefStore.load(for: quest.id),
           let template = MissionBank.template(id: brief.templateID),
           !template.lifeStages.isEmpty,
           !template.fits(persona) {
            return true
        }
        return persona.violatedTerm(in: "\(quest.title) \(quest.notes)") != nil
    }

    /// The soonest unfinished custom quest set for a later day (not today).
    static func upcomingCustomQuest(from existingQuests: [Quest], calendar: Calendar = .current) -> Quest? {
        let now = Date.now
        return existingQuests
            .filter { !$0.isFromLibrary && !$0.isCompleted && !calendar.isDateInToday($0.date) && $0.date > now }
            .min(by: { $0.date < $1.date })
    }

    /// The custom quest the user did most recently (within `recentQuestDays`), skipping daily missions.
    static func recentCustomQuest(from existingQuests: [Quest], calendar: Calendar = .current) -> Quest? {
        let now = Date.now
        let cutoff = calendar.date(byAdding: .day, value: -recentQuestDays, to: now) ?? now
        return existingQuests
            .filter { !$0.isFromLibrary && $0.date <= now && $0.date >= cutoff && !isDailyMission($0) }
            .max(by: { $0.date < $1.date })
    }

    /// True for quests this service made. Briefings saved before the flag existed have no flag:
    /// a daily mission's notes are exactly its card goal, which a user-written quest almost never is.
    static func isDailyMission(_ quest: Quest) -> Bool {
        guard let brief = QuestBriefStore.load(for: quest.id) else { return false }
        return brief.isDailyMission ?? (brief.goal == quest.notes)
    }

    /// The bank situation a custom quest practises, without AFM: its saved briefing's, else the
    /// closest by words. Used by the instant fallback; the real run can ask AFM (`preparationAnchor`).
    static func savedOrClosestTemplate(for quest: Quest) -> MissionTemplate {
        QuestBriefStore.load(for: quest.id).flatMap { MissionBank.template(id: $0.templateID) }
            ?? MissionBank.closestTemplate(
                title: quest.title,
                text: quest.notes,
                category: quest.category,
                persona: .current
            )
    }

    /// The bank situation behind a custom quest plus a one-line description of it.
    /// If the quest has no briefing yet, one is written and saved now, so the quest screen,
    /// its debrief and the daily missions all agree on what it is about.
    private static func questAnchor(for quest: Quest) async -> (template: MissionTemplate, about: String) {
        let questID = quest.id
        let title = quest.title
        if let saved = QuestBriefStore.load(for: questID), let template = MissionBank.template(id: saved.templateID) {
            return (template, "\(title). Goal: \(saved.goal)")
        }
        let input = CustomQuestInput(title: title, notes: quest.notes, category: quest.category,
                                     difficulty: Difficulty(intensity: quest.intensity), date: quest.date)
        let (card, template) = await QuestCardService.customCard(input)
        // The user may have opened the quest meanwhile; keep the briefing they already saw.
        if let saved = QuestBriefStore.load(for: questID), let template = MissionBank.template(id: saved.templateID) {
            return (template, "\(title). Goal: \(saved.goal)")
        }
        QuestBriefStore.save(SavedQuestBrief(card), for: questID)
        return (template, "\(title). Goal: \(card.goal)")
    }

    // MARK: - Overview daily mission

    /// The run that is creating today's mission right now, if any. A second caller
    /// waits for this one instead of creating a duplicate mission.
    // Share only the saved ID; the quest itself stays in its SwiftData context.
    private static var runningMission: Task<PersistentIdentifier?, Never>?

    /// True while `seedRemainingCategories` is working, so two copies never run at once.
    private static var isSeeding = false

    /// Ensures today's featured (Overview) mission exists in SwiftData.
    /// Returns it immediately if it already exists; otherwise creates one via AFM / bank fallback.
    /// Safe to call from several screens at once: only one mission is ever created.
    @discardableResult
    static func ensureDailyMission(in modelContext: ModelContext, existingQuests: [Quest]) async -> Quest? {
        if let runningMission {
            guard let identifier = await runningMission.value else { return nil }
            // Read the shared quest through the caller's own SwiftData context.
            return modelContext.model(for: identifier) as? Quest
        }
        let run = Task { @MainActor in
            let quest = await makeDailyMission(in: modelContext, existingQuests: existingQuests)
            return quest?.persistentModelID
        }
        runningMission = run
        // `defer` clears the guard when this function finishes, so tomorrow can run again.
        defer { runningMission = nil }
        guard let identifier = await run.value else { return nil }
        // Resolve the ID here so a model is never returned across task boundaries.
        return modelContext.model(for: identifier) as? Quest
    }

    private static func makeDailyMission(in modelContext: ModelContext, existingQuests: [Quest]) async -> Quest? {
        let calendar = Calendar.current
        let today = dayOfYear(calendar: calendar)
        let persona = UserPersona.current

        // Remove unfinished auto-generated daily missions that contradict the user's current
        // persona or age (for example, old manager/office missions saved for a college student).
        // Never touch user-written custom quests or completed/debriefed quests.
        let staleQuests = existingQuests.filter {
            calendar.isDateInToday($0.date) && isStalePersonaMismatch($0, persona: persona)
        }
        let staleIDs = Set(staleQuests.map(\.id))
        if !staleQuests.isEmpty {
            for stale in staleQuests {
                modelContext.delete(stale)
            }
            modelContext.saveOrLog("stale mismatched daily missions")
        }
        let activeQuests = staleIDs.isEmpty ? existingQuests : existingQuests.filter { !staleIDs.contains($0.id) }

        // 1. A quest that is in progress or waiting for its debrief wins.
        if let existing = Quest.overviewMission(from: activeQuests) {
            return existing
        }

        // 2. A custom quest the user set for today.
        if let todaysCustom = activeQuests.first(where: { calendar.isDateInToday($0.date) && !$0.isFromLibrary }) {
            startSeeding(in: modelContext, existingQuests: activeQuests,
                         featuredCategory: todaysCustom.category, dayOfYear: today)
            return todaysCustom
        }

        // 3. Otherwise make a new one: prepare for an upcoming quest, or practise the weakest stat.
        let template: MissionTemplate
        let difficulty: Difficulty
        var category: QuestCategory?
        var dayNumber = today
        var totalDays = 1
        let weakest = weakestStat(in: modelContext)
        // Every mission practises the weakest skill; the real situation is added below if there is one.
        var focus = MissionFocus(skill: weakest?.stat, skillScore: weakest?.score)
        let scoreDifficulty = weakest.map { self.difficulty(forScore: $0.score) }

        if let upcoming = upcomingCustomQuest(from: activeQuests, calendar: calendar) {
            let daysRemaining = daysUntil(upcoming, calendar: calendar)
            totalDays = max(daysRemaining + 1, 3)
            dayNumber = max(1, totalDays - daysRemaining)
            let anchor = await questAnchor(for: upcoming)
            template = anchor.template
            focus.realSituation = anchor.about
            focus.isUpcoming = true
            category = upcoming.category
            difficulty = preparationDifficulty(quest: Difficulty(intensity: upcoming.intensity),
                                               daysRemaining: daysRemaining)
        } else if let recent = recentCustomQuest(from: activeQuests, calendar: calendar) {
            let anchor = await questAnchor(for: recent)
            template = anchor.template
            focus.realSituation = anchor.about
            category = recent.category
            difficulty = scoreDifficulty ?? Difficulty(intensity: recent.intensity)
        } else {
            template = weakest.map { templateForStat($0.stat, score: $0.score, dayOfYear: today, persona: persona) }
                ?? templateForDay(today, persona: persona)
            difficulty = scoreDifficulty ?? template.difficulty
        }

        // AFM writes the mission around `focus`; the bank text is shown only if every try fails.
        let card = await QuestCardService.freshDailyCard(
            from: template,
            recentTitles: activeQuests.prefix(10).map(\.title),
            seed: "moko-daily-\(today)-\(persona.lifeStage?.rawValue ?? "any")-\(weakest?.stat.rawValue ?? "standard")",
            dayNumber: dayNumber,
            totalDays: totalDays,
            category: category,
            difficulty: difficulty,
            focus: focus
        )

        let dailyQuest = makeQuest(from: card)
        modelContext.insert(dailyQuest)
        modelContext.saveOrLog("daily mission")

        startSeeding(in: modelContext, existingQuests: activeQuests + [dailyQuest],
                     featuredCategory: card.category, dayOfYear: today)
        return dailyQuest
    }

    // MARK: - Quests list variety seeding

    /// Starts `seedRemainingCategories` in the background, unless it is already running.
    /// `Task { }` lets today's mission show right away instead of waiting for the extra quests.
    private static func startSeeding(in modelContext: ModelContext,
                                     existingQuests: [Quest],
                                     featuredCategory: QuestCategory,
                                     dayOfYear: Int) {
        guard !isSeeding else { return }
        isSeeding = true
        Task {
            defer { isSeeding = false }
            await seedRemainingCategories(in: modelContext, existingQuests: existingQuests,
                                          featuredCategory: featuredCategory, dayOfYear: dayOfYear)
        }
    }

    /// Creates one quest for each allowed life area that has none today, so the Quests tab
    /// shows variety that matches the user's life stage, relationship status and age.
    private static func seedRemainingCategories(
        in modelContext: ModelContext,
        existingQuests: [Quest],
        featuredCategory: QuestCategory,
        dayOfYear: Int
    ) async {
        let calendar = Calendar.current
        let persona = UserPersona.current
        let todayCategories = Set(
            existingQuests
                .filter { calendar.isDateInToday($0.date) && !$0.isFromLibrary }
                .map(\.category)
        )
        let recentTitles = existingQuests.prefix(15).map(\.title)
        let weakest = weakestStat(in: modelContext)
        let difficulty = weakest.map { self.difficulty(forScore: $0.score) } ?? .easy
        let remaining = categoryRotation(for: persona).filter { !todayCategories.contains($0) }
        guard !remaining.isEmpty else { return }

        for (offset, category) in remaining.enumerated() {
            let pool = safeTemplates(for: persona, category: category)
            // A different offset per category, so each one gets a different fitting bank mission.
            guard let template = pick(from: pool, near: difficulty, dayOfYear: dayOfYear + offset + 1) else { continue }

            let card = await QuestCardService.freshDailyCard(
                from: template,
                recentTitles: recentTitles,
                seed: "moko-variety-\(dayOfYear)-\(persona.lifeStage?.rawValue ?? "any")-\(category.rawValue)",
                dayNumber: dayOfYear + offset + 1,
                difficulty: difficulty,
                focus: MissionFocus(skill: weakest?.stat, skillScore: weakest?.score)
            )
            modelContext.insert(makeQuest(from: card))
        }
        modelContext.saveOrLog("category quests")
    }

    /// A new, unsaved quest for today from an AFM / bank card. Its briefing is saved too, so the
    /// quest screen and the debrief use this exact card instead of re-imagining it.
    private static func makeQuest(from card: QuestCard) -> Quest {
        let quest = Quest(
            ownerID: CurrentUser.localID,
            title: card.title,
            notes: card.goal,
            intensity: card.difficulty.intensity,
            category: card.category,
            date: .now
        )
        var brief = SavedQuestBrief(card)
        brief.isDailyMission = true
        QuestBriefStore.save(brief, for: quest.id)
        return quest
    }

    // MARK: - Synchronous fallback

    /// An instant (no AFM) mission from the bank, so the Overview is never empty while
    /// the real one is being made. NOT saved: it is a new, unsaved `Quest` on every call.
    static func todayFallbackQuest(existingQuests: [Quest] = [], lowestStat: (stat: Stat, score: Int)? = nil) -> Quest {
        let today = dayOfYear()
        let persona = UserPersona.current

        let template: MissionTemplate
        if let upcoming = upcomingCustomQuest(from: existingQuests) {
            template = savedOrClosestTemplate(for: upcoming)
        } else if let lowestStat {
            template = templateForStat(lowestStat.stat, score: lowestStat.score, dayOfYear: today, persona: persona)
        } else {
            template = templateForDay(today, persona: persona)
        }

        return Quest(
            ownerID: CurrentUser.localID,
            title: template.title,
            notes: template.goal,
            intensity: template.difficulty.intensity,
            category: template.category,
            date: .now
        )
    }
}
