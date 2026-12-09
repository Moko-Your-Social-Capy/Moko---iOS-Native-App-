//
//  DailyMissionService.swift
//  Moko
//
//  Makes sure the Overview always has today's mission (never "No Active Quest").
//  Missions come from the Mission Bank; AFM may freshen the wording
//  (`QuestCardService.freshDailyCard` in MokoMissionInvention.swift).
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

    /// The four life areas with Mission Bank templates, cycled one per day.
    private static let categoryRotation: [QuestCategory] = [
        .work, .friends, .dating, .family
    ]

    /// Which bank missions practise each stat best.
    private static let templateIDsByStat: [Stat: [String]] = [
        .courage: ["work-speak-up-meeting", "work-introduce-new-job", "dating-first-message",
                   "friends-suggest-hangout", "family-share-small"],
        .clarity: ["work-decline-extra", "dating-suggest-place", "dating-end-it",
                   "friends-turn-down-plan", "family-ask-help", "family-visit-boundary"],
        .presence: ["work-correct-boss", "friends-admit-dont-know", "family-correct-narrative",
                    "dating-exclusivity"],
        .warmth: ["dating-name-what-you-felt", "friends-bring-up-distance", "family-unspoken-thing",
                  "friends-say-hurt", "work-feedback-after-mistake"],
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

    /// The template for a day when there is nothing more specific to practise.
    private static func templateForDay(_ dayOfYear: Int) -> MissionTemplate {
        let all = MissionBank.all
        let category = categoryRotation[dayOfYear % categoryRotation.count]
        let pool = all.filter { $0.category == category }
        guard !pool.isEmpty else { return all[dayOfYear % all.count] }
        return pool[dayOfYear % pool.count]
    }

    /// The weakest stat and its average over the most recent Insights records,
    /// or nil if the user has no Insights yet.
    static func weakestStat(in modelContext: ModelContext) -> (stat: Stat, score: Int)? {
        // SwiftData fetch, newest first, so `fetchLimit` keeps only the recent records.
        var descriptor = FetchDescriptor<InsightsModel>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = recentInsightsCount
        guard let records = try? modelContext.fetch(descriptor), !records.isEmpty else {
            return nil
        }
        return weakestStat(of: records.map {
            [.courage: $0.courage, .clarity: $0.clarity, .presence: $0.presence, .warmth: $0.warmth]
        })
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

    /// A bank mission that practises `stat` at a difficulty that fits `score`, rotating day by day.
    static func templateForStat(_ stat: Stat, score: Int, dayOfYear: Int) -> MissionTemplate {
        let ids = templateIDsByStat[stat] ?? []
        let matching = MissionBank.all.filter { ids.contains($0.id) }
        return pick(from: matching, near: difficulty(forScore: score), dayOfYear: dayOfYear)
            ?? templateForDay(dayOfYear)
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
            ?? MissionBank.closestTemplate(title: quest.title, text: quest.notes, category: quest.category)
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

        // 1. A quest that is in progress or waiting for its debrief wins.
        if let existing = Quest.overviewMission(from: existingQuests) {
            return existing
        }

        // 2. A custom quest the user set for today.
        if let todaysCustom = existingQuests.first(where: { calendar.isDateInToday($0.date) && !$0.isFromLibrary }) {
            startSeeding(in: modelContext, existingQuests: existingQuests,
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

        if let upcoming = upcomingCustomQuest(from: existingQuests, calendar: calendar) {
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
        } else if let recent = recentCustomQuest(from: existingQuests, calendar: calendar) {
            let anchor = await questAnchor(for: recent)
            template = anchor.template
            focus.realSituation = anchor.about
            category = recent.category
            difficulty = scoreDifficulty ?? Difficulty(intensity: recent.intensity)
        } else {
            template = weakest.map { templateForStat($0.stat, score: $0.score, dayOfYear: today) } ?? templateForDay(today)
            difficulty = scoreDifficulty ?? template.difficulty
        }

        // AFM writes the mission around `focus`; the bank text is shown only if every try fails.
        let card = await QuestCardService.freshDailyCard(
            from: template,
            recentTitles: existingQuests.prefix(10).map(\.title),
            seed: "moko-daily-\(today)-\(weakest?.stat.rawValue ?? "standard")",
            dayNumber: dayNumber,
            totalDays: totalDays,
            category: category,
            difficulty: difficulty,
            focus: focus
        )

        let dailyQuest = makeQuest(from: card)
        modelContext.insert(dailyQuest)
        modelContext.saveOrLog("daily mission")

        startSeeding(in: modelContext, existingQuests: existingQuests + [dailyQuest],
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

    /// Creates one quest for each life area that has none today, so the Quests tab
    /// shows variety and not just today's featured mission.
    private static func seedRemainingCategories(
        in modelContext: ModelContext,
        existingQuests: [Quest],
        featuredCategory: QuestCategory,
        dayOfYear: Int
    ) async {
        let calendar = Calendar.current
        let todayCategories = Set(
            existingQuests
                .filter { calendar.isDateInToday($0.date) && !$0.isFromLibrary }
                .map(\.category)
        )
        let recentTitles = existingQuests.prefix(15).map(\.title)
        let weakest = weakestStat(in: modelContext)
        let difficulty = weakest.map { self.difficulty(forScore: $0.score) } ?? .easy
        let remaining = categoryRotation.filter { !todayCategories.contains($0) }
        guard !remaining.isEmpty else { return }

        for (offset, category) in remaining.enumerated() {
            let pool = MissionBank.all.filter { $0.category == category }
            // A different offset per category, so each one gets a different bank mission.
            // The difficulty follows the user's weakest score, like the daily mission.
            guard let template = pick(from: pool, near: difficulty, dayOfYear: dayOfYear + offset + 1) else { continue }

            let card = await QuestCardService.freshDailyCard(
                from: template,
                recentTitles: recentTitles,
                seed: "moko-variety-\(dayOfYear)-\(category.rawValue)",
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

        let template: MissionTemplate
        if let upcoming = upcomingCustomQuest(from: existingQuests) {
            template = savedOrClosestTemplate(for: upcoming)
        } else if let lowestStat {
            template = templateForStat(lowestStat.stat, score: lowestStat.score, dayOfYear: today)
        } else {
            template = templateForDay(today)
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
