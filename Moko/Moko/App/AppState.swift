//
//  AppState.swift
//  Moko
//
//  Created by user@42 on 22/10/26.
//
//  The app's root and "traffic controller". It shows exactly one top-level
//  screen at a time, chosen by `currentScreen`:
//
//    splash → intro → onboardingInfo (name, age, questions, permissions)
//           → done → home
//
//  A returning, fully registered user goes straight from splash to home.
//  Signing out or deleting the account comes back here through `endSession`.
//
//  Debug tip: to see why a screen appears, put a breakpoint wherever
//  `currentScreen` is set.
//

import SwiftUI
import SwiftData
import Auth

struct AppRootView: View {
    // SwiftData's "save box" for inserting and saving records.
    @Environment(\.modelContext) private var modelContext

    // True when the user turned on Reduce Motion in Settings.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // `@Query` reads saved records and redraws this view when they change.
    @Query private var onboardingStates: [OnboardingState]
    @Query private var profiles: [Profile]
    @Query private var onboardingResponses: [OnboardingResponse]

    // MARK: - App Flow

    private enum AppScreen: Equatable {
        case splash
        case intro
        case onboardingInfo      // Carousel -> Name -> Age -> Welcome
        case done
        case reflection
        case accountDeleted
        case home
    }

    private enum IntroRoute: Hashable {
        case auth
        case createAccount
        case howMokoWorks
    }

    /// The screen on display. Change it inside `withAnimation` to animate the switch.
    @State private var currentScreen: AppScreen = .splash

    // The sign-in screen is pushed from the intro so iOS supplies its native Back control.
    @State private var introPath: [IntroRoute] = []

    /// Email from the signed-in account, used to identify saved onboarding answers.
    @State private var signedInEmail: String = ""

    // `@AppStorage` is a value saved in UserDefaults, so it survives app restarts.
    @AppStorage("userName") private var storedUserName: String = ""
    @AppStorage("moko.isSignedOut") private var isSignedOut = false
    // This remembers that onboarding really finished, even before the database
    // finishes loading on the next cold start.
    @AppStorage("moko.hasCompletedOnboarding") private var hasCompletedOnboarding = false

    /// Answers from the onboarding questions, keyed by question ID.
    @State private var answers: [Int: OnboardingAnswer] = [:]

    private let auth = AuthService()

    /// The profile name, else the name typed during onboarding, else "".
    private var currentUserName: String {
        let profileName = profiles.first?.username.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !profileName.isEmpty {
            return profileName
        }
        return storedUserName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// True once onboarding has finished and there is saved local data.
    /// The saved flag wins because SwiftData can still be loading right after launch.
    private var isUserFullyRegistered: Bool {
        if hasCompletedOnboarding { return true }
        return !profiles.isEmpty
            && !onboardingResponses.isEmpty
            && (onboardingStates.first?.isCompleted == true)
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            MokoBackdrop()

            switch currentScreen {

            // MARK: Splash

            case .splash:
                SplashScreenView(onFinished: checkInitialRegistrationAndNavigate)
                    .transition(.opacity)

            // MARK: Welcome + Authentication

            case .intro:
                NavigationStack(path: $introPath) {
                    OnboardingIntroView(
                        onLetsBegin: { show(.onboardingInfo) },
                        onLogIn: { introPath.append(.auth) },
                        onSignUp: { introPath.append(.createAccount) },
                        onWhatMokoDoes: { introPath.append(.howMokoWorks) }
                    )
                    .toolbar(.hidden, for: .navigationBar)
                    .navigationTitle("Welcome")
                    .navigationDestination(for: IntroRoute.self) { route in
                        switch route {
                        case .auth:
                            authScreen
                                .toolbar(.visible, for: .navigationBar)
                                .toolbarBackground(.hidden, for: .navigationBar)
                                .navigationTitle("Sign in")
                                .navigationBarTitleDisplayMode(.inline)
                        case .createAccount:
                            OnboardingEmailSignUpView { email in
                                completeAuthentication(email: email)
                            }
                            .toolbar(.visible, for: .navigationBar)
                            .toolbarBackground(.hidden, for: .navigationBar)
                            .navigationTitle("Create account")
                            .navigationBarTitleDisplayMode(.inline)
                        case .howMokoWorks:
                            OnboardingHowItWorksView {
                                introPath.removeAll()
                                show(.onboardingInfo)
                            }
                        }
                    }
                }
                .tint(MokoColor.night)
                .transition(.opacity)

            // MARK: Onboarding Info (Carousel -> Name -> Age -> Welcome)

            case .onboardingInfo:
                onboardingFlow
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))

            // MARK: Onboarding Done

            case .done:
                OnboardingDoneView(completed: answers.count, name: currentUserName) {
                    show(.home)
                }
                .transition(.opacity)

            // MARK: Reflection

            case .reflection:
                ReflectionView(userName: currentUserName) {
                    // Text reflections need no microphone access or extra permission step.
                    show(.home)
                }
                .transition(.opacity)

            // MARK: Account deleted

            case .accountDeleted:
                AccountDeletedConfirmation {
                    show(.intro, duration: 0.2)
                }
                .transition(.opacity)

            // MARK: Home

            case .home:
                MokoRootView()
                    // Lets any screen inside Home sign out or delete the account.
                    .environment(\.endSession) { reason in
                        finishSession(reason)
                    }
                    .transition(.opacity)
            }
        }
        .foregroundStyle(MokoColor.night)
        // Handle widget deep links to open Streak Detail or switch directly to a tab.
        .onOpenURL { url in
            guard url.scheme == "moko" else { return }
            if !isSignedOut && isUserFullyRegistered {
                show(.home)
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 350_000_000)
                switch url.host {
                case "streak":
                    NotificationCenter.default.post(name: .openStreakDetail, object: nil)
                case "relax":
                    NotificationCenter.default.post(name: .openMokoTabFromWidget, object: MokoTab.relax)
                case "simulate":
                    NotificationCenter.default.post(name: .openMokoTabFromWidget, object: MokoTab.simulate)
                default:
                    NotificationCenter.default.post(name: .openMokoTabFromWidget, object: MokoTab.overview)
                }
            }
        }
    }

    /// The welcome-led flow keeps account creation after the plan preview.
    private var onboardingFlow: some View {
        OnboardingFlowContainer(
            onComplete: { name, age, results, email in
                finishOnboardingInfo(name: name, age: age, answers: results, email: email)
            }
        )
    }

    /// The sign-in screen. Every sign-in button ends up in `completeAuthentication`.
    private var authScreen: some View {
        OnboardingAuthView(
            onAuthenticated: { email in
                completeAuthentication(email: email)
            },
            onCreateAccount: {
                introPath.append(.createAccount)
            }
        )
    }

    // MARK: - Navigation

    /// Cross-fades to `screen`.
    private func show(_ screen: AppScreen, duration: Double = 0.3) {
        withAnimation(.easeInOut(duration: duration)) {
            currentScreen = screen
        }
    }

    /// After the splash: registered and signed in → home, otherwise → intro.
    private func checkInitialRegistrationAndNavigate() {
        withAnimation(MokoMotion.crossfade) {
            currentScreen = (!isSignedOut && isUserFullyRegistered) ? .home : .intro
        }
    }

    private func completeAuthentication(email: String) {
        signedInEmail = email
        isSignedOut = false
        introPath.removeAll()

        // Re-authenticating on a device with local registration resumes at home;
        // otherwise the user starts (or resumes) onboarding.
        withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) {
            currentScreen = isUserFullyRegistered ? .home : .onboardingInfo
        }
    }

    /// Clears in-memory session state and returns to the signed-out flow.
    private func finishSession(_ reason: SessionEndReason) {
        PendingDebriefStore.clear()
        OnboardingReflectionService.clear()
        signedInEmail = ""
        introPath.removeAll()
        answers = [:]
        isSignedOut = true
        // Deleting the account removes the saved onboarding too.
        if reason == .deleteAccount {
            hasCompletedOnboarding = false
        }

        withAnimation(.spring(response: 0.55, dampingFraction: 0.82)) {
            currentScreen = reason == .deleteAccount ? .accountDeleted : .intro
        }
    }

    // MARK: - Saving onboarding

    /// Saves the profile and screening results after the short onboarding.
    private func finishOnboardingInfo(name: String, age: Int, answers: [Int: OnboardingAnswer], email: String) {
        let username = name.isEmpty ? (email.isEmpty ? "Moko User" : email) : name
        signedInEmail = email

        if let profile = profiles.first {
            profile.username = username
            profile.age = age
            profile.updatedAt = .now
        } else {
            modelContext.insert(Profile(username: username, age: age))
        }

        self.answers = answers
        saveOnboardingAnswers(answers)
        isSignedOut = false
        // This flag keeps the welcome/sign-in screen from coming back after a restart.
        hasCompletedOnboarding = true
        withAnimation(MokoMotion.crossfade) { currentScreen = .done }
    }

    /// Saves every question and answer, the starting Insights scores, and marks onboarding complete.
    private func saveOnboardingAnswers(_ results: [Int: OnboardingAnswer]) {
        let userID = signedInEmail.isEmpty ? (profiles.first?.username ?? "User") : signedInEmail

        for cardQuestion in OnboardingCardQuestion.all {
            modelContext.insert(OnboardingQuestion(
                questionText: cardQuestion.text,
                options: ["Yes", "No"],
                isRequired: true
            ))

            // An unanswered question counts as "No".
            let answer = results[cardQuestion.id] ?? .no
            modelContext.insert(OnboardingResponse(
                userID: userID,
                questionID: "q_\(cardQuestion.id)",
                userResponse: answer == .yes ? "Yes" : "No"
            ))
        }

        // The first Insights record: plain-Swift scores from the answers (see OnboardingScoring).
        let baselineScores = OnboardingScoring.scores(from: results)
        modelContext.insert(baselineScores.makeInsightsModel(date: .now))

        // This saves a balanced two-strength, two-growth reflection summary.
        _ = try? OnboardingReflectionService.generateAndSave(from: results)

        if let state = onboardingStates.first {
            state.isCompleted = true
            state.currentStep = OnboardingCardQuestion.totalSteps
            state.updatedAt = .now
        } else {
            modelContext.insert(OnboardingState(currentStep: OnboardingCardQuestion.totalSteps, isCompleted: true))
        }

        modelContext.saveOrLog("onboarding answers")
    }
}

// OnboardingFlowContainer (Carousel → Name → Age → Welcome) lives in
// UIScreens/Onboarding/onboardingFlow.swift.

#Preview {
    AppRootView()
        .modelContainer(
            for: [OnboardingState.self, OnboardingQuestion.self, OnboardingResponse.self,
                  Profile.self, Quest.self, InsightsModel.self, CalmDownModel.self],
            inMemory: true
        )
}

