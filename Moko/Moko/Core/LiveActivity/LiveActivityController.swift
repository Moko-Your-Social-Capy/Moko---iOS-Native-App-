//
//  LiveActivityController.swift
//  Moko
//
//  Talks to ActivityKit. It reports whether the device can show Live
//  Activities, whether the user has turned them on, and it can start,
//  update and end a Moko activity.
//
//  The activity gives the user quick access: today's quest, streak, calm
//  minutes and XP, plus the current step while practising a scene or a debrief.
//
//  The app can never switch Live Activities on by itself. Only iOS Settings
//  can do that, so the controller only reports the truth and points people
//  to Settings when the switch is off.
//

import Foundation
import Observation
import ActivityKit

@MainActor
@Observable
final class LiveActivityController {

    // True when the device family can show Live Activities at all.
    private(set) var isDeviceSupported: Bool = LiveActivityController.deviceSupportsLiveActivities
    // True when the person has Live Activities turned on in iOS Settings.
    private(set) var areActivitiesEnabled: Bool = false
    // True while a Moko Live Activity is running.
    private(set) var isActive: Bool = false
    // A short message shown in Settings when something needs explaining.
    private(set) var statusMessage: String?

    private var activity: Activity<MokoActivityAttributes>?
    private let authorizationInfo = ActivityAuthorizationInfo()

    init() {
        refresh()
    }

    /// Re-reads the system state. Call this when the app becomes active again.
    func refresh() {
        areActivitiesEnabled = authorizationInfo.areActivitiesEnabled
        activity = Activity<MokoActivityAttributes>.activities.first
        isActive = activity != nil
    }

    /// Starts a real Live Activity with today's quest, streak and calm minutes.
    func start() {
        refresh()
        guard isDeviceSupported else {
            statusMessage = "This device cannot show Live Activities."
            return
        }
        guard areActivitiesEnabled else {
            statusMessage = "Live Activities are turned off in iOS Settings."
            return
        }
        guard activity == nil else { return }

        let now = Date()
        let content = ActivityContent(state: Self.todayQuestState(at: now), staleDate: nil)

        do {
            activity = try Activity.request(
                attributes: MokoActivityAttributes(title: "Moko today"),
                content: content
            )
            isActive = true
            statusMessage = nil
        } catch {
            statusMessage = Self.readableMessage(for: error)
        }
    }

    /// Sends a fresh quick-access state to the running activity.
    func update() async {
        guard let activity else { return }
        let now = Date()
        var state = Self.todayQuestState(at: now)
        state.startedAt = activity.contentState.startedAt
        await activity.update(ActivityContent(state: state, staleDate: nil))
        statusMessage = "Live Activity updated."
    }

    /// Starts or updates the activity with a fresh state from any screen.
    func show(_ state: MokoActivityAttributes.ContentState, title: String = "Moko") async {
        refresh()
        guard isDeviceSupported, areActivitiesEnabled else { return }
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity {
            await activity.update(content)
        } else {
            do {
                activity = try Activity.request(
                    attributes: MokoActivityAttributes(title: title),
                    content: content
                )
                isActive = true
                statusMessage = nil
            } catch {
                statusMessage = Self.readableMessage(for: error)
            }
        }
    }

    /// Puts the activity back to today's quest quick facts, keeping the timer start.
    func showToday() async {
        refresh()
        guard let activity else { return }
        var state = Self.todayQuestState(at: Date())
        state.startedAt = activity.contentState.startedAt
        await activity.update(ActivityContent(state: state, staleDate: nil))
    }

    /// Ends the activity and removes it from the Lock Screen and Dynamic Island.
    func end() async {
        guard let activity else { return }
        await activity.end(nil, dismissalPolicy: .immediate)
        self.activity = nil
        isActive = false
        statusMessage = "Live Activity ended."
    }

    // MARK: - Quick-access states

    /// Today's quest, streak, calm minutes and XP from the saved widget snapshots.
    static func todayQuestState(at now: Date = .now) -> MokoActivityAttributes.ContentState {
        let dashboard = MokoDashboardWidgetSnapshot.load()
        let streak = MokoStreakWidgetSnapshot.load()
        let done = dashboard.isQuestCompleted
        return MokoActivityAttributes.ContentState(
            message: "Today's quest",
            startedAt: now,
            updatedAt: now,
            kind: "quest",
            title: dashboard.questTitle,
            subtitle: "\(dashboard.questCategory) · \(dashboard.questIntensity)",
            goal: done ? "Quest done — nice work." : "One small step is enough today.",
            stepText: done ? "Done" : "\(dashboard.questMinutes) min",
            progress: dashboard.questProgress,
            streak: streak.currentStreak,
            calmMinutes: dashboard.calmMinutes,
            xp: dashboard.questXP,
            symbol: "checklist"
        )
    }

    /// Live state while the user practises a Simulate scene.
    static func simulateState(scene: String,
                              role: String,
                              goal: String,
                              stepText: String,
                              progress: Double,
                              stepIndex: Int = 0,
                              stepCount: Int = 0,
                              durationMinutes: Int = 2,
                              startedAt: Date = .now) -> MokoActivityAttributes.ContentState {
        let streak = MokoStreakWidgetSnapshot.load()
        let dashboard = MokoDashboardWidgetSnapshot.load()
        return MokoActivityAttributes.ContentState(
            message: "Practice scene",
            startedAt: startedAt,
            updatedAt: .now,
            kind: "simulate",
            title: scene,
            subtitle: "With \(role)",
            goal: goal,
            stepText: stepText,
            progress: progress,
            stepIndex: stepIndex,
            stepCount: stepCount,
            durationMinutes: durationMinutes,
            streak: streak.currentStreak,
            calmMinutes: dashboard.calmMinutes,
            xp: dashboard.questXP,
            symbol: "bubble.left.and.bubble.right.fill"
        )
    }

    /// Live state while a debrief is running.
    static func debriefState(title: String,
                             goal: String,
                             stepText: String,
                             progress: Double,
                             stepIndex: Int = 0,
                             stepCount: Int = 0,
                             durationMinutes: Int = 0,
                             startedAt: Date = .now) -> MokoActivityAttributes.ContentState {
        let streak = MokoStreakWidgetSnapshot.load()
        let dashboard = MokoDashboardWidgetSnapshot.load()
        return MokoActivityAttributes.ContentState(
            message: "Debrief",
            startedAt: startedAt,
            updatedAt: .now,
            kind: "debrief",
            title: title,
            subtitle: "Moko debrief",
            goal: goal,
            stepText: stepText,
            progress: progress,
            stepIndex: stepIndex,
            stepCount: stepCount,
            durationMinutes: durationMinutes,
            streak: streak.currentStreak,
            calmMinutes: dashboard.calmMinutes,
            xp: dashboard.questXP,
            symbol: "text.bubble.fill"
        )
    }

    // MARK: - Helpers

    /// Live Activities need an iPhone or iPad running this version of iOS.
    private static var deviceSupportsLiveActivities: Bool {
        // Apps running on a Mac cannot show an iPhone Live Activity. The app is
        // built for iPhone/iPad only, so any normal phone or tablet qualifies.
        !ProcessInfo.processInfo.isiOSAppOnMac
    }

    /// Turns ActivityKit's error codes into words a person can understand.
    private static func readableMessage(for error: Error) -> String {
        guard let activityError = error as? ActivityAuthorizationError else {
            return "The Live Activity could not start."
        }
        switch activityError {
        case .denied:
            return "Live Activities are turned off in iOS Settings."
        case .unsupported, .unsupportedTarget:
            return "This device cannot show Live Activities."
        case .globalMaximumExceeded, .targetMaximumExceeded:
            return "Too many Live Activities are already running."
        case .unentitled:
            return "The app is missing its Live Activities entitlement."
        default:
            return "The Live Activity could not start."
        }
    }
}
