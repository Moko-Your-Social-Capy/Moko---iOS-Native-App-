//
//  Onboarding.swift
//  Moko
//
//  The onboarding journey from welcome to the question deck and completion.
//  Merged from the former Onboarding and Onboarding_Questions files.
//

import AVFAudio
import Auth
import Foundation
import Lottie
import OSLog
import RiveRuntime
import SwiftData
import SwiftUI
import UserNotifications

// RiveRuntime also defines a `Color`, so point bare `Color` at SwiftUI's.
typealias Color = SwiftUI.Color


// ==========================================================================
// MARK: - WelcomeView
// ==========================================================================


struct WelcomeView: View {

    /// The name the user typed on the previous screen.
    let name: String
    /// Called when the user taps “Start reflections”.
    var onStart: () -> Void = {}

    /// “Nice to meet you, Sam”, or without the name if it is blank.
    private var greeting: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Nice to meet\nyou" : "Nice to meet\nyou, \(trimmed)"
    }

    var body: some View {
        OnboardingJourneyScaffold(
            currentPage: 2,
            buttonTitle: "Start reflections",
            footer: "Moko will shape the practice around your answers.",
            action: onStart
        ) {
            VStack(alignment: .leading, spacing: 0) {
                Label("WELCOME", systemImage: "sun.max.fill")
                    .font(.caption.weight(.bold))
                    .tracking(2.2)
                    .foregroundStyle(MokoColor.night.opacity(0.75))

                Text(greeting)
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .tracking(-1.2)
                    .lineSpacing(-2)
                    .foregroundStyle(MokoColor.night)
                    .padding(.top, 16)

                Text("A few quick questions help Moko understand how you move through social moments.")
                    .font(.subheadline.weight(.medium))
                    .lineSpacing(3)
                    .foregroundStyle(MokoColor.night.opacity(0.82))
                    .padding(.top, 14)

                Spacer(minLength: 22)

                // Capybara mascot waving, hidden from VoiceOver.
                MokoMascot(mood: .wave, size: 205)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)

                Spacer(minLength: 22)

                HStack(spacing: 10) {
                    Image(systemName: "lock.fill")
                        .font(.caption.weight(.bold))
                    Text("Your answers stay personal to you.")
                        .font(.caption.weight(.semibold))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(MokoColor.night.opacity(0.86))
                .padding(12)
                .background(MokoColor.surface.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

#Preview {
    NavigationStack {
        WelcomeView(name: "Aditi")
    }
}

// ==========================================================================
// MARK: - FamiliarIntroView
// ==========================================================================


// MARK: - Model

/// One familiar situation: the picture, the words, and how the words break into lines.
struct FamiliarSituation: Identifiable {
    let id: Int
    let imageName: String
    /// The whole sentence. VoiceOver reads this instead of the split lines.
    let quote: String
    /// The headline split into lines, so one word can be circled.
    let headline: [HeadlineLine]
    /// The size that keeps this headline inside the colour header.
    let headlineSize: CGFloat
    /// Height divided by width of the cropped situation illustration.
    let aspect: CGFloat

    /// A single headline line: words, an optional circled word, then more words.
    struct HeadlineLine: Identifiable {
        let id = UUID()
        var before: String = ""
        var circled: String?
        var after: String = ""
    }
}

extension FamiliarSituation {
    /// The five cards, in swipe order.
    static let all: [FamiliarSituation] = [
        FamiliarSituation(
            id: 0,
            imageName: "familiar_a",
            quote: "Someone took credit for my idea, and I didn’t say anything.",
            headline: [
                .init(before: "SOMEONE TOOK"),
                .init(before: "CREDIT FOR"),
                .init(before: "MY", circled: "IDEA", after: ", AND"),
                .init(before: "I DIDN’T SAY"),
                .init(before: "ANYTHING.")
            ],
            headlineSize: 23,
            aspect: 218.0 / 192.0
        ),
        FamiliarSituation(
            id: 1,
            imageName: "familiar_b",
            quote: "I held my cup at the party, wanting to join in but frozen in place.",
            headline: [
                .init(before: "I HELD MY CUP"),
                .init(before: "AT THE PARTY,"),
                .init(circled: "FROZEN", after: "IN PLACE.")
            ],
            headlineSize: 23,
            aspect: 218.0 / 192.0
        ),
        FamiliarSituation(
            id: 2,
            imageName: "familiar_c",
            quote: "A neighbor greeted me in the hallway and my mind went blank instantly.",
            headline: [
                .init(before: "A NEIGHBOR"),
                .init(before: "GREETED ME IN"),
                .init(before: "THE HALLWAY AND"),
                .init(before: "MY MIND WENT"),
                .init(circled: "BLANK", after: "INSTANTLY.")
            ],
            headlineSize: 22,
            aspect: 218.0 / 192.0
        ),
        FamiliarSituation(
            id: 3,
            imageName: "familiar_d",
            quote: "Everyone was laughing and sharing stories but I could not find an opening to speak.",
            headline: [
                .init(before: "EVERYONE WAS"),
                .init(before: "LAUGHING AND"),
                .init(before: "SHARING STORIES"),
                .init(before: "BUT I COULD NOT"),
                .init(before: "FIND AN"),
                .init(circled: "OPENING", after: "TO SPEAK.")
            ],
            headlineSize: 20,
            aspect: 218.0 / 192.0
        ),
        FamiliarSituation(
            id: 4,
            imageName: "familiar_e",
            quote: "I rewrote the text three times but kept my phone down without sending it.",
            headline: [
                .init(before: "I REWROTE THE"),
                .init(before: "TEXT THREE TIMES"),
                .init(before: "BUT KEPT MY"),
                .init(before: "PHONE DOWN"),
                .init(before: "WITHOUT"),
                .init(circled: "SENDING", after: "IT.")
            ],
            headlineSize: 20,
            aspect: 218.0 / 192.0
        )
    ]
}

// MARK: - Intro

/// The first familiar screen. It is the root of the intro flow.
struct FamiliarIntroView: View {
    /// Called with this screen's number when the arrow is tapped.
    var onAdvance: (Int) -> Void
    /// Called when the X is tapped.
    var onSkip: () -> Void

    var body: some View {
        FamiliarScreen(
            situation: FamiliarSituation.all[0],
            step: 0,
            total: FamiliarSituation.all.count,
            isLast: false,
            onAdvance: { onAdvance(0) },
            onSkip: onSkip
        )
    }
}

// MARK: - Screen

/// One familiar screen: colour wave, headline, picture and round arrow.
struct FamiliarScreen: View {
    let situation: FamiliarSituation
    let step: Int
    let total: Int
    let isLast: Bool
    let onAdvance: () -> Void
    let onSkip: () -> Void

    /// The colour for this screen: yellow, green, lavender, blue, then round again.
    private var tint: Color { FamiliarPalette.tint(for: step) }

    var body: some View {
        // The drawing keeps the design's share of the width, so the layout looks the same on every phone.
        GeometryReader { proxy in
            let headerHeight: CGFloat = 360
            let buttonSpace: CGFloat = 84
            let availableArtHeight = max(0, proxy.size.height - headerHeight - buttonSpace)
            let artWidth = min(proxy.size.width * (330.0 / 390.0),
                               availableArtHeight / situation.aspect)
            VStack(spacing: 0) {
                header
                illustration(width: artWidth)
                Spacer(minLength: 0)
                FamiliarNextButton(tint: tint, isLast: isLast, action: onAdvance)
                    .padding(.bottom, 26)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A white page under everything, like the empty lower half of the design.
            .background(Color.white)
        }
        // The colour block runs behind the status bar and the nav bar.
        .ignoresSafeArea()
        // The back button of the navigation bar uses this dark ink.
        .tint(FamiliarPalette.ink)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("Situation \(step + 1) of \(total)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FamiliarPalette.ink)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Skip", action: onSkip)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(FamiliarPalette.ink)
            }
        }
        // A tiny tap when this screen becomes the one on show.
        .sensoryFeedback(.selection, trigger: step)
    }

    // MARK: Header

    private var header: some View {
        ZStack(alignment: .topLeading) {
            // The whole block takes this screen's colour.
            FamiliarWaveHeader().fill(tint)

            VStack(alignment: .leading, spacing: 0) {
                headline
                    .padding(.top, 112)
            }
            .padding(.horizontal, 24)
        }
        .frame(height: 360)
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(situation.headline) { line in
                FamiliarHeadlineLine(line: line, size: situation.headlineSize)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(situation.quote)
    }

    // MARK: Illustration

    private func illustration(width: CGFloat) -> some View {
        // The new image stays fully visible even on short screens.
        Image(situation.imageName)
            .resizable()
            .scaledToFit()
            .frame(width: width, height: width * situation.aspect)
            .frame(maxWidth: .infinity)
            // The headline already tells the story, so VoiceOver can skip this.
            .accessibilityHidden(true)
    }
}

/// Moves through every familiar story before opening the onboarding questions.
struct OnboardingFamiliarFlowView: View {
    var onFinish: () -> Void

    // This remembers which familiar story is on screen.
    @State private var currentStep = 0

    var body: some View {
        FamiliarScreen(
            situation: FamiliarSituation.all[currentStep],
            step: currentStep,
            total: FamiliarSituation.all.count,
            isLast: currentStep == FamiliarSituation.all.count - 1,
            onAdvance: advance,
            onSkip: onFinish
        )
    }

    private func advance() {
        if currentStep < FamiliarSituation.all.count - 1 {
            currentStep += 1
        } else {
            onFinish()
        }
    }
}

#Preview {
    FamiliarIntroView(onAdvance: { _ in }, onSkip: {})
}

// ==========================================================================
// MARK: - FamiliarScreenComponents
// ==========================================================================


// MARK: - Palette

/// The bright palette the familiar screens use. Each screen cycles through it.
enum FamiliarPalette {
    /// The big block behind the question.
    static let green = Color(hex: 0xB8F500)
    /// The next button and the step the user is on.
    static let yellow = Color(hex: 0xFFE81A)
    /// The oval drawn around one word.
    static let lavender = Color(hex: 0xC3A6FF)
    /// The fourth colour in the cycle.
    static let blue = Color(hex: 0x0AA5FF)
    /// Question text, the dashes and the arrow.
    static let ink = Color(hex: 0x1B1B1B)

    /// The colour for a screen: yellow, green, lavender, blue, then round again.
    static func tint(for step: Int) -> Color {
        switch step % 4 {
        case 0: yellow
        case 1: green
        case 2: lavender
        default: blue
        }
    }
}

// MARK: - Wave header

/// A colour block whose lower edge rolls like a wave, traced from the design.
struct FamiliarWaveHeader: Shape {
    func path(in rect: CGRect) -> Path {
        // The design was drawn on a 390 x 392 board, so stretch from that.
        let x = rect.width / 390
        let y = rect.height / 392

        var path = Path()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 390 * x, y: 0))
        path.addLine(to: CGPoint(x: 390 * x, y: 322 * y))
        // Three soft dips make the wavy bottom edge.
        path.addCurve(
            to: CGPoint(x: 238 * x, y: 324 * y),
            control1: CGPoint(x: 342 * x, y: 356 * y),
            control2: CGPoint(x: 300 * x, y: 302 * y)
        )
        path.addCurve(
            to: CGPoint(x: 60 * x, y: 324 * y),
            control1: CGPoint(x: 176 * x, y: 346 * y),
            control2: CGPoint(x: 120 * x, y: 300 * y)
        )
        path.addCurve(
            to: CGPoint(x: 0, y: 338 * y),
            control1: CGPoint(x: 32 * x, y: 336 * y),
            control2: CGPoint(x: 14 * x, y: 330 * y)
        )
        path.closeSubpath()
        return path
    }
}

// MARK: - Headline line

/// One headline line. A single word gets a hand-drawn accent oval.
struct FamiliarHeadlineLine: View {
    let line: FamiliarSituation.HeadlineLine
    let size: CGFloat

    // This setting removes the moving ink for people who prefer less motion.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // This value draws the accent oval after the highlighted word appears.
    @State private var circleProgress = 0.0

    var body: some View {
        HStack(spacing: 8) {
            if !line.before.isEmpty {
                Text(line.before)
                    .lineLimit(1)
                    // On a very narrow phone the line shrinks instead of clipping.
                    .minimumScaleFactor(0.75)
            }

            if let circled = line.circled {
                circledWord(circled)
            }

            if !line.after.isEmpty {
                Text(line.after)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    // A comma hugs the oval; other words keep a normal space.
                    .padding(.leading, line.after.hasPrefix(",") ? -8 : 0)
            }
        }
        .font(.system(size: size, weight: .black))
        .textCase(.uppercase)
        .foregroundStyle(FamiliarPalette.ink)
        // The oval draws once for each highlighted onboarding word.
        .task(id: line.circled) {
            guard line.circled != nil else { return }
            guard !reduceMotion else {
                circleProgress = 1
                return
            }

            circleProgress = 0
            withAnimation(MokoMotion.inkReveal) {
                circleProgress = 1
            }
        }
    }

    /// One word with the accent oval drawn around it.
    private func circledWord(_ word: String) -> some View {
        Text(word)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            // Room inside the oval so the word never touches the line.
            .padding(.horizontal, 9)
            .padding(.vertical, 1)
            .overlay {
                Capsule()
                    .trim(from: 0, to: circleProgress)
                    .stroke(
                        MokoColor.tangerine,
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
            }
    }
}

// MARK: - Nav buttons

/// The round button with a dark arrow in it. Its label changes on the last card.
struct FamiliarNextButton: View {
    let tint: Color
    let isLast: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(tint)
                .frame(width: 58, height: 58)
                .overlay {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(FamiliarPalette.ink)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isLast ? "Continue" : "Next situation")
    }
}

/// A small X that leaves the intro.
struct FamiliarSkipButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(FamiliarPalette.ink.opacity(0.85))
                .frame(width: 32, height: 32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Skip intro")
    }
}

// ==========================================================================
// MARK: - NameEntryView
// ==========================================================================


private enum NameAgeStep: Hashable {
    case age
}

/// Keeps the older entry point on the same separate name and age screens.
struct NameEntryView: View {
    var initialName = ""
    var initialAge = 20
    var ageRange: ClosedRange<Int> = 13...100
    var onContinue: (String, Int) -> Void = { _, _ in }

    // This carries the name from the first page to the age prompt.
    @State private var enteredName: String
    // This lets the native back button return from age to name.
    @State private var path: [NameAgeStep] = []

    init(
        initialName: String = "",
        initialAge: Int = 20,
        ageRange: ClosedRange<Int> = 13...100,
        onContinue: @escaping (String, Int) -> Void = { _, _ in }
    ) {
        self.initialName = initialName
        self.initialAge = initialAge
        self.ageRange = ageRange
        self.onContinue = onContinue
        _enteredName = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack(path: $path) {
            OnboardingNameStepView(initialName: initialName) { name in
                enteredName = name
                path.append(.age)
            }
            .onboardingNavigationBar()
            .navigationDestination(for: NameAgeStep.self) { _ in
                OnboardingAgeStepView(
                    initialName: enteredName,
                    initialAge: initialAge,
                    ageRange: ageRange
                ) { age in
                    onContinue(enteredName, age)
                }
                .onboardingNavigationBar()
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    MokoProgressBar(progress: path.isEmpty ? 0.1 : 0.14)
                        .frame(width: 220, height: MokoLayout.progressBarHeight)
                        .accessibilityLabel(path.isEmpty ? "Name step" : "Age step")
                }
            }
        }
        .tint(MokoColor.night)
    }
}

#Preview {
    NavigationStack {
        NameEntryView()
    }
}

// ==========================================================================
// MARK: - onboardingFlow
// ==========================================================================


// MARK: - Steps

/// One pushed screen in the short onboarding flow, in the order the user sees them.
enum OnboardingStep: Int, Hashable, CaseIterable {
    case nameEntry
    case ageEntry
    case screening
    case screeningResult
    case howItWorks
    case microphonePermission
    case reminderWarmUp
    case createAccount
}

/// Keeps the in-progress onboarding answers in one shared object.
/// A reference type means the result screen reads the very latest answers,
/// even if SwiftUI has not redrawn the parent yet.
@MainActor
final class OnboardingDraft {
    var answers: [Int: OnboardingAnswer] = [:]
    var result: OnboardingReflectionResult?
}

/// Hosts profile setup, the assessment, optional permissions, and the final
/// account step after the intro.
struct OnboardingFlowContainer: View {
    /// A person who tapped "Let's go" still needs an account at the end.
    var requiresAccount: Bool = true
    /// A person who signed in from the intro already has an account.
    var existingEmail: String = ""
    /// Called after account creation, with the screening answers needed for Insights.
    var onComplete: (String, Int, [Int: OnboardingAnswer], String) -> Void

    /// Each pushed step keeps the system Back button and swipe-to-go-back gesture.
    @State private var path: [OnboardingStep] = []

    // This remembers the name if the person leaves onboarding and comes back.
    @AppStorage("userName") private var userName = ""
    // This remembers the age if the person leaves onboarding and comes back.
    @AppStorage("userAge") private var userAge = 20

    // This keeps the yes/no answers and the scored summary until the plan is saved.
    @State private var draft = OnboardingDraft()
    var body: some View {
        ZStack {
            MokoColor.surface.ignoresSafeArea()

            NavigationStack(path: $path) {
                OnboardingNameStepView(initialName: userName) { name in
                    userName = name
                    path.append(.ageEntry)
                }
                .onboardingNavigationBar()
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        MokoProgressBar(progress: Double(OnboardingStep.nameEntry.rawValue + 2) / Double(OnboardingStep.allCases.count + 1))
                            .frame(width: 220, height: MokoLayout.progressBarHeight)
                            .accessibilityLabel("Step 2 of \(OnboardingStep.allCases.count + 1)")
                    }
                }
                .navigationDestination(for: OnboardingStep.self) { step in
                    destination(for: step)
                        .toolbar {
                            if step != .screeningResult && step != .howItWorks &&
                                step != .microphonePermission &&
                                step != .reminderWarmUp &&
                                step != .createAccount {
                                ToolbarItem(placement: .principal) {
                                    MokoProgressBar(progress: Double(step.rawValue + 2) / Double(OnboardingStep.allCases.count + 1))
                                        .frame(width: 220, height: MokoLayout.progressBarHeight)
                                        .accessibilityLabel("Step \(step.rawValue + 2) of \(OnboardingStep.allCases.count + 1)")
                                }
                            }
                        }
            }
        }
        }
        .tint(MokoColor.night)
    }

    @ViewBuilder
    private func destination(for step: OnboardingStep) -> some View {
        switch step {
        case .nameEntry:
            OnboardingNameStepView(initialName: userName) { name in
                userName = name
                path.append(.ageEntry)
            }
            .onboardingNavigationBar()

        case .ageEntry:
            OnboardingAgeStepView(initialName: userName, initialAge: userAge) { age in
                userAge = age
                path.append(.screening)
            }
            .onboardingNavigationBar()

        case .reminderWarmUp:
            OnboardingReminderWarmUpView {
                // People who signed in already have an account. Everyone else
                // creates one now, before the plan is saved.
                if requiresAccount {
                    path.append(.createAccount)
                } else {
                    onComplete(userName, userAge, draft.answers, existingEmail)
                }
            }

        case .createAccount:
            OnboardingEmailSignUpView { email in
                onComplete(userName, userAge, draft.answers, email)
            }
            .onboardingNavigationBar()

        case .microphonePermission:
            OnboardingMicrophonePermissionView {
                path.append(.reminderWarmUp)
            }

        case .screening:
            OnboardingFlowView(
                questions: OnboardingCardQuestion.all,
                totalSteps: OnboardingCardQuestion.totalSteps,
                onFinish: { result in
                    // Merge with the answers saved after every swipe. This keeps
                    // the final card (or an earlier one) from being lost.
                    let merged = draft.answers.merging(result) { _, latest in latest }
                    draft.answers = merged
                    draft.result = try? OnboardingReflectionService.calculate(from: merged)
                    path.append(.screeningResult)
                },
                onBack: { if !path.isEmpty { path.removeLast() } },
                onProgress: { partial in
                    draft.answers = partial
                }
            )

        case .screeningResult:
            OnboardingScreeningResultView(
                answers: draft.answers,
                result: draft.result,
                onContinue: {
                    path.append(.howItWorks)
                },
                onRetry: {
                    draft.result = nil
                    if !path.isEmpty { path.removeLast() }
                }
            )
            .toolbar(.hidden, for: .navigationBar)

        case .howItWorks:
            OnboardingHowItWorksView {
                path.append(.microphonePermission)
            }

        }
    }
}

// MARK: - Shared screen scaffold

/// Rounded hero card used by both personalized onboarding screens.
struct OnboardingJourneyCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(24)
        .background(MokoColor.skyTint, in: RoundedRectangle(
            cornerRadius: MokoLayout.cardRadius,
            style: .continuous
        ))
    }
}

/// Small two-dot indicator shown below the card.
struct OnboardingJourneyDots: View {
    let currentPage: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(1...2, id: \.self) { page in
                Circle()
                    .fill(page == currentPage ? MokoColor.tangerine : MokoColor.skyTint.opacity(0.7))
                    .frame(width: page == currentPage ? 8 : 6, height: page == currentPage ? 8 : 6)
            }
        }
        .accessibilityLabel("Step \(currentPage) of 2")
    }
}

/// Card, dots, primary CTA and quiet footer assembled in one shared layout.
struct OnboardingJourneyScaffold<Content: View>: View {
    let currentPage: Int
    let buttonTitle: String
    let footer: String
    var isEnabled = true
    let action: () -> Void
    @ViewBuilder let content: () -> Content


    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                OnboardingJourneyCard(content: content)
                    .frame(minHeight: 500)
                    .padding(.horizontal, 14)
                    .padding(.top, 12)

                OnboardingJourneyDots(currentPage: currentPage)
                    .padding(.top, 18)

                MokoPrimaryButton(title: buttonTitle, isEnabled: isEnabled, action: action)
                    .padding(.horizontal, 22)
                    .padding(.top, 22)

                Text(footer)
                    .font(.caption)
                    .foregroundStyle(MokoColor.nightMuted)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 24)
            }
        }
        .scrollIndicators(.hidden)
        .background(MokoColor.surface.ignoresSafeArea())
    }
}

// MARK: - Nav bar style

extension View {
    /// Shows the system navigation bar (and its default back button) while keeping
    /// the onboarding background visible behind it.
    func onboardingNavigationBar() -> some View {
        self
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}

#Preview {
    OnboardingFlowContainer(onComplete: { _, _, _, _ in })
}

// ==========================================================================
// MARK: - MicrophonePermissionView
// ==========================================================================


// Share the app's mint, white, forest, and readable text colors.

// MARK: - Microphone permission

struct MicrophonePermissionView: View {
    // Close this screen without changing any permission.
    @Environment(\.dismiss) private var dismiss
    // Opens the Settings app when microphone access was denied.
    @Environment(\.openURL) private var openURL
    // Refresh the status after the person returns from Settings.
    @Environment(\.scenePhase) private var scenePhase

    // The shared permission store. Reading it never shows a popup.
    @State private var settings = SettingsStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MokoLayout.Space.s4) {
                MokoMascot(mood: .curious, size: 180)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: settings.microphoneStatus == .granted ? "mic.fill" : "mic.slash")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(MokoColor.sky)
                            .padding(MokoLayout.Space.s3)
                            .background(MokoColor.surface, in: Circle())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, MokoLayout.Space.s6)
                    .accessibilityHidden(true)

                Text("Microphone")
                    .font(.title.weight(.bold))
                    .foregroundStyle(MokoColor.night)
                    .accessibilityAddTraits(.isHeader)

                HStack {
                    Text("Status")
                    Spacer()
                    Text(settings.microphoneStatusLabel)
                        .fontWeight(.semibold)
                        .foregroundStyle(settings.microphoneStatus == .granted
                                         ? MokoColor.sky
                                         : MokoColor.error)
                }
                .font(.body)
                .padding(MokoLayout.Space.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mokoCard()

                Text("Moko uses the microphone only when you record a voice reflection in a debrief. You can always type instead.")
                    .font(.body)
                    .foregroundStyle(MokoColor.nightMuted)
                    .fixedSize(horizontal: false, vertical: true)

                if let message = settings.microphoneMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(MokoColor.error)
                }
            }
            .padding(MokoLayout.Space.page)
        }
        .background(MokoBackdrop())
        // Keep the action within reach while larger text scrolls above it.
        .safeAreaInset(edge: .bottom) {
            actionButton
                .buttonStyle(.borderedProminent)
                .tint(MokoColor.sky)
                .buttonBorderShape(.capsule)
                .padding(.horizontal, MokoLayout.Space.page)
                .padding(.vertical, MokoLayout.Space.s3)
                .background(MokoColor.surface.ignoresSafeArea(edges: .bottom))
        }
        .navigationTitle("Microphone")
        .navigationBarTitleDisplayMode(.inline)
        .task { await settings.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await settings.refresh() }
            }
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch settings.microphoneStatus {
        case .undetermined:
            Button {
                Task { await settings.requestMicrophonePermission() }
            } label: {
                primaryLabel("Allow microphone")
            }
        case .denied:
            Button {
                // "app-settings:" deep-links straight into this app's Settings page.
                if let url = URL(string: "app-settings:") { openURL(url) }
            } label: {
                primaryLabel("Open iOS Settings")
            }
        default:
            Button { dismiss() } label: {
                primaryLabel("Done")
            }
        }
    }

    private func primaryLabel(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
    }
}

// MARK: - Account deleted

struct AccountDeletedConfirmation: View {
    /// Called when the user taps Continue (goes back to the start of the app).
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(MokoColor.sky)
                .accessibilityHidden(true)

            Text("Your account was deleted")
                .font(.title.weight(.bold))
                .foregroundStyle(MokoColor.night)

            Text("Your account and local Moko data have been removed.")
                .font(.body)
                .foregroundStyle(MokoColor.nightMuted)

            Spacer()

            Button(action: onContinue) {
                Text("Continue")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .tint(MokoColor.sky)
            .buttonBorderShape(.capsule)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(MokoBackdrop())
    }
}

#Preview("Microphone") {
    NavigationStack { MicrophonePermissionView() }
}

#Preview("Microphone — Larger Text") {
    NavigationStack { MicrophonePermissionView() }
        .environment(\.dynamicTypeSize, .accessibility3)
}

#Preview("Account deleted") {
    AccountDeletedConfirmation(onContinue: {})
}

// ==========================================================================
// ==========================================================================
// MARK: - Redesigned onboarding steps (2026-12)
// ==========================================================================

// MARK: - Welcome

/// The first onboarding screen: a Sky wave band, Moko waving with a small
/// speech bubble, a "Let's go" button and a "Log in" link.
struct OnboardingWelcomeView: View {
    /// Moves on to the consent screen.
    var onLetsGo: () -> Void = {}
    /// Sends the user to the sign-in screen instead of the flow.
    var onLogIn: () -> Void = {}

    var body: some View {
        ZStack(alignment: .bottom) {
            // The Sky top band with the hand-drawn wave edge.
            MokoWaveBand(color: MokoColor.sky, height: 120)
                .frame(maxWidth: .infinity)
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea(edges: .top)

            ScrollView {
                VStack(spacing: 18) {
                    Spacer(minLength: 24)

                    // Moko sits at the bottom of the screen with a small speech bubble.
                    VStack(alignment: .center, spacing: 10) {
                        MokoMascot(mood: .wave, size: 180)
                            .frame(maxWidth: .infinity)

                        SpeechBubble(text: "Hi! Ready to try?")
                            .padding(.bottom, 6)
                    }

                    Text("Hey, I'm Moko.")
                        .font(MokoFont.headlineLG)
                        .fontWeight(.bold)
                        .foregroundStyle(MokoColor.night)
                        .multilineTextAlignment(.center)
                        .lineSpacing(0.8)

                    Text("Small daily quests and one honest chat after are all it takes.")
                        .font(MokoFont.bodyMD)
                        .foregroundStyle(MokoColor.night.opacity(0.85))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)

                    MokoPrimaryButton(title: "Let's go") {
                        onLetsGo()
                    }

                    Button(action: onLogIn) {
                        Text("Log in")
                            .font(MokoFont.bodyBold)
                            .foregroundStyle(MokoColor.sky)
                    }
                }
                .padding(24)
            }
        }
    }
}

/// A tiny speech bubble Moko talks from, sitting on top of the mascot.
struct SpeechBubble: View {
    var text: String

    var body: some View {
        Text(text)
            .font(MokoFont.bodyBold)
            .foregroundStyle(MokoColor.night)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(MokoColor.sunshineTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(MokoColor.sunshine, lineWidth: 2)
            }
    }
}

// MARK: - Consent

/// What Moko saves, and the two buttons with equal weight.
struct OnboardingConsentView: View {
    /// The user allows Moko to save their progress.
    var onAllow: () -> Void = {}
    /// The user does not want to continue with the plan.
    var onNoThanks: () -> Void = {}

    var body: some View {
        VStack(spacing: 24) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("Before we ")
                    .font(MokoFont.headlineLG)
                    .foregroundStyle(MokoColor.night)
                MokoHandwrittenRevealText(text: "start", size: 34, color: MokoColor.tangerineEdge)
            }
            .accessibilityElement(children: .combine)

            Text("Moko saves your name, age, screening answers and quest progress on this device to personalize your plan. You can delete your data in Settings.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.85))
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            Spacer(minLength: 12)

            consentChoiceButton("Continue", action: onAllow)
            consentChoiceButton("No thanks", action: onNoThanks)
        }
        .padding(24)
    }

    private func consentChoiceButton(
        _ title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)
                .frame(maxWidth: .infinity)
                .frame(height: MokoLayout.primaryButtonHeight)
                .background(MokoColor.sunshineTint, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(MokoColor.night, lineWidth: 1.5)
                }
        }
        .buttonStyle(MokoPressStyle())
    }
}

// MARK: - Name

/// The speech-bubble prompt shared by the name and age steps.
struct OnboardingMascotPrompt: View {
    let message: String

    var body: some View {
        HStack(spacing: 6) {
            Image("MokoCostume01")
                .resizable()
                .scaledToFit()
                .frame(width: 78, height: 88)
                .accessibilityHidden(true)

            Text(message)
                .font(.system(size: 23, weight: .heavy, design: .rounded))
                .foregroundStyle(MokoColor.night)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 17)
                .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(alignment: .leading) {
                    OnboardingPromptTail()
                        .fill(MokoColor.skyTint)
                        .frame(width: 14, height: 20)
                        .offset(x: -7)
                }
        }
        .accessibilityElement(children: .combine)
    }
}

/// This small triangle joins Moko's speech bubble to the character.
private struct OnboardingPromptTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The name step: what Moko calls the user.
struct OnboardingNameStepView: View {
    var initialName: String = ""
    var onContinue: (String) -> Void = { _ in }

    // This holds the name while the person types.
    @State private var name = ""
    // This opens the keyboard as soon as the name step appears.
    @FocusState private var isNameFocused: Bool

    init(initialName: String = "", onContinue: @escaping (String) -> Void = { _ in }) {
        self.initialName = initialName
        self.onContinue = onContinue
        _name = State(initialValue: initialName)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                OnboardingMascotPrompt(message: "Nice to meet you! What should I call you?")
                    .padding(.top, 24)

                TextField(
                    "",
                    text: $name,
                    prompt: Text("Your name")
                        .foregroundStyle(MokoColor.nightMuted.opacity(0.5))
                )
                .font(MokoFont.headlineMD)
                .foregroundStyle(MokoColor.night)
                .tint(MokoColor.sky)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .focused($isNameFocused)
                .onSubmit(submit)
                .accessibilityLabel("Your name")
                .padding(.top, 52)
                .padding(.bottom, 10)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(MokoColor.sky)
                        .frame(height: 3)
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .background(MokoColor.surface.ignoresSafeArea())
        // This keeps the disabled action visible above the keyboard.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(action: submit) {
                Text("Continue")
                    .font(MokoFont.Typeface.button.font)
                    .foregroundStyle(canContinue ? MokoColor.night : MokoColor.nightMuted)
                    .frame(maxWidth: .infinity)
                    .frame(height: MokoLayout.primaryButtonHeight)
                    .background(canContinue ? MokoColor.tangerine : MokoColor.skyTint, in: Capsule())
            }
            .disabled(!canContinue)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(MokoColor.surface)
        }
        // The task focuses the name field so the system keyboard opens on arrival.
        .task {
            isNameFocused = true
        }
    }

    private var canContinue: Bool {
        !trimmedName.isEmpty
    }

    private func submit() {
        guard canContinue else { return }
        onContinue(trimmedName)
    }
}

// MARK: - Age

/// The age step: a wheel picker.
struct OnboardingAgeStepView: View {
    var initialName: String = ""
    var initialAge: Int = 20
    var ageRange: ClosedRange<Int> = 13...100
    var onContinue: (Int) -> Void = { _ in }

    // This remembers the number the picker is resting on.
    @State private var selectedAge: Int

    init(
        initialName: String = "",
        initialAge: Int = 20,
        ageRange: ClosedRange<Int> = 13...100,
        onContinue: @escaping (Int) -> Void = { _ in }
    ) {
        self.initialName = initialName
        self.initialAge = initialAge
        self.ageRange = ageRange
        self.onContinue = onContinue
        _selectedAge = State(initialValue: initialAge)
    }

    var body: some View {
        VStack(spacing: 0) {
            OnboardingMascotPrompt(message: "How old are you, \(initialName)?")
                .padding(.top, 24)

            Spacer(minLength: 20)

            // The system wheel makes the age choice scrollable and accessible.
            Picker("Age", selection: $selectedAge) {
                ForEach(ageRange, id: \.self) { age in
                    Text("\(age)")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(age == selectedAge ? MokoColor.night : MokoColor.nightMuted.opacity(0.72))
                        .scaleEffect(age == selectedAge ? 1.35 : 1)
                        .frame(maxWidth: .infinity)
                        .tag(age)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(height: 290)
            .background {
                Capsule()
                    .fill(MokoColor.sunshine)
                    .frame(width: 232, height: 78)
                    .overlay {
                        Capsule()
                            .stroke(MokoColor.night, lineWidth: 2.5)
                    }
            }
            // VoiceOver announces the selected age instead of reading the whole wheel.
            .accessibilityLabel("Your age")
            .accessibilityValue("\(selectedAge) years")

            Spacer(minLength: 20)

            Text("This helps me pick quests that suit you.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.nightMuted)
                .multilineTextAlignment(.center)
                .padding(.bottom, 18)
        }
        .padding(.horizontal, 22)
        .background(MokoColor.surface.ignoresSafeArea())
        // This keeps the main action above the bottom safe area.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MokoPrimaryButton(title: "Continue") {
                onContinue(selectedAge)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(MokoColor.surface)
        }
        // A light tap confirms each age change.
        .sensoryFeedback(.selection, trigger: selectedAge)
    }
}

// MARK: - Who you are

/// The "who you are" step: student, working, between things or something else.
struct OnboardingWhoYouAreView: View {
    var options: [String] = ["Student", "Working", "Between things", "Something else"]
    var onContinue: (String) -> Void = { _ in }

    // This stores the one answer the person chooses.
    @State private var selected: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Which sounds\nmost like you?")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(MokoColor.night)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 76)
                .padding(.bottom, 58)

            ZStack(alignment: .topTrailing) {
                VStack(spacing: 12) {
                    ForEach(options, id: \.self) { option in
                        Button {
                            selected = option
                        } label: {
                            optionCard(option, isSelected: selected == option)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(optionTitle(for: option))
                        .accessibilityAddTraits(selected == option ? .isSelected : [])
                    }
                }

                Image("MokoCostume01")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 72, height: 82)
                    .offset(x: -10, y: -48)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(MokoColor.surface.ignoresSafeArea())
        // This keeps Continue visible above the bottom safe area.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MokoPrimaryButton(title: "Continue", isEnabled: selected != nil) {
                guard let selected else { return }
                onContinue(selected)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(MokoColor.surface)
        }
        // A soft tap confirms the selected answer.
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func optionTitle(for option: String) -> String {
        switch option {
        case "Student": "I'm a student"
        case "Working": "I'm working"
        case "Between things": "I'm between things"
        default: option
        }
    }

    private func optionIcon(for option: String) -> String {
        switch option {
        case "Student": "graduationcap"
        case "Working": "briefcase"
        case "Between things": "compass"
        default: "sparkles"
        }
    }

    private func optionCard(_ option: String, isSelected: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: optionIcon(for: option))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(MokoColor.night)
                .frame(width: 36, height: 36)
                .background(MokoColor.surface, in: Circle())

            Text(optionTitle(for: option))
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)

            Spacer(minLength: 8)

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(MokoColor.surface)
                    .frame(width: 22, height: 22)
                    .background(MokoColor.night, in: Circle())
            } else {
                Circle()
                    .fill(MokoColor.surface)
                    .frame(width: 22, height: 22)
                    .overlay {
                        Circle()
                            .stroke(MokoColor.nightMuted.opacity(0.3), lineWidth: 1.5)
                    }
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .background(
            isSelected ? MokoColor.sunshine : MokoColor.skyTint,
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(isSelected ? MokoColor.night : .clear, lineWidth: 2.5)
        }
    }
}

// MARK: - Goals

/// The goals step: pick up to two of Courage, Clarity, Presence, Warmth.
struct OnboardingGoalsView: View {
    var options: [String] = ["Courage", "Clarity", "Presence", "Warmth"]
    var onContinue: (String) -> Void = { _ in }

    @State private var selected: Set<String> = []

    var body: some View {
        VStack(spacing: 24) {
            Text("What do you want to grow?")
                .font(MokoFont.headlineLG)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)

            Text("Pick up to two. Moko will weave them into your quests.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.85))
                .multilineTextAlignment(.center)

            Spacer(minLength: 12)

            VStack(spacing: 12) {
                ForEach(options, id: \.self) { option in
                    Button(action: {
                        if let first = selected.first, selected.count >= 2, !selected.contains(option) {
                            selected.remove(first)
                        }
                        if selected.contains(option) {
                            selected.remove(option)
                        } else {
                            selected.insert(option)
                        }
                    }) {
                        // The selected card is Sunshine with a 3pt Night outline and a check.
                        optionCard(title: option, isSelected: selected.contains(option))
                    }
                    .buttonStyle(.plain)
                }
            }

            MokoPrimaryButton(title: "Continue") {
                onContinue(selected.sorted().joined(separator: ", "))
            }
        }
        .padding(24)
    }

    private func optionCard(title: String, isSelected: Bool) -> some View {
        ZStack(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(isSelected ? MokoColor.sunshine : MokoColor.surface)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 30, height: 30)
                    .padding(.trailing, 16)
            }
            if isSelected {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(MokoColor.night, lineWidth: 3)
            }
            Text(title)
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
        }
    }
}

// MARK: - Reinforcement

/// Moko cheers the user's picks.
struct OnboardingReinforcementView: View {
    var picks: String = ""
    var onContinue: () -> Void = {}

    var body: some View {
        ZStack(alignment: .top) {
            MokoWaveBand(color: MokoColor.sunshine, height: 112)
                .frame(maxWidth: .infinity)
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea(edges: .top)

            VStack(spacing: 24) {
                Spacer(minLength: 30)

                MokoMascot(mood: .cheer, size: 190)
                    .frame(maxWidth: .infinity)

                Text("You picked \(picks.isEmpty ? "something brave" : picks)!")
                    .font(MokoFont.headlineLG)
                    .foregroundStyle(MokoColor.night)
                    .multilineTextAlignment(.center)
                    .lineSpacing(0.8)

                Text("Moko loves it. Small steps with a big heart are how confidence grows.")
                    .font(MokoFont.bodyMD)
                    .foregroundStyle(MokoColor.night.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)

                MokoPrimaryButton(title: "Let's keep going", action: onContinue)
            }
            .padding(24)
        }
    }
}

// MARK: - Situations

/// The situations step: College, Job, Family, Dating, multi-select.
struct OnboardingSituationsView: View {
    var options: [String] = ["College", "Job", "Family", "Dating"]
    var onContinue: (String) -> Void = { _ in }

    @State private var selected: Set<String> = []

    var body: some View {
        VStack(spacing: 24) {
            Text("Where do you want Moko to help?")
                .font(MokoFont.headlineLG)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)

            Text("Pick the situations that feel close to your real life.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.85))
                .multilineTextAlignment(.center)

            Spacer(minLength: 12)

            VStack(spacing: 12) {
                ForEach(options, id: \.self) { option in
                    Button(action: {
                        if selected.contains(option) {
                            selected.remove(option)
                        } else {
                            selected.insert(option)
                        }
                    }) {
                        selectedCard(title: option, isSelected: selected.contains(option))
                    }
                    .buttonStyle(.plain)
                }
            }

            MokoPrimaryButton(title: "Continue") {
                onContinue(selected.sorted().joined(separator: ", "))
            }
        }
        .padding(24)
    }

    private func selectedCard(title: String, isSelected: Bool) -> some View {
        ZStack(alignment: .trailing) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(isSelected ? MokoColor.sunshine : MokoColor.surface)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 30, height: 30)
                    .padding(.trailing, 16)
            }
            if isSelected {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(MokoColor.night, lineWidth: 3)
            }
            Text(title)
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
        }
    }
}

// MARK: - Daily goal

/// The daily goal step: how much Moko asks of the user each day.
struct OnboardingDailyGoalView: View {
    var options: [String] = ["One a day", "Three a week", "Whenever I feel like it", "Just exploring"]
    var onContinue: (String) -> Void = { _ in }

    // This remembers the chosen pace until the user continues.
    @State private var selected: String?

    var body: some View {
        VStack(spacing: 24) {
            Text("How often should Moko ask?")
                .font(MokoFont.headlineLG)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)

            Text("A small habit is easier to keep than a big one.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.85))
                .multilineTextAlignment(.center)

            Spacer(minLength: 12)

            VStack(spacing: 12) {
                ForEach(options, id: \.self) { option in
                    Button {
                        selected = option
                    } label: {
                        Text(option)
                            .font(MokoFont.bodyBold)
                            .foregroundStyle(MokoColor.night)
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                            .mokoSelectedCard(selected: selected == option)
                    }
                    .buttonStyle(.plain)
                }
            }

            MokoPrimaryButton(title: "Continue", isEnabled: selected != nil) {
                if let selected {
                    onContinue(selected)
                }
            }
        }
        .padding(24)
    }
}

// MARK: - Reminder warm-up

/// Explains voice reflections before asking iOS for microphone access.
struct OnboardingMicrophonePermissionView: View {
    var onContinue: () -> Void

    // This opens the app's Settings page when microphone access was denied.
    @Environment(\.openURL) private var openURL
    // This lets the screen refresh after someone returns from Settings.
    @Environment(\.scenePhase) private var scenePhase
    // This shares permission status and prompts only after the person taps Allow.
    @State private var settings = SettingsStore.shared
    // This prevents a second request while the system prompt is open.
    @State private var isRequestingPermission = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MokoMascot(mood: .curious, size: 176)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: settings.microphoneStatus == .granted ? "mic.fill" : "mic")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(MokoColor.sky)
                            .padding(12)
                            .background(MokoColor.surface, in: Circle())
                    }
                    .padding(.top, 28)
                    .accessibilityHidden(true)

                Text("Moko can listen when you choose")
                    .font(MokoFont.headlineLG)
                    .fontWeight(.bold)
                    .foregroundStyle(MokoColor.night)
                    .multilineTextAlignment(.center)

                Text("Record a voice reflection after a quest, or type instead. Moko only uses the microphone when you choose to record.")
                    .font(MokoFont.bodyMD)
                    .foregroundStyle(MokoColor.nightMuted)
                    .multilineTextAlignment(.center)

                if settings.microphoneStatus == .denied {
                    Text("Microphone access is off. You can turn it on in Settings, or continue without it.")
                        .font(.footnote)
                        .foregroundStyle(MokoColor.nightMuted)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(MokoColor.surface.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                MokoPrimaryButton(
                    title: primaryButtonTitle,
                    isEnabled: !isRequestingPermission,
                    action: primaryAction
                )

                Button("Not now", action: onContinue)
                    .font(MokoFont.bodyBold)
                    .foregroundStyle(MokoColor.night)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(MokoColor.surface)
        }
        .navigationTitle("Microphone")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        // Refresh permission state without prompting when this screen first appears.
        .task { await settings.refresh() }
        // Update the button after the person returns from iOS Settings.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await settings.refresh() }
            }
        }
    }

    private var primaryButtonTitle: String {
        switch settings.microphoneStatus {
        case .undetermined:
            "Allow microphone"
        case .denied:
            "Open Settings"
        default:
            "Continue"
        }
    }

    private func primaryAction() {
        switch settings.microphoneStatus {
        case .undetermined:
            Task { await requestMicrophonePermission() }
        case .denied:
            if let settingsURL = URL(string: "app-settings:") {
                openURL(settingsURL)
            }
        default:
            onContinue()
        }
    }

    @MainActor
    private func requestMicrophonePermission() async {
        guard !isRequestingPermission else { return }
        isRequestingPermission = true
        defer { isRequestingPermission = false }

        await settings.requestMicrophonePermission()
        if settings.microphoneStatus == .granted {
            onContinue()
        }
    }
}

/// The reminder warm-up: pick a time, choose to turn on the reminder, then the iOS alert.
struct OnboardingReminderWarmUpView: View {
    var onContinue: () -> Void = {}

    // This shares permission status and reminder scheduling with the Settings screen.
    @State private var settings = SettingsStore.shared
    // This starts with the example time shown in the reminder design.
    @State private var reminderTime = Calendar.current.date(from: DateComponents(hour: 19, minute: 30)) ?? .now
    // This shows a helpful message if iOS cannot show its permission prompt.
    @State private var permissionMessage: String?
    // This opens the time wheel only when the person asks to change the reminder.
    @State private var isTimePickerPresented = false
    // This prevents a second permission request while the first one is open.
    @State private var isRequestingPermission = false

    var body: some View {
        GeometryReader { geometry in
            let heroHeight = geometry.size.height * 0.45

            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    WaveBottom(amplitude: 18)
                        .fill(MokoColor.sky)

                    VStack(spacing: 0) {
                        Spacer(minLength: 0)

                        MokoMascot(mood: .wave, size: 164)
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: "bell.fill")
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(MokoColor.tangerine)
                                    .padding(12)
                                    .background(MokoColor.surface, in: Circle())
                            }
                            .padding(.bottom, 8)
                            .accessibilityLabel("Moko with a reminder bell")
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                }
                .frame(height: heroHeight)

                VStack(spacing: 16) {
                    VStack(spacing: 8) {
                        Text("Want a gentle nudge each day?")
                            .font(MokoFont.headlineLG)
                            .fontWeight(.bold)
                            .foregroundStyle(MokoColor.night)
                            .multilineTextAlignment(.center)

                        Text("One reminder, at a time you choose. Turn it off any time.")
                            .font(MokoFont.bodyMD)
                            .foregroundStyle(MokoColor.nightMuted)
                            .multilineTextAlignment(.center)
                    }

                    reminderTimeCard

                    if let permissionMessage {
                        Text(permissionMessage)
                            .font(MokoFont.bodyMD)
                            .foregroundStyle(MokoColor.error)
                            .multilineTextAlignment(.center)
                    }

                    Spacer(minLength: 8)

                    MokoPrimaryButton(title: "Turn on reminders", isEnabled: !isRequestingPermission) {
                        Task { await requestPermission() }
                    }

                    Button {
                        onContinue()
                    } label: {
                        Text("Not now")
                            .font(MokoFont.bodyBold)
                            .foregroundStyle(MokoColor.night)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, geometry.safeAreaInsets.bottom + 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(MokoColor.surface.ignoresSafeArea())
        .navigationTitle("Daily reminder")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
        // The time wheel stays out of the way until the user chooses Change.
        .sheet(isPresented: $isTimePickerPresented) {
            timePickerSheet
        }
        // Load the saved reminder time without asking for permission on its own.
        .task {
            await settings.refresh()
            reminderTime = Calendar.current.date(
                from: DateComponents(hour: settings.reminderHour, minute: settings.reminderMinute)
            ) ?? .now
        }
        .onChange(of: reminderTime) { _, newTime in
            let components = Calendar.current.dateComponents([.hour, .minute], from: newTime)
            guard let hour = components.hour, let minute = components.minute else { return }
            Task { await settings.setReminderTime(hour: hour, minute: minute) }
        }
    }

    private var reminderTimeCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar")
                .font(.title3.weight(.semibold))
                .foregroundStyle(MokoColor.sky)
                .frame(width: 40, height: 40)
                .background(MokoColor.surface, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("Reminder time")
                    .font(MokoFont.bodyMD)
                    .foregroundStyle(MokoColor.nightMuted)
                Text(reminderTime.formatted(date: .omitted, time: .shortened))
                    .font(MokoFont.bodyBold)
                    .foregroundStyle(MokoColor.night)
            }

            Spacer(minLength: 8)

            Button("Change") {
                isTimePickerPresented = true
            }
            .font(MokoFont.bodyBold)
            .foregroundStyle(MokoColor.night)
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var timePickerSheet: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // This wheel lets the person pick a time without crowding the screen.
                DatePicker("Reminder time", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .accessibilityLabel("Reminder time")

                MokoPrimaryButton(title: "Done") {
                    isTimePickerPresented = false
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MokoColor.surface)
            .navigationTitle("Reminder time")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    // The OS prompt appears only after an explicit tap, then schedules the saved time.
    @MainActor
    private func requestPermission() async {
        guard !isRequestingPermission else { return }
        isRequestingPermission = true
        defer { isRequestingPermission = false }

        permissionMessage = nil
        let components = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        if let hour = components.hour, let minute = components.minute {
            await settings.setReminderTime(hour: hour, minute: minute)
        }

        guard await settings.enableReminders() else {
            permissionMessage = settings.notificationMessage
                ?? "Reminders are off. You can turn them on in Settings."
            return
        }

        if settings.hasPendingReminder {
            onContinue()
        } else {
            permissionMessage = settings.notificationMessage
                ?? "The reminder could not be scheduled. Please try again."
        }
    }
}

// MARK: - Tone

/// The tone step: Gentle, Straight, Playful, with a sample line each.
struct OnboardingToneView: View {
    var options: [String] = ["Gentle", "Straight", "Playful"]
    var onContinue: (String) -> Void = { _ in }

    @State private var selected: String?

    var body: some View {
        VStack(spacing: 24) {
            Text("How should Moko talk?")
                .font(MokoFont.headlineLG)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)

            Text("Pick the voice you would like for your practice.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.85))
                .multilineTextAlignment(.center)

            Spacer(minLength: 12)

            VStack(spacing: 12) {
                ForEach(options, id: \.self) { option in
                    Button {
                        selected = selected == option ? nil : option
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(option)
                                .font(MokoFont.bodyBold)
                                .foregroundStyle(MokoColor.night)
                            Text(sample(for: option))
                                .font(MokoFont.bodyMD)
                                .foregroundStyle(MokoColor.night.opacity(0.7))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .mokoSelectedCard(selected: selected == option)
                    }
                    .buttonStyle(.plain)
                }
            }

            MokoPrimaryButton(title: "Continue") { onContinue(selected ?? "Gentle") }
        }
        .padding(24)
    }

    private func sample(for tone: String) -> String {
        switch tone {
        case "Gentle": return "That's okay. You showed up. That counts."
        case "Straight": return "You froze. Next time, try one sentence first."
        case "Playful": return "Plot twist: you were brave all along!"
        default: return ""
        }
    }
}

// MARK: - Safety check

/// The calm safety screen: are you seriously unwell right now?
struct OnboardingSafetyCheckView: View {
    var onContinue: (Bool) -> Void = { _ in }

    // This remembers whether the person wants urgent support.
    @State private var answer: Bool?

    var body: some View {
        VStack(spacing: 24) {
            Text("A quick check")
                .font(MokoFont.headlineLG)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)

            Text("Are you feeling seriously unwell right now?")
                .font(MokoFont.headlineLG)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)
                .multilineTextAlignment(.center)

            Spacer(minLength: 12)

            if answer == true {
                // Support card with a helpline placeholder, when things feel serious.
                VStack(alignment: .leading, spacing: 8) {
                    Text("Thank you for telling me.")
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                    Text("If you need urgent help, contact someone you trust or your local support service. Moko is not a medical service.")
                        .font(MokoFont.bodyMD)
                        .foregroundStyle(MokoColor.night.opacity(0.85))
                    Text("Local helpline: [add your local number]")
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                }
                .padding(20)
                .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }

            HStack(spacing: 12) {
                Button {
                    answer = true
                } label: {
                    Text("Yes")
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .mokoSelectedCard(selected: answer == true)
                }
                .buttonStyle(.plain)

                Button {
                    answer = false
                } label: {
                    Text("No")
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .mokoSelectedCard(selected: answer == false)
                }
                .buttonStyle(.plain)
            }

            MokoPrimaryButton(title: "Continue", isEnabled: answer != nil) {
                if let answer {
                    onContinue(answer)
                }
            }
        }
        .padding(24)
    }
}

// MARK: - Comfort check

/// The comfort check: one real situation, four options.
struct OnboardingComfortCheckView: View {
    var options: [String] = ["Talked it out", "Breathed", "Distracted myself", "Let it sit"]
    var onContinue: (String) -> Void = { _ in }

    @State private var selected: String?

    var body: some View {
        VStack(spacing: 24) {
            Text("One real moment")
                .font(MokoFont.headlineLG)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)

            Text("How did you comfort yourself today?")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.85))

            Spacer(minLength: 12)

            VStack(spacing: 12) {
                ForEach(options, id: \.self) { option in
                    Button {
                        selected = option
                    } label: {
                        Text(option)
                            .font(MokoFont.bodyBold)
                            .foregroundStyle(MokoColor.night)
                            .frame(maxWidth: .infinity)
                            .frame(height: 60)
                            .mokoSelectedCard(selected: selected == option)
                    }
                    .buttonStyle(.plain)
                }
            }

            MokoPrimaryButton(title: "Continue") { onContinue(selected ?? "") }
        }
        .padding(24)
    }
}

// MARK: - Screening result

/// The screening result: strengths and where to grow.
struct OnboardingScreeningResultView: View {
    var onContinue: () -> Void = {}
    var onRetry: () -> Void = {}

    // The answers are kept so this screen can still rebuild the summary if needed.
    private let answers: [Int: OnboardingAnswer]
    // The parent hands over the finished summary, so this screen never depends
    // on ViewState arriving in the same frame as the navigation push.
    private let providedResult: OnboardingReflectionResult?

    init(
        answers: [Int: OnboardingAnswer],
        result: OnboardingReflectionResult? = nil,
        onContinue: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {}
    ) {
        self.answers = answers
        self.providedResult = result
        self.onContinue = onContinue
        self.onRetry = onRetry
    }

    /// The supplied summary, else a fresh calculation from the answers.
    private var result: OnboardingReflectionResult? {
        if let providedResult { return providedResult }
        return try? OnboardingReflectionService.calculate(from: answers)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
             
                Text("Your strengths and areas to grow")
                    .font(MokoFont.headlineLG)
                    .foregroundStyle(MokoColor.night)
                    .multilineTextAlignment(.center)

                if let result {
                    categorySection(
                        "Strengths",
                        identifiers: result.strengthCategoryIDs,
                        tint: MokoColor.sky
                    )
                    categorySection(
                        "Areas to grow",
                        identifiers: result.developmentCategoryIDs,
                        tint: MokoColor.tangerine
                    )
                } else {
                    Text("We could not read all of your answers. Review them, or continue and you can update this later.")
                        .font(MokoFont.bodyMD)
                        .foregroundStyle(MokoColor.nightMuted)
                        .multilineTextAlignment(.center)

                    Button("Review answers", action: onRetry)
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.tangerine)
                        .buttonStyle(.plain)
                }
            }
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) {
            // Continue is always available. A scoring problem must never trap
            // someone on this screen.
            MokoPrimaryButton(title: "Continue", action: onContinue)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(MokoColor.surface)
        }
        .background(MokoColor.surface.ignoresSafeArea())
    }

    private func categorySection(
        _ title: String,
        identifiers: [String],
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)

            if identifiers.isEmpty {
                Text(title == "Strengths"
                     ? "Your answers did not point to a specific strength category yet."
                     : "Your answers did not point to a specific growth category yet.")
                    .font(MokoFont.bodyMD)
                    .foregroundStyle(MokoColor.nightMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                ForEach(identifiers, id: \.self) { identifier in
                    // Unknown ids still show a readable row instead of a blank gap.
                    let item = ReflectionItem.item(for: identifier)
                    HStack(spacing: 12) {
                        Image(systemName: item?.icon ?? "sparkles")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(MokoColor.night)
                            .frame(width: 38, height: 38)
                            .background(tint, in: Circle())

                        Text(item?.title ?? identifier.replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(MokoFont.bodyMD)
                            .foregroundStyle(MokoColor.night)

                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
    }
}

// MARK: - How Moko works

/// The three rows that explain the app.
struct OnboardingHowItWorksView: View {
    var onContinue: () -> Void = {}

    private let rows: [(icon: String, title: String, text: String)] = [
        ("sparkle.magnifyingglass", "Small daily quests", "One real step a day"),
        ("bubble.left.and.bubble.right.fill", "Talk it through with me", "A short debrief after each quest"),
        ("sparkles", "Watch it add up", "XP, streaks and costumes")
    ]

    var body: some View {
        GeometryReader { geometry in
            let heroHeight = geometry.size.height * 0.4

            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    WaveBottom(amplitude: 18)
                        .fill(MokoColor.sky)

                    VStack(spacing: 0) {
                        Spacer(minLength: 0)

                        MokoMascot(mood: .cheer, size: 156)
                            .padding(.bottom, 8)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                }
                .frame(height: heroHeight)

                VStack(alignment: .leading, spacing: 20) {
                    Text("Here's how Moko works.")
                        .font(MokoFont.headlineLG)
                        .fontWeight(.bold)
                        .foregroundStyle(MokoColor.night)
                        .multilineTextAlignment(.leading)

                    VStack(spacing: 16) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                            HStack(spacing: 14) {
                                Image(systemName: row.icon)
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(MokoColor.night)
                                    .frame(width: 44, height: 44)
                                    .background(MokoColor.sunshine, in: Circle())

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(row.title)
                                        .font(MokoFont.bodyBold)
                                        .foregroundStyle(MokoColor.night)
                                    Text(row.text)
                                        .font(MokoFont.bodyMD)
                                        .foregroundStyle(MokoColor.nightMuted)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Spacer(minLength: 8)

                    MokoPrimaryButton(title: "Continue") {
                        onContinue()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(MokoColor.surface.ignoresSafeArea())
        .navigationTitle("How Moko works")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}

// MARK: - Social proof

/// One placeholder quote card.
struct OnboardingSocialProofView: View {
    var onContinue: () -> Void = {}

    var body: some View {
        VStack(spacing: 24) {
            Text("Kind words")
                .font(MokoFont.headlineLG)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)

            // One quote card, the placeholder.
            Text("“Add a real community quote here.”")
                .font(MokoFont.headlineLG)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .padding(24)
                .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))

            MokoPrimaryButton(title: "Next") { onContinue() }
        }
        .padding(24)
    }
}

// MARK: - Save progress

/// The account step: Apple, Google or email.
struct OnboardingSavePlanView: View {
    var onAuthenticated: (String) -> Void = { _ in }
    var onSignUpWithEmail: () -> Void = {}
    var onLogIn: () -> Void = {}

    // This stops another provider sign-in while one is already running.
    @State private var isAuthenticating = false
    // This shows provider errors without advancing past account creation.
    @State private var errorMessage: String?

    private let auth = AuthService()
    private let googleAuth = GoogleAuthService()

    var body: some View {
        GeometryReader { geometry in
            let heroHeight = geometry.size.height * 0.4

            VStack(spacing: 0) {
                ZStack(alignment: .top) {
                    MokoColor.sky
                        .ignoresSafeArea(edges: .top)

                    VStack(spacing: 0) {
                        Spacer(minLength: 0)

                        MokoMascot(mood: .cheer, size: 192)
                            // The key gives the picture the same cue as Stitch's save-plan screen.
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "key.fill")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(MokoColor.night)
                                    .frame(width: 44, height: 44)
                                    .background(MokoColor.sunshine, in: Circle())
                                    .overlay {
                                        Circle().strokeBorder(MokoColor.night, lineWidth: 2)
                                    }
                                    .rotationEffect(.degrees(12))
                                    .offset(x: -8, y: -24)
                            }
                            .padding(.bottom, -20)
                            .accessibilityLabel("Moko waving with a key")
                    }
                    .frame(height: heroHeight)
                }
                .frame(height: heroHeight)
                // This wave joins the blue hero to the white form.
                .overlay(alignment: .bottom) {
                    MokoWaveBand(color: MokoColor.sky, height: 56)
                        .frame(height: 56)
                }

                VStack(spacing: 0) {
                    VStack(spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text("Keep your ")
                                .font(MokoFont.headlineMD)
                                .foregroundStyle(MokoColor.night)
                            MokoHandwrittenRevealText(text: "progress", size: 34, color: MokoColor.tangerineEdge)
                        }
                        .accessibilityElement(children: .combine)

                        Text("Create an account to keep your progress.")
                            .font(.custom("DM Sans", size: 14))
                            .foregroundStyle(MokoColor.night.opacity(0.7))
                            .multilineTextAlignment(.center)
                    }
                    .multilineTextAlignment(.center)

                    Spacer(minLength: 16)

                    VStack(spacing: 8) {
                        appleButton
                        googleButton
                        orRow
                        emailButton
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.custom("DM Sans", size: 14))
                                .foregroundStyle(MokoColor.error)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.center)
                        }
                    }

                    Spacer(minLength: 12)

                    Button(action: onLogIn) {
                        HStack(spacing: 4) {
                            Text("Already have an account?")
                                .foregroundStyle(MokoColor.night.opacity(0.7))
                            Text("Log in")
                                .fontWeight(.bold)
                                .foregroundStyle(MokoColor.night)
                        }
                        .font(.custom("DM Sans", size: 14))
                        .frame(minHeight: 32)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(MokoColor.surface)
            }
            .background(MokoColor.surface.ignoresSafeArea())
        }
    }

    private var appleButton: some View {
        MokoAppleSignInButton(
            onStarted: {
                isAuthenticating = true
                errorMessage = nil
            },
            onAuthenticated: { email in
                isAuthenticating = false
                onAuthenticated(email)
            },
            onFailure: { message in
                isAuthenticating = false
                errorMessage = message
            },
            onCancelled: {
                isAuthenticating = false
            }
        )
        .disabled(isAuthenticating)
    }

    private var googleButton: some View {
        Button {
            Task { await signInWithGoogle() }
        } label: {
            HStack(spacing: 0) {
                Image("google_logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                Text("Continue with Google")
                    .font(.custom("DM Sans", size: 16).weight(.bold))
                    .foregroundStyle(MokoColor.night)
                    .frame(maxWidth: .infinity)
                Color.clear
                    .frame(width: 20, height: 20)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(MokoColor.surface, in: Capsule())
            .overlay {
                Capsule().strokeBorder(MokoColor.night, lineWidth: 2)
            }
        }
        .buttonStyle(MokoPressStyle())
        .disabled(isAuthenticating)
    }

    private var orRow: some View {
        HStack(spacing: 16) {
            Rectangle()
                .fill(MokoColor.skyTint)
                .frame(height: 1)
            Text("or")
                .font(.custom("DM Sans", size: 12).weight(.medium))
                .foregroundStyle(MokoColor.night.opacity(0.7))
            Rectangle()
                .fill(MokoColor.skyTint)
                .frame(height: 1)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var emailButton: some View {
        Button(action: onSignUpWithEmail) {
            Text("Sign up with email")
                .font(.custom("DM Sans", size: 16).weight(.bold))
                .foregroundStyle(MokoColor.night)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(MokoColor.skyTint, in: Capsule())
        }
        .buttonStyle(MokoPressStyle())
        .disabled(isAuthenticating)
    }

    @MainActor
    private func signInWithGoogle() async {
        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        do {
            try await googleAuth.signIn()
            let user = try await auth.getCurrentUser()
            onAuthenticated(user.email ?? "")
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// The back button and progress bar shared by the account screens.
struct OnboardingProgressHeader: View {
    let progress: CGFloat
    let buttonFill: Color
    let trackFill: Color
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Button(action: onBack) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 40, height: 40)
                    .background(buttonFill, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Go back")

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(trackFill)
                    Capsule()
                        .fill(MokoColor.tangerine)
                        .frame(width: geometry.size.width * progress)
                }
            }
            .frame(height: 8)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Onboarding progress")
            .accessibilityValue("\(Int(progress * 100)) percent")
        }
    }
}

// MARK: - Email sign-up

/// The email sign-up form, with an error state.
struct OnboardingEmailSignUpView: View {
    var onContinue: (String) -> Void = { _ in }

    // This is the email that will own the new account.
    @State private var email = ""
    // The password stays hidden until the eye button is tapped.
    @State private var password = ""
    // This remembers whether the password is visible.
    @State private var isPasswordVisible = false
    // This stops duplicate account requests while Supabase responds.
    @State private var isCreatingAccount = false
    // This waits for the email link when Supabase does not create a session yet.
    @State private var isAwaitingEmailConfirmation = false
    // This tells the user when a field or account request needs fixing.
    @State private var errorMessage: String?
    // This stops a second Apple or Google sign-in while one is running.
    @State private var isAuthenticating = false

    private let googleAuth = GoogleAuthService()

    @MainActor
    private func signInWithGoogle() async {
        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        do {
            try await googleAuth.signIn()
            let user = try await AuthService().getCurrentUser()
            onContinue(user.email ?? "User")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Create your account")
                        .font(.custom("Fredoka", size: 30).weight(.bold))
                        .foregroundStyle(MokoColor.night)

                    VStack(spacing: 10) {
                        MokoAppleSignInButton(
                            onStarted: {
                                isAuthenticating = true
                                errorMessage = nil
                            },
                            onAuthenticated: { email in
                                isAuthenticating = false
                                onContinue(email)
                            },
                            onFailure: { message in
                                isAuthenticating = false
                                errorMessage = message
                            },
                            onCancelled: { isAuthenticating = false }
                        )
                        .disabled(isAuthenticating)

                        Button {
                            Task { await signInWithGoogle() }
                        } label: {
                            HStack(spacing: 0) {
                                Image("google_logo")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 20, height: 20)
                                Text("Continue with Google")
                                    .font(.custom("DM Sans", size: 16).weight(.bold))
                                    .foregroundStyle(MokoColor.night)
                                    .frame(maxWidth: .infinity)
                                Color.clear
                                    .frame(width: 20, height: 20)
                            }
                            .padding(.horizontal, 24)
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(MokoColor.skyTint, in: Capsule())
                        }
                        .buttonStyle(MokoPressStyle())
                        .disabled(isAuthenticating)

                        HStack(spacing: 16) {
                            Rectangle()
                                .fill(MokoColor.skyTint)
                                .frame(height: 1)
                            Text("or sign up with email")
                                .font(.custom("DM Sans", size: 12).weight(.medium))
                                .foregroundStyle(MokoColor.night.opacity(0.7))
                            Rectangle()
                                .fill(MokoColor.skyTint)
                                .frame(height: 1)
                        }
                        .padding(.top, 4)
                        .accessibilityElement(children: .combine)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Email")
                            .font(.custom("DM Sans", size: 14).weight(.medium))
                            .foregroundStyle(MokoColor.night)
                            .padding(.horizontal, 4)

                        TextField(
                            "you@example.com",
                            text: $email,
                            prompt: Text("you@example.com").foregroundStyle(MokoColor.night.opacity(0.5))
                        )
                        .font(MokoFont.bodyMD)
                        .foregroundStyle(MokoColor.night)
                        .padding(.horizontal, 20)
                        .frame(height: 56)
                        .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Password")
                            .font(.custom("DM Sans", size: 14).weight(.medium))
                            .foregroundStyle(MokoColor.night)
                            .padding(.horizontal, 4)

                        HStack(spacing: 8) {
                            Group {
                                if isPasswordVisible {
                                    TextField("Create a password", text: $password)
                                } else {
                                    SecureField("Create a password", text: $password)
                                }
                            }
                            .font(MokoFont.bodyMD)
                            .foregroundStyle(MokoColor.night)
                            .textContentType(isAwaitingEmailConfirmation ? .password : .newPassword)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()

                            Button {
                                isPasswordVisible.toggle()
                            } label: {
                                Image(systemName: isPasswordVisible ? "eye" : "eye.slash")
                                    .font(.system(size: 18))
                                    .foregroundStyle(MokoColor.night.opacity(0.7))
                                    .frame(width: 40, height: 40)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(isPasswordVisible ? "Hide password" : "Show password")
                        }
                        .padding(.leading, 20)
                        .padding(.trailing, 8)
                        .frame(height: 56)
                        .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                        Text("At least 8 characters")
                            .font(.custom("DM Sans", size: 14))
                            .foregroundStyle(MokoColor.night.opacity(0.7))
                            .padding(.horizontal, 4)
                    }

                    if isAwaitingEmailConfirmation {
                        Text("Check your inbox for the confirmation link, then return here to finish signing in.")
                            .font(MokoFont.bodyMD)
                            .foregroundStyle(MokoColor.nightMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.custom("DM Sans", size: 14))
                            .foregroundStyle(MokoColor.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 0)

                MokoPrimaryButton(
                    title: isAwaitingEmailConfirmation ? "I've confirmed my email" : "Create account",
                    isEnabled: !isCreatingAccount
                ) {
                    Task { await submitAccount() }
                }
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(MokoColor.surface.ignoresSafeArea())
        .navigationTitle("Create account")
        .navigationBarTitleDisplayMode(.inline)
        // Keep the system Back button instead of drawing another in-page control.
        .toolbar(.visible, for: .navigationBar)
    }

    @MainActor
    private func submitAccount() async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedEmail.contains("@") else {
            errorMessage = "Please enter a valid email address."
            return
        }
        guard password.count >= 8 else {
            errorMessage = "Your password must be at least 8 characters."
            return
        }

        isCreatingAccount = true
        errorMessage = nil
        defer { isCreatingAccount = false }

        do {
            if isAwaitingEmailConfirmation {
                try await AuthService().signIn(email: trimmedEmail, password: password)
                let user = try await AuthService().getCurrentUser()
                onContinue(user.email ?? trimmedEmail)
            } else if let user = try await AuthService().signUp(email: trimmedEmail, password: password) {
                onContinue(user.email ?? trimmedEmail)
            } else {
                isAwaitingEmailConfirmation = true
                errorMessage = nil
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - First quest

/// The first quest, then the continue into the app.
struct OnboardingFirstQuestView: View {
    var questTitle: String = "Send the first message"
    var onContinue: () -> Void = {}

    var body: some View {
        VStack(spacing: 24) {
            Text("Your first quest")
                .font(MokoFont.headlineLG)
                .fontWeight(.bold)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)

            MokoMascot(mood: .wave, size: 150)
                .frame(maxWidth: .infinity)

            Text(questTitle)
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)
                .multilineTextAlignment(.center)
                .padding(20)
                .mokoFlatCard()

            MokoPrimaryButton(title: "Start my first quest") { onContinue() }
        }
        .padding(24)
    }
}


// MARK: - OnboardingFlowView
// ==========================================================================


struct OnboardingFlowView: View {
    var questions: [OnboardingCardQuestion]
    var totalSteps: Int
    /// Called after the last card is answered. Keys are `OnboardingCardQuestion.id`.
    var onFinish: ([Int: OnboardingAnswer]) -> Void
    /// Called when the user taps Back on the very first card.
    /// The parent decides where to navigate (e.g. back to the Welcome screen).
    var onBack: () -> Void
    /// Called after every answer, so the parent always has the latest map.
    var onProgress: ([Int: OnboardingAnswer]) -> Void

    init(
        questions: [OnboardingCardQuestion] = OnboardingCardQuestion.all,
        totalSteps: Int = OnboardingCardQuestion.totalSteps,
        onFinish: @escaping ([Int: OnboardingAnswer]) -> Void = { _ in },
        onBack: @escaping () -> Void = {},
        onProgress: @escaping ([Int: OnboardingAnswer]) -> Void = { _ in }
    ) {
        self.questions = questions
        self.totalSteps = totalSteps
        self.onFinish = onFinish
        self.onBack = onBack
        self.onProgress = onProgress
    }

    /// Which card is on screen right now.
    @State private var index = 0
    /// Drives the question count while the card swaps.
    @State private var step = 0
    /// Answers so far, keyed by question id.
    @State private var answers: [Int: OnboardingAnswer] = [:]
    /// How far the card is dragged sideways (negative = left).
    @State private var dragX: CGFloat = 0
    @State private var cardScale: CGFloat = 1
    @State private var cardOpacity: Double = 1
    /// True while a card is flying in/out, so extra taps and drags are ignored.
    @State private var isBusy = false
    /// Increase by 1 to play a light haptic (see `.sensoryFeedback` below).
    @State private var hapticTick = 0
    /// Screen width, saved so the toolbar Back button (outside GeometryReader) can use it.
    @State private var screenWidth: CGFloat = 430

    /// How far (in points) a drag must travel to count as an answer.
    private let swipeThreshold: CGFloat = 110
    private let exitDuration = 0.22

    var body: some View {
        // GeometryReader gives us the screen width so cards can fly fully off-screen.
        GeometryReader { geo in
            VStack(spacing: 0) {
                header

                card(width: geo.size.width)
                    .padding(.horizontal, 26)
                    .padding(.top, 18)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // `initial: true` also runs this once on first show, so we get the starting width too.
            .onChange(of: geo.size.width, initial: true) { _, newWidth in
                screenWidth = newWidth
            }
        }
        // Flat lavender canvas from the Stitch screen.
        .background(MokoColor.skyTint.ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light), trigger: hapticTick)
        // Replace the system Back button with our own, so Back steps through cards first.
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    goBack(width: screenWidth)
                } label: {
                    Image(systemName: "chevron.left")
                        .fontWeight(.semibold)
                }
                .tint(MokoColor.sky)
                .accessibilityLabel("Back")
            }
        }
    }

    // MARK: - Static header

    /// Bright colour shared by the question count and its card.
    private var questionColor: Color { questions[index].brightColor }

    private var header: some View {
        HStack(spacing: 10) {
            Spacer()

            // Right pill: "QUESTION 3 OF 8".
            Text("QUESTION \(step + 1) OF \(totalSteps)")
                .font(.system(size: 11, weight: .heavy))
                .tracking(0.6)
                .foregroundStyle(MokoColor.night)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(questionColor, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(MokoColor.night, lineWidth: 1.5)
                }
        }
        .padding(.horizontal, 26)
        .padding(.top, 6)
        // VoiceOver reads one clear sentence instead of separate words.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Question \(step + 1) of \(totalSteps)")
    }

    // MARK: - Swipeable card

    private func card(width: CGFloat) -> some View {
        SwipeQuestionCard(question: questions[index],
                          // -1...1: how close the drag is to counting as No / Yes.
                          swipeProgress: max(-1, min(1, dragX / (swipeThreshold * 1.5))),
                          onNo: { commit(.no, width: width) },
                          onYes: { commit(.yes, width: width) })
            // Tilt up to 20° while dragging, pivoting at the bottom like a real card.
            .rotationEffect(.degrees(Double(max(-20, min(20, dragX / 18)))), anchor: .bottom)
            // Offset sideways as the user drags the card.
            .offset(x: dragX)
            .scaleEffect(cardScale)
            .opacity(cardOpacity)
            // `simultaneous` so the NO / YES buttons inside still get their taps.
            .simultaneousGesture(dragGesture(width: width))
            .accessibilityAction(named: "Answer yes") { commit(.yes, width: width) }
            .accessibilityAction(named: "Answer no") { commit(.no, width: width) }
    }

    private func dragGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !isBusy else { return }
                dragX = value.translation.width
            }
            .onEnded { value in
                guard !isBusy else { return }
                let travelled = value.translation.width
                // Where the finger *would* end up if it kept moving — catches quick flicks.
                let flick = value.predictedEndTranslation.width
                if abs(travelled) > swipeThreshold {
                    commit(travelled > 0 ? .yes : .no, width: width)
                } else if abs(flick) > swipeThreshold * 2.5 {
                    commit(flick > 0 ? .yes : .no, width: width)
                } else {
                    // Not far enough: spring back to the middle.
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { dragX = 0 }
                }
            }
    }

    // MARK: - Navigation

    /// Saves the answer, flies the card off, then brings in the next one
    /// (or calls `onFinish` after the last card).
    private func commit(_ answer: OnboardingAnswer, width: CGFloat) {
        guard !isBusy else { return }
        isBusy = true
        hapticTick += 1

        // Keep an explicit finished copy so the last swipe cannot be lost during redraw.
        var completedAnswers = answers
        completedAnswers[questions[index].id] = answer
        answers = completedAnswers
        onProgress(completedAnswers)
        let direction: CGFloat = answer == .yes ? 1 : -1

        // 1. Fly the card off screen in the swipe direction.
        withAnimation(.easeOut(duration: exitDuration)) { dragX = direction * width * 1.2 }

        // `Task` lets us wait between steps without freezing the screen.
        Task {
            try? await Task.sleep(for: .seconds(exitDuration))

            guard index + 1 < questions.count else {
                onFinish(completedAnswers)
                // If this view stays on screen (e.g. it was pushed), quietly bring the last card back.
                try? await Task.sleep(for: .milliseconds(600))
                withoutAnimation { dragX = 0 }
                isBusy = false
                return
            }

            // 2. Swap to the next card while it's hidden and slightly smaller…
            withoutAnimation {
                index += 1
                dragX = 0
                cardScale = 0.92
                cardOpacity = 0
            }
            withAnimation(.easeInOut(duration: 0.25)) { step = index }

            // 3. …then spring it in. The tiny pause lets SwiftUI draw the hidden state first.
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                cardScale = 1
                cardOpacity = 1
            }
            isBusy = false
        }
    }

    /// Goes back one card, or leaves the screen if we're on the first card.
    private func goBack(width: CGFloat) {
        guard !isBusy else { return }
        // On the first card, ask the parent to handle navigation instead of dismissing.
        guard index > 0 else { onBack(); return }
        isBusy = true
        hapticTick += 1

        // 1. Current card shrinks away.
        withAnimation(.easeOut(duration: 0.15)) {
            cardScale = 0.92
            cardOpacity = 0
        }

        Task {
            try? await Task.sleep(for: .milliseconds(150))

            // 2. Previous card waits off-screen on the side it was swiped to…
            let previous = questions[index - 1]
            let side: CGFloat = answers[previous.id] == .no ? -1 : 1
            withoutAnimation {
                index -= 1
                dragX = side * width * 1.2
                cardScale = 1
                cardOpacity = 1
            }
            withAnimation(.easeInOut(duration: 0.25)) { step = index }

            // 3. …then slides back in.
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { dragX = 0 }
            try? await Task.sleep(for: .milliseconds(400))
            isBusy = false
        }
    }

    /// Changes state instantly, with no animation, even if an animation is already running.
    private func withoutAnimation(_ body: () -> Void) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction, body)
    }
}

#Preview {
    NavigationStack { OnboardingFlowView() }
}

// ==========================================================================
// MARK: - OnboardingQuestions
// ==========================================================================


/// The umser's answer to one card.
enum OnboardingAnswer: Equatable {
    case yes   // swipe right
    case no    // swipe left
}

/// One swipe card: the question, its illustration and two answer choices.
struct OnboardingCardQuestion: Identifiable, Equatable {
    /// Stable number (1...8). Answers are stored by this id, so don't renumber.
    let id: Int
    let text: String
    /// Name of the illustration in the asset catalog.
    let imageName: String
    /// Height of the illustration inside the card.
    var imageHeight: CGFloat = 220

    var brightColor: Color {
        switch id {
        case 1, 6: MokoColor.sunshine
        case 2, 5: MokoColor.sky
        case 3, 7: FamiliarPalette.lavender
        case 4, 8: MokoColor.tangerine
        default: FamiliarPalette.green
        }
    }
}

extension OnboardingCardQuestion {
    /// The question counter always displays this many questions.
    static let totalSteps = 8

    /// One entry = one screen, in order.
    static let all: [OnboardingCardQuestion] = [
        .init(id: 1,
              text: "Is there something you’ve wanted to tell a close friend or family member, but haven’t said yet?",
              imageName: "mascot_scene_q1"),
        .init(id: 2,
              text: "When something’s bothering you, do you usually keep it to yourself even around people you trust?",
              imageName: "mascot_scene_q2"),
        .init(id: 3,
              text: "In a group setting, do you usually wait for others to speak first before sharing your own opinion?",
              imageName: "mascot_scene_q3"),
        .init(id: 4,
              text: "Have you skipped joining something (a club, an event, a group chat) because you weren’t sure you’d fit in?",
              imageName: "mascot_scene_q4"),
        .init(id: 5,
              text: "Within your existing friend group, is there something honest you’ve avoided saying to avoid an awkward moment?",
              imageName: "mascot_scene_q5"),
        .init(id: 6,
              text: "Do you find it hard to say no to family, even when something doesn’t work for you?",
              imageName: "mascot_scene_q6"),
        .init(id: 7,
              text: "Do you replay conversations afterward, wondering if you said the wrong thing?",
              imageName: "mascot_scene_q7"),
        .init(id: 8,
              text: "When there’s tension at home, do you tend to stay quiet rather than say how you feel?",
              imageName: "mascot_scene_q8"),
    ]
}

// ==========================================================================
// MARK: - ReflectionView
// ==========================================================================


// MARK: - Content

/// One expandable row (a strength or an area to grow).
struct ReflectionItem: Identifiable, Equatable {
    /// Unique category identifier.
    let id: String
    let title: String
    /// SF Symbol name.
    let icon: String
    let detail: String
    var tint: Color = RColor.green
}

extension ReflectionItem {
    /// All 16 predefined categories from the deterministic onboarding assessment.
    static let allDefined: [String: ReflectionItem] = [
        // Q1: Self-expression
        "unexpressed_thoughts": .init(
            id: "unexpressed_thoughts",
            title: "Unexpressed Thoughts",
            icon: "bubble.left.and.exclamationmark.bubble.right",
            detail: "You often hold back thoughts you wish you had shared with close friends or family, waiting for the right moment that never comes.",
            tint: RColor.brown
        ),
        "honest_expression": .init(
            id: "honest_expression",
            title: "Honest Expression",
            icon: "bubble.left.fill",
            detail: "You speak openly with the people close to you, sharing what is on your mind rather than letting thoughts linger unsaid.",
            tint: RColor.green
        ),

        // Q2: Emotional openness
        "emotional_guardedness": .init(
            id: "emotional_guardedness",
            title: "Emotional Guardedness",
            icon: "lock.shield",
            detail: "When something is bothering you, you tend to keep it contained inside even around those you trust most.",
            tint: RColor.brown
        ),
        "trusted_vulnerability": .init(
            id: "trusted_vulnerability",
            title: "Trusted Vulnerability",
            icon: "heart.fill",
            detail: "You feel secure opening up to people you trust when going through a difficult moment, inviting genuine support.",
            tint: RColor.green
        ),

        // Q3: Group participation
        "hesitant_participation": .init(
            id: "hesitant_participation",
            title: "Hesitant Participation",
            icon: "pause.circle",
            detail: "In group discussions, you tend to hold back and wait for others to speak first before offering your own thoughts.",
            tint: RColor.brown
        ),
        "thoughtful_presence": .init(
            id: "thoughtful_presence",
            title: "Thoughtful Presence",
            icon: "ear",
            detail: "You listen deeply and absorb before reacting, cultivating a grounded atmosphere that eases social friction.",
            tint: RColor.green
        ),

        // Q4: Social initiative
        "social_hesitation": .init(
            id: "social_hesitation",
            title: "Social Hesitation",
            icon: "person.crop.circle.badge.questionmark",
            detail: "You sometimes skip joining groups or social events out of fear of not fitting in, missing chances to connect.",
            tint: RColor.brown
        ),
        "social_initiative": .init(
            id: "social_initiative",
            title: "Social Initiative",
            icon: "person.2.fill",
            detail: "You take bold steps to join new groups and communities, welcoming unfamiliar spaces with curiosity and confidence.",
            tint: RColor.green
        ),

        // Q5: Friendship honesty
        "conflict_avoidance": .init(
            id: "conflict_avoidance",
            title: "Conflict Avoidance",
            icon: "hand.raised.slash",
            detail: "Within your friend circle, you avoid speaking hard truths to sidestep awkwardness, sometimes leaving underlying issues unaddressed.",
            tint: RColor.brown
        ),
        "deep_loyalty": .init(
            id: "deep_loyalty",
            title: "Deep Loyalty",
            icon: "heart",
            detail: "In trusted circles, you show up with candid honesty, consistency, and steadfast emotional safety.",
            tint: RColor.green
        ),

        // Q6: Personal boundaries
        "boundary_softening": .init(
            id: "boundary_softening",
            title: "Boundary Softening",
            icon: "shield.slash",
            detail: "You often soften or delay a firm “no” to keep things comfortable, even when something does not work for you.",
            tint: RColor.brown
        ),
        "boundary_awareness": .init(
            id: "boundary_awareness",
            title: "Boundary Awareness",
            icon: "shield.checkmark",
            detail: "You hold healthy boundaries with clarity and respect, knowing that saying no when necessary preserves genuine relationships.",
            tint: RColor.green
        ),

        // Q7: Conversation confidence
        "post_chat_overthinking": .init(
            id: "post_chat_overthinking",
            title: "Post-Chat Overthinking",
            icon: "arrow.triangle.2.circlepath",
            detail: "After a conversation you tend to replay what was said and wonder if you got it right, which can linger long after the moment has passed.",
            tint: RColor.brown
        ),
        "present_moment_confidence": .init(
            id: "present_moment_confidence",
            title: "Present-Moment Confidence",
            icon: "sparkles",
            detail: "You trust how you showed up in conversations, moving forward freely without replaying moments or second-guessing yourself.",
            tint: RColor.green
        ),

        // Q8: Family communication
        "emotional_suppression": .init(
            id: "emotional_suppression",
            title: "Emotional Suppression",
            icon: "speaker.slash",
            detail: "When there is tension at home, you tend to stay silent rather than express how you feel, carrying the stress quietly.",
            tint: RColor.brown
        ),
        "calm_self_expression": .init(
            id: "calm_self_expression",
            title: "Calm Self-Expression",
            icon: "waveform",
            detail: "When tensions rise, you communicate with grounded composure, speaking your truth while keeping the environment calm.",
            tint: RColor.green
        )
    ]

    /// Resolves a category ID with backward-compatible aliases for legacy identifiers.
    static func item(for id: String) -> ReflectionItem? {
        if let found = allDefined[id] {
            return found
        }
        // Aliases for legacy identifiers
        switch id {
        case "presence": return allDefined["thoughtful_presence"]
        case "loyalty": return allDefined["deep_loyalty"]
        case "hesitation": return allDefined["hesitant_participation"]
        case "overthinking": return allDefined["post_chat_overthinking"]
        case "boundary": return allDefined["boundary_softening"]
        default: return nil
        }
    }

}

// MARK: - Screen

struct ReflectionView: View {
    /// The name saved during onboarding; used when no name is passed in.
    @AppStorage("userName") private var storedUserName: String = ""

    var userName: String?
    /// Called when the user taps "Overview".
    var onOverview: () -> Void

    init(
        userName: String? = nil,
        onOverview: @escaping () -> Void = {}
    ) {
        self.userName = userName
        self.onOverview = onOverview
    }

    /// Passed-in name first, then the saved one, else "" (title drops the name).
    private var displayName: String {
        let candidates = [userName ?? "", storedUserName]
        return candidates
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
    }

    /// IDs of the rows that are open. Starts completely empty so ALL categories are closed by default.
    @State private var expanded: Set<String> = []

    /// Saved deterministic assessment result from onboarding.
    private var savedResult: OnboardingReflectionResult? {
        OnboardingReflectionService.loadResult()
    }

    /// Strengths directly selected by the saved answers.
    private var strengths: [ReflectionItem] {
        savedResult?.strengthCategoryIDs.compactMap { ReflectionItem.item(for: $0) } ?? []
    }

    /// Growth areas directly selected by the saved answers.
    private var areasToGrow: [ReflectionItem] {
        savedResult?.developmentCategoryIDs.compactMap { ReflectionItem.item(for: $0) } ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Screen Title (aligned with Strengths and Areas to Grow headings)
                Text(displayName.isEmpty ? "This is you" : "This is you, \(displayName)")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(MokoColor.night)
                    .padding(.top, 28)

                // Strengths Section (gap reduced from 53 to 20 for tight, clean spacing)
                sectionHeading("Strengths")
                    .padding(.top, 20)

                VStack(alignment: .leading, spacing: 18) {
                    if strengths.isEmpty {
                        Text("Your answers did not point to a specific strength category yet.")
                            .font(.body)
                            .foregroundStyle(RColor.text)
                    } else {
                        ForEach(strengths) { item in row(item, isStrength: true) }
                    }
                }
                .padding(.top, 16)

                // Areas to Grow Section (standardized label, well-spaced)
                sectionHeading("Areas to Grow")
                    .padding(.top, 32)

                VStack(alignment: .leading, spacing: 18) {
                    if areasToGrow.isEmpty {
                        Text("Your answers did not point to a specific growth category yet.")
                            .font(.body)
                            .foregroundStyle(RColor.text)
                    } else {
                        ForEach(areasToGrow) { item in row(item, isStrength: false) }
                    }
                }
                .padding(.top, 16)
            }
            .padding(.leading, 37)
            .padding(.trailing, 45)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(MokoBackdrop())
        // Pins the button to the bottom; the scroll content stops above it instead of under it.
        // Transparent background so the full gradient-themed backdrop flows through continuously.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PillButton(title: "Overview", action: onOverview)
                .padding(.horizontal, 36)
                .padding(.top, 12)
                .padding(.bottom, 34)
        }
    }

    private func sectionHeading(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 22, weight: .medium))
            .tracking(-0.4)
            .foregroundStyle(RColor.text)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Expandable row

    private func row(_ item: ReflectionItem, isStrength: Bool) -> some View {
        let isOpen = expanded.contains(item.id)

        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.28)) { toggle(item.id) }
            } label: {
                HStack(spacing: 15) {
                    ZStack {
                        Circle().fill(MokoColor.surface)
                        Image(systemName: item.icon)
                            .font(.system(size: 14, weight: .medium))
                            // Strengths SF symbols are always green; areas to grow (weaknesses) are always brown.
                            .foregroundStyle(isStrength ? RColor.green : RColor.brown)
                    }
                    .frame(width: 28, height: 28)

                    Text(item.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(RColor.text)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 8)

                    // Points down when closed, rotates to point up when open.
                    Image(systemName: "chevron.down")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(RColor.chevron)
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                // Makes the empty space in the row tappable too.
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")

            if isOpen {
                Text(item.detail)
                    .font(.system(size: 16))
                    .lineSpacing(3.5)
                    .foregroundStyle(RColor.body)
                    // Let the text wrap onto as many lines as it needs.
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 43)               // lines up with the title text
                    .transition(.opacity)
            }
        }
    }

    /// Opens the row if closed, closes it if open.
    private func toggle(_ id: String) {
        if expanded.contains(id) {
            expanded.remove(id)
        } else {
            expanded.insert(id)
        }
    }
}

#Preview {
    ReflectionView(userName: "Aditi")
}

// ==========================================================================
// MARK: - SwipeQuestionCard
// ==========================================================================


struct SwipeQuestionCard: View {
    let question: OnboardingCardQuestion
    /// -1 (dragged fully left = No) … 0 (centered) … +1 (dragged fully right = Yes)
    var swipeProgress: CGFloat = 0
    var onNo: () -> Void = {}
    var onYes: () -> Void = {}

    private let cornerRadius: CGFloat = 28
    /// Same minimum height on every card so the layout never jumps.
    private let cardMinHeight: CGFloat = 470

    /// Bright colours show which answer the card is moving toward.
    private var swipeColor: Color {
        swipeProgress >= 0 ? MokoColor.sunshine : MokoColor.sky
    }

    /// How strongly the swiped colour shows: 0 at rest, 1 at full drag.
    private var swipeStrength: Double { Double(abs(swipeProgress)) }

    var body: some View {
        // One clean card — no coloured cards peeking behind it.
        card
    }

    // MARK: - Main card

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            questionTitle
            illustration
            answerButtons
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: cardMinHeight, alignment: .top)
        .background(question.brightColor, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            // A soft colour wash follows the direction of the swipe.
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(swipeColor.opacity(swipeStrength * 0.10))
                .allowsHitTesting(false)
        }
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(MokoColor.night, lineWidth: 1.5)
        }
    }

    /// The original question stays visible, without text baked into its image.
    private var questionTitle: some View {
        Text(question.text)
            .font(.system(size: 19, weight: .black, design: .rounded))
            .tracking(-0.3)
            .textCase(.uppercase)
            .foregroundStyle(MokoColor.night)
            .lineLimit(5)
            .minimumScaleFactor(0.72)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The new illustration has a transparent background and no baked-in title.
    private var illustration: some View {
        Image(question.imageName)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity)
            .frame(height: question.imageHeight)
            .accessibilityHidden(true)
    }

    /// The two answers use bright colours and stay side by side.
    private var answerButtons: some View {
        HStack(spacing: 12) {
            Button(action: onNo) {
                Text("THAT'S NOT ME")
                    .font(.system(size: 12, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(MokoColor.night)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(MokoColor.sky, in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(MokoColor.night, lineWidth: 1.5)
                    }
                    .scaleEffect(1 + max(0, -swipeProgress) * 0.1, anchor: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("That's not me")

            Button(action: onYes) {
                Text("THAT'S ME")
                    .font(.system(size: 12, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(MokoColor.night)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(MokoColor.sunshine, in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(MokoColor.night, lineWidth: 1.5)
                    }
                    .scaleEffect(1 + max(0, swipeProgress) * 0.1, anchor: .trailing)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("That's me")
        }
    }
}

#Preview {
    SwipeQuestionCard(question: OnboardingCardQuestion.all[0])
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .background(MokoColor.skyTint)
}

// ==========================================================================
// MARK: - SharedUI
// ==========================================================================


/// Colors from the Done / Reflection Figma screens.
enum RColor {
    /// Headings and row titles.
    static let text    = MokoColor.night
    /// Longer body text (expanded row details).
    static let body    = MokoColor.night.opacity(0.75)
    /// Pill button fill and "strength" icons.
    static let green   = MokoColor.sky
    /// The expand/collapse arrow on reflection rows.
    static let chevron = MokoColor.night
    /// "Weak spot" / "Areas to grow" icons (warm brand brown, never red).
    static let brown   = MokoColor.night
    /// Legacy rust tint.
    static let rust    = MokoColor.tangerine
    /// Soft circle backgrounds behind the Done screen's icons.
    static let mint    = MokoColor.skyTint
    static let peach   = MokoColor.sunshineTint
    static let lilac   = MokoColor.skyTint
    static let sky     = MokoColor.skyTint
}

/// A full-width primary button using the shared Moko style.
struct PillButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        MokoPrimaryButton(title: title, action: action)
    }
}

// ==========================================================================
// MARK: - OnboardingDoneView
// ==========================================================================

#if canImport(RiveRuntime)
#endif

struct OnboardingDoneView: View {
    /// How many reflections the user finished.
    var completed: Int
    /// How many questions onboarding asked.
    var total: Int
    /// The user's name for the heading.
    var name: String
    /// Called when the user taps "Get started".
    var onContinue: () -> Void

    init(
        completed: Int = OnboardingCardQuestion.totalSteps,
        total: Int = OnboardingCardQuestion.totalSteps,
        name: String = "",
        onContinue: @escaping () -> Void = {}
    ) {
        self.completed = completed
        self.total = total
        self.name = name
        self.onContinue = onContinue
    }

    private var heading: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Welcome\naboard!" : "Welcome\naboard, \(trimmed)!"
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 44)

            Text(heading)
                .font(MokoFont.headlineLG)
                .multilineTextAlignment(.center)
                .foregroundStyle(MokoColor.night)

            // Full-screen Rive scene when available; a clean emblem otherwise.
            celebration
                .frame(maxWidth: .infinity, minHeight: 340, maxHeight: 420)
                .overlay(alignment: .bottomTrailing) {
                    OnboardingRocketLaunchView()
                        .frame(width: 84, height: 128)
                        .padding(.trailing, 54)
                        .padding(.bottom, 16)
                }

            Text("You're ready")
                .font(MokoFont.wordmark)
                .foregroundStyle(MokoColor.night)

            Text("Your first small step is ready whenever you are.")
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.top, 8)

            Spacer(minLength: 24)

            MokoPrimaryButton(title: "Get started", action: onContinue)
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
        }
        .background {
            ZStack(alignment: .top) {
                MokoColor.surface.ignoresSafeArea()
                MokoWaveBand(color: MokoColor.sky, height: 150)
                    .frame(height: 150)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()
            }
        }
        .accessibilityValue("\(completed) of \(total) reflections completed")
    }

    @ViewBuilder
    private var celebration: some View {
        #if canImport(RiveRuntime)
        OnboardingRideView()
        #else
        OnboardingCompletedEmblem()
        #endif
    }
}

/// Gives the first-time completion scene one small rocket launch.
private struct OnboardingRocketLaunchView: View {
    // Reduce Motion keeps the rocket still so the celebration remains calm.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // This switches the rocket from its starting spot to its short flight.
    @State private var hasLaunched = false

    var body: some View {
        Image(systemName: "rocket.fill")
            .font(.system(size: 34, weight: .semibold))
            .foregroundStyle(MokoColor.sky)
            .offset(y: hasLaunched && !reduceMotion ? -105 : 0)
            .opacity(hasLaunched && !reduceMotion ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .accessibilityHidden(true)
            // This one-time motion adds delight when onboarding finishes.
            .task {
                guard !reduceMotion else { return }
                withAnimation(.easeOut(duration: 0.85)) {
                    hasLaunched = true
                }
            }
    }
}

#if canImport(RiveRuntime)
/// Plays the bundled .riv. The scene is 393 × 852 so it fills the viewport.
private struct OnboardingRideView: View {
    var body: some View {
        RiveViewModel(fileName: "OnboardingComplete", in: .main).view()
            .aspectRatio(393 / 852, contentMode: .fit)
            .allowsHitTesting(false)
    }
}
#endif

/// Quiet fallback when the Rive runtime is not linked.
private struct OnboardingCompletedEmblem: View {

    var body: some View {
        ZStack {
            Circle()
                .fill(MokoColor.skyTint)

            Circle()
                .fill(MokoColor.sky)
                .padding(12)

            Circle()
                .stroke(MokoColor.surface.opacity(0.35), lineWidth: 2)
                .padding(16)

            Circle()
                .fill(MokoColor.surface)
                .frame(width: 70, height: 70)

            Image(systemName: "checkmark")
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(MokoColor.tangerine)
        }
        .frame(width: 168, height: 168)
    }
}

#Preview {
    OnboardingDoneView(name: "Sam")
}

// ==========================================================================
// MARK: - OnboardingReflectionService
// ==========================================================================


private let logger = Logger(subsystem: "com.SRMIST.MokoApp", category: "OnboardingReflection")

// MARK: - Category Mapping Model

/// Fixed mapping between a question and its two possible categories (Yes/No).
struct OnboardingCategoryMapping: Sendable, Equatable {
    let questionID: Int
    let yesCategory: String
    let noCategory: String

    func category(for answer: OnboardingAnswer) -> String {
        answer == .yes ? yesCategory : noCategory
    }
}

// MARK: - Assessment Result Model

/// Saved results of the deterministic onboarding reflection assessment.
struct OnboardingReflectionResult: Codable, Sendable, Equatable {
    /// The 8 original answers: questionID (1...8) -> Bool (true = yes, false = no).
    let answers: [Int: Bool]
    /// The 8 selected category IDs in question order (Q1...Q8).
    let selectedCategoryIDs: [String]
    /// The two strongest weighted traits, shown with friendly names.
    let strengthCategoryIDs: [String]
    /// The two lowest weighted traits, shown as focused practice areas.
    let developmentCategoryIDs: [String]
    /// Version of the scoring & mapping rules.
    let version: Int
    /// When the assessment was generated.
    let timestamp: Date

    init(
        answers: [Int: Bool],
        selectedCategoryIDs: [String],
        strengthCategoryIDs: [String],
        developmentCategoryIDs: [String],
        version: Int = 3,
        timestamp: Date = .now
    ) {
        self.answers = answers
        self.selectedCategoryIDs = selectedCategoryIDs
        self.strengthCategoryIDs = strengthCategoryIDs
        self.developmentCategoryIDs = developmentCategoryIDs
        self.version = version
        self.timestamp = timestamp
    }
}

// MARK: - Validation Error

enum OnboardingReflectionError: Error, LocalizedError, Equatable {
    case incompleteAnswers(expected: Int, actual: Int, missingQuestionIDs: [Int])
    case missingCategoryMapping(questionID: Int)

    var errorDescription: String? {
        switch self {
        case .incompleteAnswers(let expected, let actual, let missing):
            let missingList = missing.map(String.init).joined(separator: ", ")
            return "Expected \(expected) answered questions, but received \(actual). Missing questions: \(missingList)"
        case .missingCategoryMapping(let questionID):
            return "Question \(questionID) does not have a result category."
        }
    }
}

// MARK: - Onboarding Reflection Service

enum OnboardingReflectionService {
    /// Total number of onboarding reflection questions.
    static let questionCount = 8
    static let currentVersion = 4

    /// Storage key in UserDefaults. Survives app launches without requiring database migration.
    private static let storageKey = "moko.onboarding.reflectionResult"

    /// Fixed category mapping table for all 8 questions.
    static let mappings: [Int: OnboardingCategoryMapping] = [
        1: .init(questionID: 1, yesCategory: "unexpressed_thoughts", noCategory: "honest_expression"),
        2: .init(questionID: 2, yesCategory: "emotional_guardedness", noCategory: "trusted_vulnerability"),
        3: .init(questionID: 3, yesCategory: "hesitant_participation", noCategory: "thoughtful_presence"),
        4: .init(questionID: 4, yesCategory: "social_hesitation", noCategory: "social_initiative"),
        5: .init(questionID: 5, yesCategory: "conflict_avoidance", noCategory: "deep_loyalty"),
        6: .init(questionID: 6, yesCategory: "boundary_softening", noCategory: "boundary_awareness"),
        7: .init(questionID: 7, yesCategory: "post_chat_overthinking", noCategory: "present_moment_confidence"),
        8: .init(questionID: 8, yesCategory: "emotional_suppression", noCategory: "calm_self_expression")
    ]

    // MARK: - Scoring & Mapping Logic

    /// Builds a balanced snapshot from weighted trait scores, rather than
    /// simply counting Yes and No answers.
    static func calculate(from answers: [Int: OnboardingAnswer]) throws -> OnboardingReflectionResult {
        var missing: [Int] = []
        for id in 1...questionCount {
            if answers[id] == nil {
                missing.append(id)
            }
        }
        guard missing.isEmpty else {
            throw OnboardingReflectionError.incompleteAnswers(
                expected: questionCount,
                actual: answers.count,
                missingQuestionIDs: missing
            )
        }

        var selectedCategoryIDs: [String] = []
        selectedCategoryIDs.reserveCapacity(questionCount)
        var boolAnswers: [Int: Bool] = [:]

        for id in 1...questionCount {
            guard let answer = answers[id] else { continue }
            guard let mapping = mappings[id] else {
                throw OnboardingReflectionError.missingCategoryMapping(questionID: id)
            }

            let categoryID = mapping.category(for: answer)
            selectedCategoryIDs.append(categoryID)
            boolAnswers[id] = answer == .yes

        }

        let scores = OnboardingScoring.scores(from: answers)

        // A "No" answer points at a positive trait, so it can become a strength.
        // A "Yes" answer points at a struggle, so it belongs in areas to grow.
        // Each category keeps its score and question order so we can rank it.
        // Every question also has a positive name and a struggle name, so a
        // borrowed pick still reads naturally on the result screen.
        struct Candidate {
            let strengthID: String
            let growthID: String
            let score: Int
            let order: Int
            let isStruggle: Bool
        }

        var candidates: [Candidate] = []
        for id in 1...questionCount {
            guard let answer = answers[id], let mapping = mappings[id] else { continue }
            let stat = OnboardingScoring.tags[id]?.first?.stat
            let score = stat.flatMap { scores[$0] } ?? 0
            candidates.append(
                Candidate(
                    strengthID: mapping.noCategory,
                    growthID: mapping.yesCategory,
                    score: score,
                    order: id,
                    isStruggle: answer == .yes
                )
            )
        }

        // Highest score first. Ties fall back to question order.
        let byScoreDescending: (Candidate, Candidate) -> Bool = { lhs, rhs in
            lhs.score == rhs.score ? lhs.order < rhs.order : lhs.score > rhs.score
        }
        // Lowest score first.
        let byScoreAscending: (Candidate, Candidate) -> Bool = { lhs, rhs in
            lhs.score == rhs.score ? lhs.order < rhs.order : lhs.score < rhs.score
        }

        // Preferred picks first, then the other side as a backup. This keeps the
        // summary balanced (always two strengths and two growth areas) even when
        // someone answers all Yes or all No.
        let strengthOrder = candidates.filter { !$0.isStruggle }.sorted(by: byScoreDescending)
            + candidates.filter(\.isStruggle).sorted(by: byScoreDescending)
        let growthOrder = candidates.filter(\.isStruggle).sorted(by: byScoreAscending)
            + candidates.filter { !$0.isStruggle }.sorted(by: byScoreAscending)

        // Take two different categories for each side, never repeating one.
        var usedIDs: Set<String> = []
        var strengthIDs: [String] = []
        for candidate in strengthOrder where strengthIDs.count < 2 {
            guard !usedIDs.contains(candidate.strengthID) else { continue }
            usedIDs.insert(candidate.strengthID)
            strengthIDs.append(candidate.strengthID)
        }

        var developmentIDs: [String] = []
        for candidate in growthOrder where developmentIDs.count < 2 {
            guard !usedIDs.contains(candidate.growthID) else { continue }
            usedIDs.insert(candidate.growthID)
            developmentIDs.append(candidate.growthID)
        }

        let strengthCategoryIDs = strengthIDs
        let developmentCategoryIDs = developmentIDs

        return OnboardingReflectionResult(
            answers: boolAnswers,
            selectedCategoryIDs: selectedCategoryIDs,
            strengthCategoryIDs: strengthCategoryIDs,
            developmentCategoryIDs: developmentCategoryIDs,
            version: currentVersion,
            timestamp: .now
        )
    }

    // MARK: - Persistence

    /// Calculates and saves the reflection result once after onboarding finishes.
    @discardableResult
    static func generateAndSave(from answers: [Int: OnboardingAnswer]) throws -> OnboardingReflectionResult {
        let result = try calculate(from: answers)
        saveResult(result)
        logger.info("Successfully generated and saved deterministic onboarding reflection result.")
        return result
    }

    /// Loads the saved reflection result from storage.
    static func loadResult() -> OnboardingReflectionResult? {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return nil }
        guard let savedResult = try? JSONDecoder().decode(OnboardingReflectionResult.self, from: data) else {
            logger.error("Saved onboarding reflection results could not be decoded.")
            return nil
        }
        // Rebuild an old or empty summary so each section always has two cards.
        let needsMigration = savedResult.version < currentVersion
            || savedResult.strengthCategoryIDs.count != 2
            || savedResult.developmentCategoryIDs.count != 2
        guard needsMigration else { return savedResult }

        let answers = savedResult.answers.mapValues { $0 ? OnboardingAnswer.yes : .no }
        do {
            let updatedResult = try calculate(from: answers)
            saveResult(updatedResult)
            return updatedResult
        } catch {
            logger.error("Saved onboarding reflection results could not be updated: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Saves the reflection result to storage.
    static func saveResult(_ result: OnboardingReflectionResult) {
        if let encoded = try? JSONEncoder().encode(result) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }

    /// Clears the saved reflection result when onboarding is reset or account is deleted.
    static func clear() {
        UserDefaults.standard.removeObject(forKey: storageKey)
        logger.info("Cleared onboarding reflection result.")
    }
}
