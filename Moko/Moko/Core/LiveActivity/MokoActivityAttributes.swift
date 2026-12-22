//
//  MokoActivityAttributes.swift
//  Moko
//
//  The data a Moko Live Activity shows on the Lock Screen and in the
//  Dynamic Island. This file is also compiled into the widget extension so
//  both sides agree on the shape of the activity.
//

import Foundation
import ActivityKit

struct MokoActivityAttributes: ActivityAttributes {
    // The part of the activity that can change while it is running.
    struct ContentState: Codable, Hashable {
        // A short note shown on the Lock Screen, like "Today's quest".
        var message: String
        // When the activity first started. The timer in the widget counts from here.
        var startedAt: Date
        // The last time the app sent an update.
        var updatedAt: Date
        // What the activity is about: "quest", "simulate" or "debrief".
        var kind: String = "quest"
        // Big heading, like the quest title or the scene name.
        var title: String = ""
        // Small line under the heading, like the category or the speaker role.
        var subtitle: String = ""
        // One simple goal sentence for the user.
        var goal: String = ""
        // Short step line, like "Step 2 of 4" or "Done".
        var stepText: String = ""
        // Progress from 0 to 1, used by the bar and the ring.
        var progress: Double = 0
        // Step numbers for the segmented bar: current step (starts at 0) and total steps.
        var stepIndex: Int = 0
        var stepCount: Int = 0
        // Countdown minutes for the timer. 0 shows the time since start instead.
        var durationMinutes: Int = 0
        // Quick facts for the user: streak days, calm minutes and XP.
        var streak: Int = 0
        var calmMinutes: Int = 0
        var xp: Int = 0
        // SF Symbol name shown in the compact and minimal views.
        var symbol: String = "leaf.fill"
    }

    // The part of the activity that never changes.
    var title: String
}
