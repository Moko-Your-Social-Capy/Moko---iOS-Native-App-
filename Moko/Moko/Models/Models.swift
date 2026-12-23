//
//  Models.swift
//  Moko
//
//  All data types in one place: the SwiftData models, plain value models,
//  and the small enums they use. Merged from the former per-type files.
//

import Foundation
import OSLog
import SwiftData
import SwiftUI


// ==========================================================================
// MARK: - Profile
// ==========================================================================


/// `@Model` tells SwiftData to save this class to the phone's database.
@Model
final class Profile: Identifiable {
    var userID = UUID()

    /// The display name shown on the Profile tab.
    var username: String
    /// Optional @username.
    var handle: String?
    /// One of "13–17", "18–24", ... or `nil` if the user prefers not to say.
    var ageRange: String?
    var age: Int

    /// `.externalStorage` saves big data (the photo) in a separate file instead of inside the database.
    @Attribute(.externalStorage)
    var profileImageData: Data?

    /// Experience points. They decide the level and which Moko costumes are unlocked.
    var xp: Int
    /// Days in a row with practice, now and the best ever.
    var currentStreak: Int
    var longestStreak: Int
    var lastActivityDate: Date?

    var createdAt: Date
    var updatedAt: Date

    init(
        userID: UUID = UUID(),
        username: String = "",
        handle: String? = nil,
        ageRange: String? = nil,
        age: Int,
        profileImageData: Data? = nil,
        xp: Int = 0,
        currentStreak: Int = 0,
        longestStreak: Int = 0,
        lastActivityDate: Date? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.userID = userID
        self.username = username
        self.handle = handle
        self.ageRange = ageRange
        self.age = age
        self.profileImageData = profileImageData
        self.xp = xp
        self.currentStreak = currentStreak
        self.longestStreak = longestStreak
        self.lastActivityDate = lastActivityDate
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// ==========================================================================
// MARK: - QuestModels
// ==========================================================================


// MARK: - Model

// `nonisolated` lets these simple enums be used from any thread (SwiftData saves them in the background).
nonisolated enum QuestIntensity: String, CaseIterable, Identifiable, Codable, Hashable {
    case easy = "Easy"
    case medium = "Medium"
    case hard = "Hard"

    var id: String { rawValue }

    /// XP shown on the quest card.
    var xp: Int {
        switch self {
        case .easy:   return 100
        case .medium: return 150
        case .hard:   return 200
        }
    }
}

nonisolated enum QuestCategory: String, CaseIterable, Identifiable, Codable, Hashable {
    case work = "Work"
    case dating = "Dating"
    case friends = "Friends"
    case family = "Family"
    case others = "Others"

    var id: String { rawValue }

    /// SF Symbol shown on chips and cards.
    var symbol: String {
        switch self {
        case .work:    return "briefcase.fill"
        case .dating:  return "heart.fill"
        case .friends: return "person.2.fill"
        case .family:  return "person.3.fill"
        case .others:  return "ellipsis"
        }
    }
}

/// A custom quest saved in the SwiftData database. Every quest belongs to one user (`ownerID`).
@Model
final class Quest {
    @Attribute(.unique) var id: UUID
    /// Which user this quest belongs to.
    var ownerID: String
    var title: String
    var notes: String
    var intensity: QuestIntensity
    var category: QuestCategory
    /// Scheduled day and time.
    var date: Date
    var createdAt: Date
    /// Set when the user taps the check on the quest card. The default value lets SwiftData
    /// add this column to quests that were saved before it existed.
    var isCompleted: Bool = false
    /// Actual completion time, used for streak and time-based achievements.
    var completedAt: Date?
    /// True once this quest's XP and streak have been added to the Profile.
    var xpAwarded: Bool = false
    /// True once this quest's debrief scores have been saved as an Insights entry.
    var debriefRecorded: Bool = false
    /// Quests from the library award a specific XP amount. Nil means use the
    /// intensity's default, which is what custom quests do.
    var xp: Int?

    /// XP shown wherever the quest is listed.
    var awardedXP: Int { xp ?? intensity.xp }

    init(ownerID: String,
         title: String,
         notes: String,
         intensity: QuestIntensity,
         category: QuestCategory,
         date: Date,
         xp: Int? = nil) {
        self.id = UUID()
        self.ownerID = ownerID
        self.title = title
        self.notes = notes
        self.intensity = intensity
        self.category = category
        self.date = date
        self.createdAt = Date()
        self.isCompleted = false
        self.completedAt = nil
        self.xpAwarded = false
        self.debriefRecorded = false
        self.xp = xp
    }
}

extension Quest {
    /// Library scenarios award a specific XP amount. Custom quests leave `xp` nil.
    var isFromLibrary: Bool { xp != nil }

    /// The quest the Overview shows:
    /// 1. the earliest completed quest that still needs a debrief, otherwise
    /// 2. the soonest incomplete quest for today (or overdue).
    /// Only this device's user. Library scenarios are started from Explore and never
    /// become the daily mission. Future scheduled custom quests trigger daily preparation
    /// missions instead.
    static func overviewMission(
        from quests: [Quest],
        ownerID: String = CurrentUser.localID
    ) -> Quest? {
        let mine = quests.filter { $0.ownerID == ownerID && !$0.isFromLibrary }

        if let awaitingDebrief = mine
            .filter({ $0.isCompleted && !$0.debriefRecorded })
            .min(by: { $0.date < $1.date }) {
            return awaitingDebrief
        }

        let calendar = Calendar.current
        return mine
            .filter { !$0.isCompleted && (calendar.isDateInToday($0.date) || $0.date < .now) }
            .min(by: { $0.date < $1.date })
    }

    /// What the Overview mission card shows. Never nil:
    /// 1. `overviewMission(from:)`, otherwise
    /// 2. any custom quest scheduled today, otherwise
    /// 3. a ready-made Mission Bank quest, shown until `DailyMissionService` saves the real one.
    /// `@MainActor` because it is only used by screens, which run on the main thread.
    @MainActor
    static func todaysMission(from quests: [Quest]) -> Quest {
        if let mission = overviewMission(from: quests) {
            return mission
        }
        if let todayQuest = quests.first(where: { Calendar.current.isDateInToday($0.date) && !$0.isFromLibrary }) {
            return todayQuest
        }
        return DailyMissionService.todayFallbackQuest(existingQuests: quests)
    }
}

// MARK: - Current user

/// Who is using the app: a profile ID created on first launch and kept on the device.
/// Every quest query and new quest uses it, so each user only sees their own quests.
enum CurrentUser {
    private static let storageKey = "moko.currentUserID"

    /// The saved id, or a new one (saved for next time) on first use.
    static var localID: String {
        if let existing = UserDefaults.standard.string(forKey: storageKey) {
            return existing
        }
        let created = UUID().uuidString
        UserDefaults.standard.set(created, forKey: storageKey)
        return created
    }

    /// Forgets the device's local user, e.g. after the account is deleted.
    static func reset() {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }
}

// MARK: - Database

enum MokoDatabase {
    /// The real on-device database.
    static let shared: ModelContainer = make(inMemory: false)
    /// Throwaway database for Xcode previews.
    static let preview: ModelContainer = make(inMemory: true)

    private static func make(inMemory: Bool) -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(for: Quest.self, ActivityRecord.self, DebriefStatObservation.self, configurations: configuration)
        } catch {
            // Without a database the app can't work at all, so stopping here is intended.
            fatalError("Could not create the database: \(error)")
        }
    }
}

// MARK: - Shared style

/// Quest screens use the same small palette as the rest of the app.
enum QuestStyle {
    static var screenBg: Color { MokoColor.surface }
    static var accent: Color { MokoColor.sky }
    static var title: Color { MokoColor.night }
    static var titleBrown: Color { MokoColor.night }
    static var subtext: Color { MokoColor.night.opacity(0.75) }
    static var chipSelectedFill: Color { MokoColor.sunshineTint }
    static var chipSelectedBorder: Color { MokoColor.night }
    static var divider: Color { MokoColor.skyTint }

    static func xpColor(for _: Int) -> Color {
        MokoColor.sky
    }

    static func categoryColor(for category: QuestCategory) -> Color {
        switch category {
        case .work:    return Color(hex: 0x2B6CB0) // Blue
        case .dating:  return Color(hex: 0xB83280) // Pink-magenta (not red)
        case .friends: return Color(hex: 0x2B7A54) // Green
        case .family:  return Color(hex: 0x0F766E) // Teal
        case .others:  return Color(hex: 0x6B46C1) // Purple
        }
    }

    static func categoryTint(for category: QuestCategory) -> Color {
        switch category {
        case .work:    return Color(hex: 0xE8F1FA)
        case .dating:  return Color(hex: 0xF9EBF3)
        case .friends: return Color(hex: 0xE6F4EC)
        case .family:  return Color(hex: 0xE6F6F5)
        case .others:  return Color(hex: 0xF1ECFA)
        }
    }
}

// MARK: - Formatting

nonisolated enum QuestFormat {
    /// Tomorrow at 9:30 AM.
    static func defaultSchedule() -> Date {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        return calendar.date(bySettingHour: 9, minute: 30, second: 0, of: tomorrow) ?? tomorrow
    }

    /// "9:30 AM"
    static func timeText(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// Section header: "Tomorrow" or "Friday, 16th October".
    static func groupTitle(_ day: Date) -> String {
        let calendar = Calendar.current

        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInTomorrow(day) { return "Tomorrow" }

        let weekday = day.formatted(.dateTime.weekday(.wide))
        let month = day.formatted(.dateTime.month(.wide))
        let number = calendar.component(.day, from: day)
        return "\(weekday), \(ordinal(number)) \(month)"
    }

    /// 1 → "1st", 2 → "2nd", 11 → "11th", 23 → "23rd".
    private static func ordinal(_ number: Int) -> String {
        let suffix: String
        switch number % 100 {
        case 11, 12, 13:
            suffix = "th"
        default:
            switch number % 10 {
            case 1:  suffix = "st"
            case 2:  suffix = "nd"
            case 3:  suffix = "rd"
            default: suffix = "th"
            }
        }
        return "\(number)\(suffix)"
    }
}

// ==========================================================================
// MARK: - QuestProgress
// ==========================================================================


/// The XP and streak that a completed quest contributes.
struct QuestReward: Equatable {
    var xp: Int
    var streak: Int
}

enum QuestProgress {

    /// Marks the quest complete and awards its XP, streak and activity date once.
    /// Streak comes from `StreakService` which computes it from `ActivityRecord`
    /// rows, so every screen shares the same underlying data.
    @MainActor
    @discardableResult
    static func complete(
        _ quest: Quest,
        in context: ModelContext,
        at date: Date = .now
    ) -> QuestReward {
        if quest.modelContext == nil {
            context.insert(quest)
        }
        let profile = profile(in: context)
        quest.isCompleted = true
        if quest.completedAt == nil { quest.completedAt = date }

        if !quest.xpAwarded {
            // Single source of truth: record the activity and compute streak
            // from ActivityRecord rows via StreakService.
            let stats = StreakService.shared.recordActivity(
                type: .quest,
                referenceID: quest.id,
                in: context,
                at: date
            )

            profile.xp += quest.awardedXP
            profile.currentStreak = stats.currentStreak
            profile.longestStreak = stats.longestStreak
            profile.lastActivityDate = stats.lastActivityDate ?? date
            profile.updatedAt = date
            quest.xpAwarded = true
        }

        save(context)
        return QuestReward(xp: quest.awardedXP, streak: profile.currentStreak)
    }

    /// Saves a finished debrief as an Insights entry and makes sure the quest
    /// has been awarded. Reopening the same debrief cannot duplicate either.
    @MainActor
    @discardableResult
    static func saveDebrief(
        _ result: DebriefResult,
        for quest: Quest,
        in context: ModelContext,
        at date: Date = .now,
        calendar: Calendar = .current
    ) -> QuestReward {
        let reward = complete(quest, in: context, at: date)

        guard !quest.debriefRecorded else { return reward }

        let debriefID = UUID()
        for obs in result.observations {
            context.insert(
                DebriefStatObservation(
                    debriefID: debriefID,
                    questID: quest.id,
                    date: date,
                    skill: obs.skill,
                    score: obs.score,
                    evidenceLevel: obs.evidence,
                    evidenceWeight: obs.turnWeight,
                    relevanceConfidence: obs.relevanceConfidence,
                    quote: obs.quote,
                    source: .modelDebrief,
                    scoringVersion: ScoringConfig.version,
                    missionType: quest.category.rawValue,
                    applicable: true
                )
            )
        }

        // InsightsModel is only written as a complete 4-skill snapshot when all 4 stats have real evidence.
        if let courage = result.scores[.courage], let clarity = result.scores[.clarity],
           let presence = result.scores[.presence], let warmth = result.scores[.warmth] {
            context.insert(
                InsightsModel(
                    courage: courage,
                    clarity: clarity,
                    presence: presence,
                    warmth: warmth,
                    date: date
                )
            )
        }
        quest.debriefRecorded = true
        save(context)

        return reward
    }

    private static func profile(in context: ModelContext) -> Profile {
        if let existing = (try? context.fetch(FetchDescriptor<Profile>()))?.first {
            return existing
        }

        let newProfile = Profile(username: "", age: 0)
        context.insert(newProfile)
        return newProfile
    }

    private static func save(_ context: ModelContext) {
        do {
            try context.save()
        } catch {
            Logger.data.error("Quest progress save failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}

// ==========================================================================
// MARK: - QuestLibraryModels
// ==========================================================================


// MARK: - Quest
/// One card in the Quest Library. Rows live in the `quest_library` table in Supabase.
struct LibraryQuest: Identifiable, Hashable, Decodable {
    let id: UUID
    let category: String
    let title: String
    let imageName: String?
    /// Public URL in the `quest-library` Supabase Storage bucket. Nil until artwork is uploaded.
    let imageURL: String?
    let xp: Int
    let tintHex: String

    /// The saved quest's intensity, chosen from the XP the library awards.
    var intensity: QuestIntensity {
        switch xp {
        case ...100: return .easy
        case 101...200: return .medium
        default: return .hard
        }
    }

    /// Card artwork tint. Falls back to the original Work tint if a row has a bad hex value.
    var tint: Color {
        Color(hexString: tintHex) ?? Color(hex: 0xFAEDD9)
    }

    var artworkURL: URL? {
        guard let imageURL else { return nil }
        return URL(string: imageURL)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case category
        case title
        case xp
        case imageName = "image_name"
        case imageURL = "image_url"
        case tintHex = "tint_hex"
    }
}

// MARK: - Section
/// A category heading and the quests inside it. Sections follow the order the
/// `category_sort_order` column gives them in Supabase.
struct QuestSection: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let category: QuestCategory
    var quests: [LibraryQuest]

    /// Groups an ordered list of rows into category sections while keeping the
    /// order Supabase returned. New categories automatically become new sections;
    /// saved quests use `.others` when the app doesn't know the category yet.
    static func grouped(from quests: [LibraryQuest]) -> [QuestSection] {
        var sections: [QuestSection] = []

        for quest in quests {
            if let index = sections.firstIndex(where: { $0.title == quest.category }) {
                sections[index].quests.append(quest)
            } else {
                sections.append(
                    QuestSection(
                        title: quest.category,
                        category: QuestCategory(rawValue: quest.category) ?? .others,
                        quests: [quest]
                    )
                )
            }
        }

        return sections
    }
}

// MARK: - Hex colour
extension Color {
    /// Parses `#FAEDD9` or `FAEDD9` from the quest library's `tint_hex` column.
    init?(hexString: String) {
        var value = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }

        guard value.count == 6, let hex = UInt32(value, radix: 16) else {
            return nil
        }

        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

// ==========================================================================
// MARK: - InsightsModel
// ==========================================================================


// `@Model` turns this class into a SwiftData table, so it is saved on the device.
@Model
final class InsightsModel {
    var courage: Int
    var clarity: Int
    var presence: Int
    var warmth: Int
    var date: Date

    init(courage: Int, clarity: Int, presence: Int, warmth: Int, date: Date) {
        self.courage = courage
        self.clarity = clarity
        self.presence = presence
        self.warmth = warmth
        self.date = date
    }
}

// ==========================================================================
// MARK: - Onboarding_Question
// ==========================================================================


@Model
final class OnboardingQuestion  : Identifiable{
    
    var questionID = UUID()
    var questionText: String
    var options: [String]
    var isRequired: Bool

    init(
        questionID: UUID = UUID(),
        questionText: String,
        
        
        options: [String] = [],
        
        isRequired: Bool = true
    ) {
        self.questionID = questionID
        self.questionText = questionText
        
        
        self.options = options
       
        self.isRequired = isRequired
    }
}

// ==========================================================================
// MARK: - Onboarding_Response
// ==========================================================================


@Model
final class OnboardingResponse {
    @Attribute(.unique)
    var id: UUID

    var userID: String
    var questionID: String
    var userResponse : String

    var updatedAt: Date

    init(
        id: UUID = UUID(),
        userID: String,
        questionID: String,
        userResponse: String = "",
        updatedAt: Date = .now
    ) {
        self.id = id
        self.userID = userID
        self.questionID = questionID
        self.userResponse = userResponse
        self.updatedAt = updatedAt
    }
}

// ==========================================================================
// MARK: - Onboarding_state
// ==========================================================================


/// `@Model` tells SwiftData to save this class to the phone's database.
@Model
final class OnboardingState: Identifiable {

    var id: UUID
    /// Index of the onboarding question the user is on (0 = the first one).
    var currentStep: Int
    /// True once the user has finished onboarding.
    var isCompleted: Bool
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        currentStep: Int = 0,
        isCompleted: Bool = false,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.currentStep = currentStep
        self.isCompleted = isCompleted
        self.updatedAt = updatedAt
    }
}

// ==========================================================================
// MARK: - OverviewData
// ==========================================================================


struct OverviewData {
    /// Today's average scores (all zero if there is no debrief today).
    let insights: InsightsScores
    /// Minutes spent on calm down exercises today
    let calmDownMinutes: Int
    /// Calm down minutes for the last six days, oldest first
    let calmDownBars: [Double]

    init(insights records: [InsightsModel],
         observations: [DebriefStatObservation] = [],
         calmDowns: [CalmDownModel],
         now: Date = .now,
         calendar: Calendar = .current) {
        let todaysObs = observations.filter {
            $0.source == .modelDebrief && $0.applicable && calendar.isDate($0.date, inSameDayAs: now)
        }
        if !todaysObs.isEmpty {
            let scores = DebriefScoring.historicalScores(observations: todaysObs, allowedSources: [.modelDebrief])
            insights = InsightsScores(
                clarity: scores[.clarity] ?? 0,
                courage: scores[.courage] ?? 0,
                presence: scores[.presence] ?? 0,
                warmth: scores[.warmth] ?? 0
            )
        } else {
            // Match InsightsView: show today's average when available, otherwise fall back
            // to the all-time average so the Overview radar matches the Insights screen.
            let todaysInsights = records.filter { calendar.isDate($0.date, inSameDayAs: now) }
            if !todaysInsights.isEmpty {
                insights = InsightsScores(records: todaysInsights)
            } else if !records.isEmpty {
                insights = InsightsScores(records: records)
            } else {
                insights = .zero
            }
        }

        let todaysCalmDowns = calmDowns.filter { calendar.isDate($0.date, inSameDayAs: now) }
        let todaysSeconds = todaysCalmDowns.reduce(0) { $0 + $1.exerciseTime }
        calmDownMinutes = Int((todaysSeconds / 60).rounded())

        // index 0 = five days ago ... index 5 = today.
        calmDownBars = (0..<6).map { index in
            let daysAgo = 5 - index
            guard let day = calendar.date(byAdding: .day, value: -daysAgo, to: now) else {
                return 0
            }

            let seconds = calmDowns
                .filter { calendar.isDate($0.date, inSameDayAs: day) }
                .reduce(0) { $0 + $1.exerciseTime }

            return seconds / 60
        }
    }
}

// ==========================================================================
// MARK: - ActivityRecord
// ==========================================================================


/// The kind of activity that can count toward a streak.
enum ActivityType: String, Codable, CaseIterable {
    case quest      = "quest"
    case debrief    = "debrief"
    case calm       = "calm"
    case practice   = "practice"
}

/// One completed activity on a particular calendar day. Only completed
/// activities are stored here, so every row counts toward the streak.
@Model
final class ActivityRecord: Identifiable {
    var id: UUID
    /// The calendar day the activity happened on (start of day in the user's calendar).
    var activityDate: Date
    /// What kind of activity it was.
    var activityType: ActivityType
    /// The quest or debrief this activity belongs to, if any.
    var referenceID: UUID?
    /// Always true: only completed activities are recorded.
    var isCompleted: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        activityDate: Date,
        activityType: ActivityType,
        referenceID: UUID? = nil,
        isCompleted: Bool = true,
        createdAt: Date = .now
    ) {
        self.id = id
        self.activityDate = activityDate
        self.activityType = activityType
        self.referenceID = referenceID
        self.isCompleted = isCompleted
        self.createdAt = createdAt
    }
}

// ==========================================================================
// MARK: - CalmDownModel
// ==========================================================================


/// One finished calm down exercise (Box Breathing, Gentle Breathing, Grounding, ...).
@Model
final class CalmDownModel: Identifiable {
    var exerciseId = UUID()
    var exerciseTitle: String
    /// Time spent in seconds (stopwatch from start to finish)
    var exerciseTime: TimeInterval
    var date: Date

    init(exerciseTitle: String, exerciseTime: TimeInterval, date: Date) {
        self.exerciseTitle = exerciseTitle
        self.exerciseTime = exerciseTime
        self.date = date
    }
}

extension ModelContext {
    /// Call this once when a calm down exercise finishes. The Summary screen reads these.
    func logCalmDown(_ title: String, seconds: TimeInterval) {
        insert(CalmDownModel(exerciseTitle: title, exerciseTime: max(0, seconds), date: Date()))
        saveOrLog("calm down session")
    }
}

// ==========================================================================
// MARK: - DebriefDraft
// ==========================================================================


struct DebriefDraft: Codable {

    struct Message: Codable {
        enum Role: String, Codable {
            case coach
            case user
            case divider
        }

        var role: Role
        var text: String
        var grade: Grade?
        var question: Int
        /// Orange emphasis words for a coach line. Optional so older drafts still load.
        var emphasis: [String]?

        init(role: Role, text: String = "", grade: Grade? = nil, question: Int = 0, emphasis: [String]? = nil) {
            self.role = role
            self.text = text
            self.grade = grade
            self.question = question
            self.emphasis = emphasis
        }
    }

    struct Grade: Codable {
        var confidence: Int?
        var score: Int?
        var note: String
        var focus: String?
        var parameterScores: [String: Int]
        /// Optional so drafts saved before this field existed still load.
        var isOffTrack: Bool?
        /// Evidence weight per parameter. Optional so older drafts still load.
        var parameterEvidence: [String: Double]?
        var parameterQuotes: [String: String]?
        var parameterEvidenceLevels: [String: String]?
        var relevanceConfidence: Int?
        /// Grounded cue words per parameter. Optional so older drafts still load.
        var parameterWords: [String: [String]]?
    }

    /// The conversation exactly as it was, including a trailing "FOLLOW-UP QUESTIONS" divider
    /// when the coach had not asked that question yet — the follow-up is re-asked on resume.
    var messages: [Message]
    var answers: [String]
    var grades: [Grade]
    /// 0 = the opening story, 1...3 = the follow-ups
    var questionNumber: Int
    /// The parameter the next answer is graded on (nil for the opening story)
    var focus: String?
}

// MARK: - Converting to and from the live types
extension DebriefDraft.Grade {
    init(_ grade: DebriefGrade) {
        self.confidence = nil
        self.score = grade.score
        self.note = grade.note
        self.focus = grade.focus?.rawValue
        self.parameterScores = Dictionary(
            uniqueKeysWithValues: grade.parameterScores.map { ($0.key.rawValue, $0.value) }
        )
        self.isOffTrack = grade.isOffTrack ? true : nil
        self.parameterEvidence = Dictionary(
            uniqueKeysWithValues: grade.parameterEvidence.map { ($0.key.rawValue, $0.value) }
        )
        self.parameterQuotes = Dictionary(
            uniqueKeysWithValues: grade.parameterQuotes.map { ($0.key.rawValue, $0.value) }
        )
        self.parameterEvidenceLevels = Dictionary(
            uniqueKeysWithValues: grade.parameterEvidenceLevels.map { ($0.key.rawValue, $0.value) }
        )
        self.relevanceConfidence = grade.relevanceConfidence
        self.parameterWords = Dictionary(
            uniqueKeysWithValues: grade.parameterWords.map { ($0.key.rawValue, $0.value) }
        )
    }

    var restored: DebriefGrade {
        DebriefGrade(
            score: score,
            note: note,
            focus: focus.flatMap(DebriefParameter.init(rawValue:)),
            parameterScores: Dictionary(
                uniqueKeysWithValues: parameterScores.compactMap { key, value in
                    DebriefParameter(rawValue: key).map { ($0, value) }
                }
            ),
            isOffTrack: isOffTrack ?? false,
            parameterEvidence: Dictionary(
                uniqueKeysWithValues: (parameterEvidence ?? [:]).compactMap { key, value in
                    DebriefParameter(rawValue: key).map { ($0, value) }
                }
            ),
            parameterQuotes: Dictionary(
                uniqueKeysWithValues: (parameterQuotes ?? [:]).compactMap { key, value in
                    DebriefParameter(rawValue: key).map { ($0, value) }
                }
            ),
            parameterEvidenceLevels: Dictionary(
                uniqueKeysWithValues: (parameterEvidenceLevels ?? [:]).compactMap { key, value in
                    DebriefParameter(rawValue: key).map { ($0, value) }
                }
            ),
            relevanceConfidence: relevanceConfidence,
            parameterWords: Dictionary(
                uniqueKeysWithValues: (parameterWords ?? [:]).compactMap { key, value in
                    DebriefParameter(rawValue: key).map { ($0, value) }
                }
            )
        )
    }
}

// MARK: - Storage
/// One draft per quest, kept in UserDefaults so a resumed debrief survives app relaunches.
enum DebriefDraftStore {
    private static let prefix = "moko.debriefDraft."

    private static func key(for questID: UUID) -> String {
        prefix + questID.uuidString
    }

    static func save(_ draft: DebriefDraft, for questID: UUID) {
        guard let data = try? JSONEncoder().encode(draft) else { return }
        UserDefaults.standard.set(data, forKey: key(for: questID))
    }

    static func load(for questID: UUID) -> DebriefDraft? {
        guard let data = UserDefaults.standard.data(forKey: key(for: questID)) else { return nil }
        return try? JSONDecoder().decode(DebriefDraft.self, from: data)
    }

    static func clear(for questID: UUID) {
        UserDefaults.standard.removeObject(forKey: key(for: questID))
    }

    /// Wipes every draft — used when the signed-in account is deleted.
    static func clearAll() {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }
}

// ==========================================================================
// MARK: - MokoTab
// ==========================================================================


enum MokoTab: String, CaseIterable, Identifiable, Hashable {
    case overview
    case relax
    case simulate

    var id: String { rawValue }
}
