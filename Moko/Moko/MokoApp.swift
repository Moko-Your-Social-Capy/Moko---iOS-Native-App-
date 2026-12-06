//
//  MokoApp.swift
//  Moko
//
//  Where the app starts. It opens ContentView and sets up the on-phone database.
//

import SwiftUI
import SwiftData
import UIKit

@main
struct MokoApp: App {

    init() {
        // Warm the common Lottie animations so they appear quickly.
        MokoAnimationAssets.preloadCommonAnimations()
        #if DEBUG
        OnboardingReflectionServiceTests.runAllTests()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .mokoThemeRoot()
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
            InsightsModel.self
        ])
    }

}
