//
//  Store.swift
//  Moko
//
//  App-side data and services that keep state: settings, streak, quest
//  library loading and the widget snapshot. Merged from the former
//  SettingsStore, SettingsLabels, StreakService, StreakWidgetSnapshot and
//  QuestLibraryService files.
//

import Foundation
import AVFoundation
import OSLog
import Observation
import Supabase
import SwiftData
import UserNotifications
import WidgetKit


// ==========================================================================
// MARK: - File
// ==========================================================================


@MainActor
@Observable
final class SettingsStore {

    /// The whole app shares one store, so every Settings screen shows the same state.
    static let shared = SettingsStore()

    /// The identifier used for the daily reminder notification.
    static let reminderIdentifier = "moko.dailyReminder"

    // MARK: - Notification state

    private(set) var notificationStatus: UNAuthorizationStatus = .notDetermined
    private(set) var notificationSettings: UNNotificationSettings?
    private(set) var remindersEnabled: Bool
    private(set) var reminderHour: Int
    private(set) var reminderMinute: Int
    private(set) var hasPendingReminder = false

    // MARK: - Device permission state

    private(set) var microphoneStatus: AVAudioApplication.recordPermission = .undetermined
    private(set) var cameraStatus: AVAuthorizationStatus = .notDetermined

    // MARK: - Live Activities

    let liveActivities = LiveActivityController()

    /// Short messages shown under each permission section.
    private(set) var notificationMessage: String?
    private(set) var microphoneMessage: String?
    private(set) var cameraMessage: String?

    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard

    private init() {
        remindersEnabled = defaults.bool(forKey: "dailyRemindersEnabled")
        let storedHour = defaults.object(forKey: "reminderHour") as? Int
        let storedMinute = defaults.object(forKey: "reminderMinute") as? Int
        reminderHour = storedHour ?? 9
        reminderMinute = storedMinute ?? 0
        refreshDevicePermissions()
    }

    // MARK: - Refresh

    /// Reads every permission again. Safe to call when the app returns from iOS Settings.
    func refresh() async {
        refreshDevicePermissions()
        await loadNotificationState()
        liveActivities.refresh()
    }

    /// Reads microphone and camera state without ever showing a permission popup.
    func refreshDevicePermissions() {
        microphoneStatus = AVAudioApplication.shared.recordPermission
        cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)

        // A permission changed in iOS Settings may make an old warning untrue.
        if microphoneStatus == .granted { microphoneMessage = nil }
        if cameraStatus == .authorized { cameraMessage = nil }
    }

    /// Reads notification status and makes sure the reminder matches the current permission.
    private func loadNotificationState() async {
        let settings = await center.notificationSettings()
        notificationSettings = settings
        notificationStatus = settings.authorizationStatus

        let pending = await center.pendingNotificationRequests()
        hasPendingReminder = pending.contains { $0.identifier == Self.reminderIdentifier }

        if notificationStatus.allowsNotifications {
            if remindersEnabled {
                if !hasPendingReminder { await scheduleReminder() }
            } else if hasPendingReminder {
                // The preference is off, so no reminder should be waiting.
                cancelReminder()
            }
        } else {
            // If permission is gone, stop saying a reminder is scheduled.
            if hasPendingReminder {
                cancelReminder()
            }
            if remindersEnabled {
                saveRemindersEnabled(false)
            }
        }
    }

    // MARK: - Notifications

    /// Asks iOS for notification permission. Only call this after a tap.
    @discardableResult
    func requestNotificationPermission() async -> Bool {
        if notificationStatus == .notDetermined {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            } catch {
                Logger.settings.error("Notification permission request failed: \(error.localizedDescription, privacy: .public)")
                notificationMessage = "Notifications could not be turned on. Try again in iOS Settings."
            }
        }

        await loadNotificationState()

        if notificationStatus.allowsNotifications {
            notificationMessage = nil
            return true
        } else {
            notificationMessage = "Notifications are off for Moko. You can turn them on in iOS Settings."
            return false
        }
    }

    /// Turns the daily reminder on. Asks for permission if needed.
    @discardableResult
    func enableReminders() async -> Bool {
        if notificationStatus == .notDetermined {
            let granted = await requestNotificationPermission()
            guard granted else { return false }
        }

        guard notificationStatus.allowsNotifications else {
            notificationMessage = "Allow notifications in iOS Settings before turning on a reminder."
            return false
        }

        saveRemindersEnabled(true)
        await scheduleReminder()
        notificationMessage = nil
        return hasPendingReminder
    }

    /// Turns the daily reminder off and removes its pending notification.
    func disableReminders() {
        saveRemindersEnabled(false)
        cancelReminder()
        notificationMessage = nil
    }

    /// Stores a new time and replaces the old pending reminder.
    func setReminderTime(hour: Int, minute: Int) async {
        reminderHour = hour
        reminderMinute = minute
        defaults.set(hour, forKey: "reminderHour")
        defaults.set(minute, forKey: "reminderMinute")

        guard remindersEnabled, notificationStatus.allowsNotifications else { return }
        await scheduleReminder()
    }

    /// Creates (or replaces) the repeating calendar notification.
    private func scheduleReminder() async {
        guard remindersEnabled, notificationStatus.allowsNotifications else { return }

        let content = UNMutableNotificationContent()
        content.title = "A small moment for you"
        content.body = "Your daily Moko moment is ready. One tiny step is enough."
        content.sound = .default

        var components = DateComponents()
        components.hour = reminderHour
        components.minute = reminderMinute

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(
            identifier: Self.reminderIdentifier,
            content: content,
            trigger: trigger
        )

        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderIdentifier])
        do {
            try await center.add(request)
            hasPendingReminder = true
        } catch {
            Logger.settings.error("Reminder scheduling failed: \(error.localizedDescription, privacy: .public)")
            hasPendingReminder = false
            notificationMessage = "The reminder could not be scheduled. Check notification access in iOS Settings."
        }
    }

    /// Removes the reminder without changing the saved preference.
    private func cancelReminder() {
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderIdentifier])
        hasPendingReminder = false
    }

    private func saveRemindersEnabled(_ enabled: Bool) {
        remindersEnabled = enabled
        defaults.set(enabled, forKey: "dailyRemindersEnabled")
    }

    // MARK: - Microphone

    /// Shows Apple's microphone popup. Only call this after a tap.
    func requestMicrophonePermission() async {
        guard microphoneStatus == .undetermined else {
            refreshDevicePermissions()
            return
        }

        let granted = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }

        refreshDevicePermissions()

        if granted {
            microphoneMessage = nil
        } else {
            microphoneMessage = "Microphone access is off. You can turn it on in iOS Settings."
        }
    }

    // MARK: - Camera

    /// Shows Apple's camera popup. Only call this after a tap.
    func requestCameraPermission() async {
        guard cameraStatus == .notDetermined else {
            refreshDevicePermissions()
            return
        }

        _ = await AVCaptureDevice.requestAccess(for: .video)
        refreshDevicePermissions()

        if cameraStatus == .authorized {
            cameraMessage = nil
        } else {
            cameraMessage = "Camera access is off. You can turn it on in iOS Settings."
        }
    }
}

// ==========================================================================
// MARK: - File
// ==========================================================================


extension SettingsStore {

    /// A readable name for the notification permission.
    var notificationStatusLabel: String {
        switch notificationStatus {
        case .authorized:
            return "Allowed"
        case .denied:
            return "Not allowed"
        case .provisional:
            return "Quiet delivery"
        case .ephemeral:
            return "Temporary"
        case .notDetermined:
            return "Not asked yet"
        @unknown default:
            return "Unknown"
        }
    }

    /// A readable name for the microphone permission.
    var microphoneStatusLabel: String {
        switch microphoneStatus {
        case .granted:
            return "Allowed"
        case .denied:
            return "Not allowed"
        case .undetermined:
            return "Not asked yet"
        @unknown default:
            return "Unknown"
        }
    }

    /// A readable name for the camera permission.
    var cameraStatusLabel: String {
        switch cameraStatus {
        case .authorized:
            return "Allowed"
        case .denied:
            return "Not allowed"
        case .restricted:
            return "Restricted by iOS"
        case .notDetermined:
            return "Not asked yet"
        @unknown default:
            return "Unknown"
        }
    }

    /// True when iOS will show banners, sounds and badges for this app.
    var notificationsDeliverNormally: Bool {
        notificationStatus.allowsNotifications
            && notificationSettings?.alertSetting == .enabled
    }

    /// "9:00 AM" for the saved reminder time.
    var reminderTimeLabel: String {
        var components = DateComponents()
        components.hour = reminderHour
        components.minute = reminderMinute
        let date = Calendar.current.date(from: components) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

extension UNAuthorizationStatus {
    /// True when notifications may be shown in any form.
    var allowsNotifications: Bool {
        switch self {
        case .authorized, .provisional, .ephemeral:
            return true
        default:
            return false
        }
    }
}

extension Logger {
    /// Messages about Settings, reminders and permissions.
    static let settings = Logger(subsystem: "com.mahik.MokoApp", category: "Settings")
}

// ==========================================================================
// MARK: - File
// ==========================================================================


/// The result of a streak computation.
struct StreakStats: Sendable {
    /// Current streak (0 if broken).
    var currentStreak: Int
    /// Best streak ever.
    var longestStreak: Int
    /// Number of distinct active calendar days.
    var totalActiveDays: Int
    /// Start-of-day dates for every active day.
    var activeDates: Set<Date>
    /// Most recent active date.
    var lastActivityDate: Date?
}

/// Centralised streak computation. All streak numbers flow through here.
@MainActor
@Observable
final class StreakService {

    static let shared = StreakService()

    private let calendar = Calendar.current
    private let logger = Logger(subsystem: "Moko", category: "StreakService")

    private init() {}

    // MARK: - Computation

    /// Computes streak statistics from activity records.
    ///
    /// The forward pass simulates how the streak built up day by day,
    /// applying the rest-day rule exactly as `QuestProgress.nextStreak`
    /// did, so the result matches the historic behaviour.
    func stats(from records: [ActivityRecord], at date: Date = .now) -> StreakStats {
        // Normalise to start of day and deduplicate: one active day per calendar day.
        let activeDays = Set(records.map { calendar.startOfDay(for: $0.activityDate) })
        let sortedDates = activeDays.sorted()

        guard !sortedDates.isEmpty else {
            return StreakStats(
                currentStreak: 0,
                longestStreak: 0,
                totalActiveDays: 0,
                activeDates: [],
                lastActivityDate: nil
            )
        }

        let today = calendar.startOfDay(for: date)

        // Forward pass: simulate the streak as it built up.
        var streak = 0
        var longest = 0
        var lastDate: Date?

        for day in sortedDates {
            if let last = lastDate {
                if calendar.isDate(last, inSameDayAs: day) {
                    continue // deduplicated already, but stay safe
                }
                if let nextDay = calendar.date(byAdding: .day, value: 1, to: last),
                   calendar.isDate(nextDay, inSameDayAs: day) {
                    streak += 1
                } else if let twoDaysAfter = calendar.date(byAdding: .day, value: 2, to: last),
                          calendar.isDate(twoDaysAfter, inSameDayAs: day),
                          streak >= 7, streak.isMultiple(of: 7) {
                    // Rest day allowed: streak value stays the same, lastDate advances.
                } else {
                    streak = 1
                }
            } else {
                streak = 1
            }
            lastDate = day
            longest = max(longest, streak)
        }

        // Current streak: is the streak still alive relative to today?
        var currentStreak = streak
        if let last = lastDate {
            let daysSinceLast = calendar.dateComponents([.day], from: last, to: today).day ?? 0
            if daysSinceLast >= 2 {
                if daysSinceLast == 2 && streak >= 7 && streak.isMultiple(of: 7) {
                    // Rest day — streak continues.
                } else {
                    currentStreak = 0
                }
            }
        }

        return StreakStats(
            currentStreak: currentStreak,
            longestStreak: longest,
            totalActiveDays: sortedDates.count,
            activeDates: activeDays,
            lastActivityDate: lastDate
        )
    }

    // MARK: - Recording

    /// Records a qualifying activity for `date`, creating an ActivityRecord
    /// only if this calendar day has no activity yet (per-calendar-day
    /// deduplication). Returns the updated streak statistics.
    func recordActivity(
        type: ActivityType,
        referenceID: UUID?,
        in context: ModelContext,
        at date: Date = .now
    ) -> StreakStats {
        let dayStart = calendar.startOfDay(for: date)

        // Per-calendar-day deduplication: if this day already has a record,
        // do not create another one — the day already counts once.
        let descriptor = FetchDescriptor<ActivityRecord>()
        let existing = (try? context.fetch(descriptor)) ?? []
        if existing.contains(where: { calendar.isDate($0.activityDate, inSameDayAs: date) }) {
            return stats(from: existing, at: date)
        }

        let record = ActivityRecord(
            activityDate: dayStart,
            activityType: type,
            referenceID: referenceID
        )
        context.insert(record)

        do {
            try context.save()
        } catch {
            logger.error("Failed to save activity record: \(error.localizedDescription, privacy: .public)")
        }

        let allRecords = (try? context.fetch(FetchDescriptor<ActivityRecord>())) ?? []
        MokoStreakWidgetSnapshot.update(from: allRecords, at: date)
        return stats(from: allRecords, at: date)
    }

    /// Returns true if the given calendar day already has a qualifying activity.
    func hasActivity(on date: Date, in context: ModelContext) -> Bool {
        let descriptor = FetchDescriptor<ActivityRecord>()
        let records = (try? context.fetch(descriptor)) ?? []
        return records.contains { calendar.isDate($0.activityDate, inSameDayAs: date) }
    }
}

// ==========================================================================
// MARK: - File
// ==========================================================================

#if canImport(SwiftData)
#endif

/// Shared streak snapshot for Home Screen widgets.
/// Written by the main app and read by the widget extension from the same source-of-truth logic.
struct MokoStreakWidgetSnapshot: Codable, Sendable {
    struct Day: Codable, Sendable, Identifiable {
        var id: String { isoDate }
        let isoDate: String
        let shortLabel: String
        let status: Status

        enum Status: String, Codable, Sendable {
            case completed
            case missed
            case upcoming
            case todayPending
        }
    }

    let currentStreak: Int
    let longestStreak: Int
    let totalActiveDays: Int
    let lastUpdated: Date
    let week: [Day]
    // True says the app has written real data for the widget.
    var hasData: Bool = false

    static let empty = MokoStreakWidgetSnapshot(
        currentStreak: 0,
        longestStreak: 0,
        totalActiveDays: 0,
        lastUpdated: .now,
        week: []
    )

    static let appGroupID = "group.com.mahik.MokoAppFinalv10"
    private static let key = "moko.streak.widget.snapshot.v1"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroupID) ?? .standard
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        Self.defaults.set(data, forKey: Self.key)
        WidgetCenter.shared.reloadTimelines(ofKind: "MokoStreakWidget")
        WidgetCenter.shared.reloadTimelines(ofKind: "MokoStreakFireWidget")
    }

    static func load() -> MokoStreakWidgetSnapshot {
        guard let data = defaults.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(MokoStreakWidgetSnapshot.self, from: data)
        else { return .empty }
        return snapshot
    }

    @MainActor
    static func update(from records: [ActivityRecord], at date: Date = .now) {
        let service = StreakService.shared
        let stats = service.stats(from: records, at: date)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: date)
        let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: today)) ?? today
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withFullDate]

        var days: [Day] = []
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart) else { continue }
            let start = calendar.startOfDay(for: day)
            let label = day.formatted(.dateTime.weekday(.abbreviated)).uppercased()
            let isActive = stats.activeDates.contains(where: { calendar.isDate($0, inSameDayAs: start) })
            let status: Day.Status
            if isActive {
                status = .completed
            } else if calendar.isDate(start, inSameDayAs: today) {
                status = .todayPending
            } else if start < today {
                status = .missed
            } else {
                status = .upcoming
            }
            days.append(Day(isoDate: iso.string(from: start), shortLabel: label, status: status))
        }

        let snapshot = MokoStreakWidgetSnapshot(
            currentStreak: stats.currentStreak,
            longestStreak: stats.longestStreak,
            totalActiveDays: stats.totalActiveDays,
            lastUpdated: date,
            week: days,
            hasData: true
        )
        snapshot.save()
    }

    #if canImport(SwiftData)
    @MainActor
    static func refreshFromSharedStore() {
        // Best-effort: read from app's SwiftData store (shared container if configured).
        do {
            let config = ModelConfiguration(groupContainer: .identifier(appGroupID))
            let container = try ModelContainer(for: ActivityRecord.self, configurations: config)
            let context = ModelContext(container)
            let records = (try? context.fetch(FetchDescriptor<ActivityRecord>())) ?? []
            update(from: records)
        } catch {
            // Fallback: keep existing snapshot.
        }
    }
    #endif
}

/// Shared quest, calm timer and daily quote snapshot read by Home Screen widgets.
struct MokoDashboardWidgetSnapshot: Codable, Sendable {
    let questTitle: String
    let questCategory: String
    let questIntensity: String
    let questMinutes: Int
    let questXP: Int
    let questProgress: Double
    let isQuestCompleted: Bool
    let calmMinutes: Int
    let calmExerciseTitle: String
    let dailyQuote: String
    let quoteAuthor: String
    let lastUpdated: Date
    // True says the app has written real data for the widget.
    var hasData: Bool = false

    static let sample = MokoDashboardWidgetSnapshot(
        questTitle: "Say hi to someone new",
        questCategory: "FRIENDS",
        questIntensity: "EASY",
        questMinutes: 3,
        questXP: 50,
        questProgress: 0.52,
        isQuestCompleted: false,
        calmMinutes: 3,
        calmExerciseTitle: "Box Breathing",
        dailyQuote: "One small hello can brighten your whole day.",
        quoteAuthor: "Moko",
        lastUpdated: .now
    )

    private static let key = "moko.dashboard.widget.snapshot.v1"

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        MokoStreakWidgetSnapshot.defaults.set(data, forKey: Self.key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func load() -> MokoDashboardWidgetSnapshot {
        guard let data = MokoStreakWidgetSnapshot.defaults.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(MokoDashboardWidgetSnapshot.self, from: data)
        else { return .sample }
        return snapshot
    }

    @MainActor
    static func sync(mission: Quest?, lastCalm: CalmDownModel?, quote: String) {
        // Real minutes come from the quest's intensity; no quest means 0.
        let minutes: Int = {
            guard let mission else { return 0 }
            switch mission.intensity {
            case .easy: return 3
            case .medium: return 5
            case .hard: return 8
            }
        }()

        let calmMins = max(1, Int(((lastCalm?.exerciseTime ?? 180) / 60).rounded()))
        let cleanQuote = quote.replacingOccurrences(of: " — Moko", with: "")

        let snapshot = MokoDashboardWidgetSnapshot(
            questTitle: mission?.title ?? "No quest yet today",
            questCategory: (mission?.category.rawValue ?? "Moko").uppercased(),
            questIntensity: (mission?.intensity.rawValue ?? "Today").uppercased(),
            questMinutes: minutes,
            questXP: mission?.awardedXP ?? 0,
            // A quest has no halfway step, so the arc is empty or full.
            questProgress: (mission?.isCompleted == true) ? 1.0 : 0.0,
            isQuestCompleted: mission?.isCompleted ?? false,
            calmMinutes: calmMins,
            calmExerciseTitle: lastCalm?.exerciseTitle ?? "Box Breathing",
            dailyQuote: cleanQuote,
            quoteAuthor: "Moko",
            lastUpdated: .now,
            hasData: true
        )
        snapshot.save()
    }
}

// ==========================================================================
// MARK: - File
// ==========================================================================


// MARK: - Service

/// Reads the `quest_library` table. It keeps no state, so it is a simple struct.
struct QuestLibraryService {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseManager.shared.client) {
        self.client = client
    }

    /// Fetches every active library quest, ordered by category and then by the
    /// position inside that category. Content is managed from the Supabase table.
    func fetchQuests() async throws -> [LibraryQuest] {
        // `.value` decodes the JSON rows straight into `[LibraryQuest]`.
        try await client
            .from("quest_library")
            .select()
            .eq("is_active", value: true)
            .order("category_sort_order")
            .order("sort_order")
            .execute()
            .value
    }
}

// MARK: - Store

/// What the Explore screen reads. `@Observable` redraws the screen whenever
/// one of these values changes. `private(set)` means only this class can change them.
@MainActor
@Observable
final class QuestLibraryStore {
    /// The quests grouped by category, ready to draw.
    private(set) var sections: [QuestSection] = []
    /// True while a download is running. Stops a second download starting.
    private(set) var isLoading = false
    /// Friendly message shown when the last download failed. nil = no error.
    private(set) var errorMessage: String?
    /// False until the first download starts, so the screen shows the loader instead of "No quests yet".
    private(set) var hasAttemptedLoad = false

    private let service: QuestLibraryService
    /// True after one successful download, so switching tabs doesn't download again.
    private var hasLoaded = false

    // Build the service on the same main actor as the screens that use it.
    init(service: QuestLibraryService? = nil) {
        self.service = service ?? QuestLibraryService()
    }

    /// Loads once on entry. The Quest Library refresh button also calls `load()`.
    func loadIfNeeded() async {
        guard !hasLoaded else { return }
        await load()
    }

    /// Downloads the quests and groups them into sections.
    func load() async {
        guard !isLoading else { return }

        let loadingStartedAt = ContinuousClock.now
        hasAttemptedLoad = true
        isLoading = true
        errorMessage = nil
        // `defer` runs when the function exits, on every path (success, error or cancel).
        defer { isLoading = false }

        do {
            let quests = try await service.fetchQuests()
            try await keepLoaderVisible(since: loadingStartedAt)
            sections = QuestSection.grouped(from: quests)
            hasLoaded = true
        } catch is CancellationError {
            // The user left the screen. Not a real error, so show nothing.
            return
        } catch {
            do {
                try await keepLoaderVisible(since: loadingStartedAt)
            } catch {
                return   // cancelled while waiting
            }
            // Shows in the Xcode console under the "Network" category.
            Logger.network.error("Failed to load quests: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Couldn't load quests. Check your connection and try again."
        }
    }

    /// Waits until the loading animation has played for at least 5 seconds, so it
    /// never flashes for a split second. Throws if the task is cancelled meanwhile.
    private func keepLoaderVisible(since start: ContinuousClock.Instant) async throws {
        let minimumDuration = Duration.seconds(5)
        let elapsed = start.duration(to: .now)
        if elapsed < minimumDuration {
            try await Task.sleep(for: minimumDuration - elapsed)
        }
    }
}
