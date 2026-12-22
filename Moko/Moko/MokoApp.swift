//
//  MokoApp.swift
//  Moko
//
//  Where the app starts. It opens AppRootView and sets up the on-phone database.
//

import SwiftUI
import SwiftData

@main
struct MokoApp: App {

    var body: some Scene {
        WindowGroup {
            // Fade the launch color into the first screen.
            LaunchGate {
                AppRootView()
            }
        }
        // SwiftData is Apple's storage. It saves these types on the phone
        // and shares them with every screen through the environment.
        .modelContainer(for: [
            OnboardingState.self,
            OnboardingQuestion.self,
            OnboardingResponse.self,
            Profile.self,
            CalmDownModel.self,
            Quest.self,
            ActivityRecord.self,
            InsightsModel.self,
            DebriefStatObservation.self
        ])
    }

}
