//
//  Onboarding.swift
//  Moko
//
//  The onboarding journey from welcome to the question deck and completion.
//  Merged from the former Onboarding and Onboarding_Questions files.
//

import AVFAudio
import Foundation
import OSLog
import RiveRuntime
import SwiftData
import SwiftUI
import UIKit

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

    @Environment(\.mokoTheme) private var theme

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
                    .foregroundStyle(theme.colors.ctaAccentText.opacity(0.75))

                Text(greeting)
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .tracking(-1.2)
                    .lineSpacing(-2)
                    .foregroundStyle(theme.colors.ctaAccentText)
                    .padding(.top, 16)

                Text("A few quick questions help Moko understand how you move through social moments.")
                    .font(.subheadline.weight(.medium))
                    .lineSpacing(3)
                    .foregroundStyle(theme.colors.ctaAccentText.opacity(0.82))
                    .padding(.top, 14)

                Spacer(minLength: 22)

                // Capybara mascot waving, hidden from VoiceOver.
                MokoMascot(mood: .waving, size: 205)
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
                .foregroundStyle(theme.colors.ctaAccentText.opacity(0.86))
                .padding(12)
                .background(theme.colors.inverseText.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

#Preview {
    NavigationStack {
        WelcomeView(name: "Aditi")
    }
    .mokoThemeRoot()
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
    /// Height divided by width of the drawing, so it keeps its shape.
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
            aspect: 239.0 / 330.0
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
            aspect: 194.0 / 330.0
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
            aspect: 225.0 / 330.0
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
            aspect: 231.0 / 330.0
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
            aspect: 239.0 / 330.0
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
            let artWidth = proxy.size.width * (330.0 / 390.0)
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
        // A tiny tap when this screen becomes the one on show.
        .sensoryFeedback(.selection, trigger: step)
    }

    // MARK: Header

    private var header: some View {
        ZStack(alignment: .topLeading) {
            // The whole block takes this screen's colour.
            FamiliarWaveHeader().fill(tint)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    // Keeps the dashes off the left edge, where the system back button sits.
                    Color.clear.frame(width: 32, height: 32)

                    Spacer()
                    FamiliarStepDashes(current: step, total: total)
                    Spacer()

                    FamiliarSkipButton(action: onSkip)
                }

                headline
                    .padding(.top, 34)
            }
            .padding(.horizontal, 24)
            // Leaves room for the phone's status bar at the very top.
            .padding(.top, 60)
        }
        .frame(height: 392)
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
        // The drawing comes straight from the Purist boards, so it stays sharp.
        Image(situation.imageName)
            .resizable()
            .scaledToFit()
            .frame(width: width, height: width * situation.aspect)
            .frame(maxWidth: .infinity)
            // The headline already tells the story, so VoiceOver can skip this.
            .accessibilityHidden(true)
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

// MARK: - Step dashes

/// Short bars at the top: the steps behind, the step now, the steps left.
struct FamiliarStepDashes: View {
    let current: Int
    let total: Int

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<total, id: \.self) { step in
                Capsule()
                    // Dark bars so they can be seen on every colour, not just green.
                    .fill(FamiliarPalette.ink.opacity(opacity(for: step)))
                    .frame(width: 34, height: 3)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Situation \(current + 1) of \(total)")
    }

    /// The step being read is solid, the ones behind are faint, the rest fainter.
    private func opacity(for step: Int) -> Double {
        if step == current { return 1 }
        return step < current ? 0.55 : 0.28
    }
}

// MARK: - Headline line

/// One headline line. A single word can sit inside a lavender oval.
struct FamiliarHeadlineLine: View {
    let line: FamiliarSituation.HeadlineLine
    let size: CGFloat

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
    }

    /// One word with the lavender oval drawn around it.
    private func circledWord(_ word: String) -> some View {
        Text(word)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            // Room inside the oval so the word never touches the line.
            .padding(.horizontal, 9)
            .padding(.vertical, 1)
            .overlay {
                // The oval is drawn around the word, not a real border.
                Capsule().stroke(FamiliarPalette.lavender, lineWidth: 3)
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


struct NameEntryView: View {
    var initialName = ""
    var initialAge = 20
    var ageRange: ClosedRange<Int> = 13...100
    /// Called with the cleaned-up name and selected age when the user continues.
    var onContinue: (String, Int) -> Void = { _, _ in }

    @Environment(\.mokoTheme) private var theme

    // Tracks what the user is typing before it is saved to the Profile model.
    @State private var name = ""
    // The age chosen in the native picker below the username field.
    @State private var selectedAge = 20
    // Lets only the username field take keyboard focus.
    @FocusState private var isFocused: Bool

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
        _name = State(initialValue: initialName)
        _selectedAge = State(initialValue: initialAge)
    }

    /// The name without leading/trailing spaces or new lines.
    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var canContinue: Bool { !trimmedName.isEmpty }

    var body: some View {
        OnboardingJourneyScaffold(
            currentPage: 1,
            buttonTitle: "Continue",
            footer: "You can update your name and age anytime in Profile.",
            isEnabled: canContinue,
            action: submit
        ) {
            VStack(alignment: .leading, spacing: 0) {
                Label("ABOUT YOU", systemImage: "sparkles")
                    .font(.caption.weight(.bold))
                    .tracking(2.2)
                    .foregroundStyle(theme.colors.ctaAccentText.opacity(0.75))

                Text("What should\nMoko call you?")
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .tracking(-1.2)
                    .lineSpacing(-2)
                    .foregroundStyle(theme.colors.ctaAccentText)
                    .padding(.top, 16)

                Text("Tell us a little about yourself so Moko can personalize your daily practice.")
                    .font(.subheadline.weight(.medium))
                    .lineSpacing(3)
                    .foregroundStyle(theme.colors.ctaAccentText.opacity(0.82))
                    .padding(.top, 14)
                    .padding(.bottom, 30)

                usernameField

                agePicker
                    .padding(.top, 20)
            }
        }
        // Focuses the name field when this step opens, so the keyboard is ready immediately.
        .task {
            isFocused = true
        }
        .sensoryFeedback(.selection, trigger: selectedAge)
    }

    // MARK: Username field

    private var usernameField: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("USERNAME")
                .font(.caption2.weight(.bold))
                .tracking(1.6)
                .foregroundStyle(theme.colors.ctaAccentText.opacity(0.78))

            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.title2)
                    .foregroundStyle(canContinue ? theme.colors.ctaAccent : theme.colors.secondaryText)
                    .accessibilityHidden(true)

                TextField(
                    "",
                    text: $name,
                    prompt: Text("e.g. John")
                        .foregroundStyle(theme.colors.placeholder)
                )
                .font(.title3.weight(.semibold))
                .foregroundStyle(theme.colors.primaryText)
                .tint(theme.colors.ctaAccent)
                .focused($isFocused)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .onSubmit(submit)
                .accessibilityLabel("Username")

                if canContinue {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(theme.colors.success)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 72)
            .padding(.horizontal, 20)
            .background(theme.colors.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        theme.colors.focusColor.opacity(isFocused ? 0.9 : 0.12),
                        lineWidth: isFocused ? 2 : 1
                    )
            }
            .shadow(color: theme.colors.cardShadow.opacity(0.12), radius: 8, y: 4)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            // Tapping anywhere in the field brings the keyboard back.
            .onTapGesture { isFocused = true }
        }
    }

    // MARK: Age picker

    private var agePicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("YOUR AGE")
                .font(.caption2.weight(.bold))
                .tracking(1.6)
                .foregroundStyle(theme.colors.ctaAccentText.opacity(0.78))

            Picker("Age", selection: $selectedAge) {
                ForEach(Array(ageRange), id: \.self) { age in
                    Text("\(age)")
                        .font(.title3.weight(.semibold))
                        .tag(age)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .frame(height: 150)
            .background(theme.colors.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(theme.colors.cardBorder.opacity(0.72), lineWidth: 1)
            }
            .accessibilityLabel("Your age")
            .accessibilityValue("\(selectedAge) years")
        }
    }

    // MARK: Actions

    private func submit() {
        guard canContinue else { return }
        onContinue(trimmedName, selectedAge)
    }
}

#Preview {
    NavigationStack {
        NameEntryView()
    }
    .mokoThemeRoot()
}

// ==========================================================================
// MARK: - onboardingFlow
// ==========================================================================


// MARK: - Steps

/// One pushed screen in the intro flow. The first familiar page is the root, so it has no case.
enum OnboardingStep: Hashable {
    /// A familiar situation page, by its place in the list (1...4).
    case familiar(Int)
    case nameEntry
    case welcome
}

/// Hosts the intro screens in a NavigationStack and reports name + age when done.
struct OnboardingFlowContainer: View {
    /// Called with the name and age when the user taps Start on the welcome screen.
    var onComplete: (String, Int) -> Void

    /// The pushed screens. Appending a step pushes it; the Back button pops it.
    @State private var path: [OnboardingStep] = []

    // @AppStorage = a value saved in UserDefaults, so it survives app restarts.
    @AppStorage("userName") private var userName = ""
    @AppStorage("userAge") private var userAge = 20

    // SwiftData is Apple’s storage. It saves the Profile on the phone.
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [Profile]

    var body: some View {
        NavigationStack(path: $path) {
            FamiliarIntroView(
                onAdvance: { advance(from: $0) },
                onSkip: { path.append(.nameEntry) }
            )
                // The first screen has no Back button, so hide the bar entirely.
                .toolbar(.hidden, for: .navigationBar)
                // Which view to show for each step pushed onto `path`.
                .navigationDestination(for: OnboardingStep.self) { step in
                    destination(for: step)
                        .onboardingNavigationBar()
                }
        }
        // Colors the system Back arrow.
        .tint(MokoTheme.forestGreen)
    }

    /// The arrow pushes the next familiar page, or the name step after the last one.
    private func advance(from index: Int) {
        if index + 1 < FamiliarSituation.all.count {
            path.append(.familiar(index + 1))
        } else {
            path.append(.nameEntry)
        }
    }

    @ViewBuilder
    private func destination(for step: OnboardingStep) -> some View {
        switch step {
        case .familiar(let index):
            // Each page is pushed, so it gets the system back button and edge swipe.
            FamiliarScreen(
                situation: FamiliarSituation.all[index],
                step: index,
                total: FamiliarSituation.all.count,
                isLast: index == FamiliarSituation.all.count - 1,
                onAdvance: { advance(from: index) },
                onSkip: { path.append(.nameEntry) }
            )
                .onboardingNavigationBar()

        case .nameEntry:
            NameEntryView(initialName: userName, initialAge: userAge) { name, age in
                userName = name
                userAge = age

                // Keep one saved Profile, so onboarding edits the same model the Profile tab uses.
                if let profile = profiles.first {
                    profile.username = name
                    profile.age = age
                    profile.updatedAt = .now
                } else {
                    modelContext.insert(Profile(username: name, age: age))
                }
                modelContext.saveOrLog("onboarding name and age")

                path.append(.welcome)
            }
        case .welcome:
            WelcomeView(name: userName) {
                onComplete(userName, userAge)
            }
        }
    }
}

// MARK: - Shared screen scaffold

/// Rounded hero card used by both personalized onboarding screens.
struct OnboardingJourneyCard<Content: View>: View {
    @Environment(\.mokoTheme) private var theme
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            // Soft decorative glow behind the card content.
            Circle()
                .fill(theme.colors.inverseText.opacity(0.10))
                .frame(width: 220, height: 220)
                .offset(x: -110, y: -130)

            Circle()
                .fill(theme.colors.inverseText.opacity(0.08))
                .frame(width: 170, height: 170)
                .offset(x: 120, y: 150)

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(28)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [theme.colors.profileAccent, theme.colors.ctaAccent],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(theme.colors.inverseText.opacity(0.28), lineWidth: 2)
        }
        .shadow(color: theme.colors.cardShadow.opacity(0.18), radius: 18, y: 10)
    }
}

/// Small two-dot indicator shown below the card.
struct OnboardingJourneyDots: View {
    let currentPage: Int
    @Environment(\.mokoTheme) private var theme

    var body: some View {
        HStack(spacing: 7) {
            ForEach(1...2, id: \.self) { page in
                Circle()
                    .fill(page == currentPage ? theme.colors.ctaAccent : theme.colors.separator.opacity(0.7))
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

    @Environment(\.mokoTheme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                OnboardingJourneyCard(content: content)
                    .frame(minHeight: 500)
                    .padding(.horizontal, 14)
                    .padding(.top, 12)

                OnboardingJourneyDots(currentPage: currentPage)
                    .padding(.top, 18)

                Button(action: action) {
                    Text(buttonTitle)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(theme.colors.primaryButtonText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 58)
                        .background(theme.colors.primaryButton, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!isEnabled)
                .opacity(isEnabled ? 1 : 0.45)
                .padding(.horizontal, 22)
                .padding(.top, 22)

                Text(footer)
                    .font(.caption)
                    .foregroundStyle(theme.colors.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 24)
            }
        }
        .scrollIndicators(.hidden)
        // A themed completion gradient keeps the screen consistent in Light and Dark mode.
        .background {
            LinearGradient(
                colors: [theme.colors.completionBackground, theme.colors.screenBackground],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
    }
}

// MARK: - Shared progress bar

/// Thin bar at the top of each intro screen. `progress` goes from 0 (empty) to 1 (full).
struct OnboardingProgressBar: View {
    var progress: CGFloat

    var body: some View {
        // GeometryReader tells us how wide the bar is, so we can fill a fraction of it.
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.track)
                Capsule().fill(Color.forestLight)
                    .frame(width: geo.size.width * min(max(progress, 0), 1))
            }
        }
        .frame(height: 3)
        .accessibilityElement()
        .accessibilityLabel("Onboarding progress")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}

// MARK: - Shared continue button

/// Full-width green pill button used at the bottom of every intro screen.
struct OnboardingContinueButton: View {
    var title: String = "Continue"
    var isEnabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body)
                .foregroundStyle(Color.cream)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Color.forest, in: Capsule())
                // Dim the button while it can't be tapped.
                .opacity(isEnabled ? 1 : 0.4)
        }
        .disabled(!isEnabled)
        .animation(.easeOut(duration: 0.15), value: isEnabled)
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
    OnboardingFlowContainer(onComplete: { _, _ in })
}

// ==========================================================================
// MARK: - MicrophonePermissionView
// ==========================================================================


// Share the app's mint, white, forest, and readable text colors.
private typealias PermissionTheme = MokoScreenTheme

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
            VStack(alignment: .leading, spacing: PermissionTheme.Space.s4) {
                Image("profile_empty_moko")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 180, height: 180)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: settings.microphoneStatus == .granted ? "mic.fill" : "mic.slash")
                            .font(.title2.weight(.semibold))
                            .foregroundStyle(PermissionTheme.Colors.forest)
                            .padding(PermissionTheme.Space.s3)
                            .background(PermissionTheme.Colors.surfaceWhite, in: Circle())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, PermissionTheme.Space.s6)
                    .accessibilityHidden(true)

                Text("Microphone")
                    .font(.title.weight(.bold))
                    .foregroundStyle(PermissionTheme.Colors.textTitle)
                    .accessibilityAddTraits(.isHeader)

                HStack {
                    Text("Status")
                    Spacer()
                    Text(settings.microphoneStatusLabel)
                        .fontWeight(.semibold)
                        .foregroundStyle(settings.microphoneStatus == .granted
                                         ? PermissionTheme.Colors.forest
                                         : PermissionTheme.Colors.error)
                }
                .font(.body)
                .padding(PermissionTheme.Space.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .mokoCard()

                Text("Moko uses the microphone only when you record a voice reflection in a debrief. You can always type instead.")
                    .font(.body)
                    .foregroundStyle(PermissionTheme.Colors.textBody)
                    .fixedSize(horizontal: false, vertical: true)

                if let message = settings.microphoneMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(PermissionTheme.Colors.error)
                }
            }
            .padding(PermissionTheme.Space.page)
        }
        .background(MokoBackdrop())
        // Keep the action within reach while larger text scrolls above it.
        .safeAreaInset(edge: .bottom) {
            actionButton
                .buttonStyle(.borderedProminent)
                .tint(PermissionTheme.Colors.forest)
                .buttonBorderShape(.capsule)
                .padding(.horizontal, PermissionTheme.Space.page)
                .padding(.vertical, PermissionTheme.Space.s3)
                .background(PermissionTheme.Colors.surfaceWhite.ignoresSafeArea(edges: .bottom))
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
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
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
                .foregroundStyle(PermissionTheme.Colors.forest)
                .accessibilityHidden(true)

            Text("Your account was deleted")
                .font(.title.weight(.bold))
                .foregroundStyle(PermissionTheme.Colors.textTitle)

            Text("Your account and local Moko data have been removed.")
                .font(.body)
                .foregroundStyle(PermissionTheme.Colors.textBody)

            Spacer()

            Button(action: onContinue) {
                Text("Continue")
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .tint(PermissionTheme.Colors.forest)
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

    init(
        questions: [OnboardingCardQuestion] = OnboardingCardQuestion.all,
        totalSteps: Int = OnboardingCardQuestion.totalSteps,
        onFinish: @escaping ([Int: OnboardingAnswer]) -> Void = { _ in },
        onBack: @escaping () -> Void = {}
    ) {
        self.questions = questions
        self.totalSteps = totalSteps
        self.onFinish = onFinish
        self.onBack = onBack
    }

    /// Which card is on screen right now.
    @State private var index = 0
    /// Drives the counter and progress bar. Kept apart from `index` so the
    /// bar can animate on its own while the card swaps instantly.
    @State private var step = 0
    /// Answers so far, keyed by question id.
    @State private var answers: [Int: OnboardingAnswer] = [:]
    /// How far the card is dragged sideways (negative = left).
    @State private var dragX: CGFloat = 0
    // Moves the card up into the air while the swipe hint is showing.
    @State private var hintOffsetY: CGFloat = 0
    @State private var cardScale: CGFloat = 1
    @State private var cardOpacity: Double = 1
    /// True while a card is flying in/out, so extra taps and drags are ignored.
    @State private var isBusy = false
    /// Increase by 1 to play a light haptic (see `.sensoryFeedback` below).
    @State private var hapticTick = 0
    /// Screen width, saved so the toolbar Back button (outside GeometryReader) can use it.
    @State private var screenWidth: CGFloat = 430
    /// True after the first-card swipe hint has played, so it never repeats.
    @State private var hintPlayed = false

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

                pager
                    .padding(.top, 18)

                // Small hint so the swipe gesture is discoverable.
                Text("Swipe the card or tap an answer")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(OBDeck.ink.opacity(0.55))
                    .padding(.top, 10)

                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            // `initial: true` also runs this once on first show, so we get the starting width too.
            .onChange(of: geo.size.width, initial: true) { _, newWidth in
                screenWidth = newWidth
            }
        }
        // Flat lavender canvas from the Stitch screen.
        .background(OBDeck.screen.ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light), trigger: hapticTick)
        // After the first card settles, nudge it left then right to show the user
        // they can swipe. Only plays once, only on card 0.
        .task {
            await playSwipeHintIfNeeded()
        }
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
                .tint(MokoTheme.forestGreen)
                .accessibilityLabel("Back")
            }
        }
    }

    // MARK: - Static header

    /// Colour of the card on screen right now, so the header and pager match it.
    private var theme: MokoCardTheme { questions[index].theme }

    private var header: some View {
        HStack(spacing: 10) {
            Spacer()

            // Right pill: "QUESTION 3 OF 8".
            Text("QUESTION \(step + 1) OF \(totalSteps)")
                .font(.system(size: 11, weight: .heavy))
                .tracking(0.6)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                // The pill wears the current card's family colour.
                .background(theme.card, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(OBDeck.ink, lineWidth: 1.5)
                }
        }
        .padding(.horizontal, 26)
        .padding(.top, 6)
        // VoiceOver reads one clear sentence instead of separate words.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Question \(step + 1) of \(totalSteps)")
    }

    /// Pager dots: the current question is a long capsule in the card's colour.
    private var pager: some View {
        HStack(spacing: 6) {
            ForEach(0..<totalSteps, id: \.self) { i in
                Capsule()
                    .fill(i == step ? theme.card : OBDeck.ink.opacity(0.22))
                    .frame(width: i == step ? 20 : 6, height: 6)
            }
        }
        // Dot width animates so the bar slides instead of jumping.
        .animation(.easeInOut(duration: 0.25), value: step)
        .accessibilityHidden(true)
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
            // Offset sideways when dragged, and upwards when the hint lifts the card.
            .offset(x: dragX, y: hintOffsetY)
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

        answers[questions[index].id] = answer
        let direction: CGFloat = answer == .yes ? 1 : -1

        // 1. Fly the card off screen in the swipe direction.
        withAnimation(.easeOut(duration: exitDuration)) { dragX = direction * width * 1.2 }

        // `Task` lets us wait between steps without freezing the screen.
        Task {
            try? await Task.sleep(for: .seconds(exitDuration))

            guard index + 1 < questions.count else {
                onFinish(answers)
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
                hintOffsetY = 0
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
                hintOffsetY = 0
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

    // MARK: - First-card swipe hint

    /// Gently lifts the first card and tilts it left and right twice to teach swiping.
    /// Does nothing if the card has already been answered or the hint already played.
    @MainActor
    private func playSwipeHintIfNeeded() async {
        // Only run on the very first card and only once per session.
        guard index == 0, !hintPlayed else { return }

        // Let the spring-in animation finish before we start nudging.
        try? await Task.sleep(for: .milliseconds(900))

        // Guard again: user may have already swiped during the delay.
        guard index == 0, !isBusy else { return }

        // Lock interaction so a drag mid-hint can't fight the animation.
        isBusy = true
        hintPlayed = true

        // 1. Lift the card up into the air for the duration of the tutorial hint.
        withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) {
            hintOffsetY = -20
        }
        try? await Task.sleep(for: .milliseconds(300))

        // The nudge distance – wide enough to show a clear tilt towards the edges.
        let nudge: CGFloat = 90

        // Run the swipe animation once.
        // Tilt left (swipe-No side) so the user sees "you can swipe left for no".
        withAnimation(.easeInOut(duration: 0.55)) { dragX = -nudge }
        try? await Task.sleep(for: .milliseconds(580))

        // Spring back to centre.
        withAnimation(.spring(response: 0.42, dampingFraction: 0.75)) { dragX = 0 }
        try? await Task.sleep(for: .milliseconds(420))

        guard index == 0 else {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) { hintOffsetY = 0 }
            try? await Task.sleep(for: .milliseconds(380))
            isBusy = false
            return
        }

        // Tilt right (swipe-Yes side) so the user sees "you can swipe right for yes".
        withAnimation(.easeInOut(duration: 0.55)) { dragX = nudge }
        try? await Task.sleep(for: .milliseconds(580))

        // Spring back to centre.
        withAnimation(.spring(response: 0.42, dampingFraction: 0.75)) { dragX = 0 }
        try? await Task.sleep(for: .milliseconds(420))

        // 2. Put the card back down into its resting place.
        withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) {
            hintOffsetY = 0
        }
        try? await Task.sleep(for: .milliseconds(380))

        // Unlock: the user can now swipe freely.
        isBusy = false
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


/// The user's answer to one card.
enum OnboardingAnswer: Equatable {
    case yes   // swipe right
    case no    // swipe left
}

/// One swipe card: a question plus its illustration and reflection copy.
struct OnboardingCardQuestion: Identifiable, Equatable {
    /// Stable number (1...8). Answers are stored by this id, so don't renumber.
    let id: Int
    let text: String
    /// Name of the illustration in the asset catalog.
    let imageName: String
    /// Height of the illustration inside the card.
    var imageHeight: CGFloat = 170
    /// Small all-caps chip at the top of the card.
    var category = "COMMUNICATION & HONESTY"
    /// Heading inside the reflection box.
    var reflectionTitle = "BE HONEST, EVEN WHEN IT'S HARD"
    /// One calm sentence under the reflection heading.
    var reflectionBody = "Notice what you avoid, and how that choice sits with you."
    /// Points the card awards.
    var xp = 150
    /// Which relationship theme colours this card (family, work, friends, date, other).
    var theme: MokoCardTheme = .friends
}

extension OnboardingCardQuestion {
    /// The progress bar always shows this many segments ("1 of 8").
    static let totalSteps = 8

    /// One entry = one screen, in order.
    static let all: [OnboardingCardQuestion] = [
        .init(id: 1,
              text: "Is there something you’ve wanted to tell a close friend or family member, but haven’t said yet?",
              imageName: "mascot_scene_q1",
              category: "COMMUNICATION & HONESTY",
              reflectionTitle: "BE HONEST, EVEN WHEN IT'S HARD",
              reflectionBody: "Reflect on how avoiding this conversation might be affecting your relationships and your own peace of mind.",
              theme: .friends),
        .init(id: 2,
              text: "When something’s bothering you, do you usually keep it to yourself even around people you trust?",
              imageName: "mascot_scene_q2",
              category: "SELF EXPRESSION",
              reflectionTitle: "LET PEOPLE IN",
              reflectionBody: "Think about what staying quiet protects you from, and what it quietly costs.",
              theme: .date),
        .init(id: 3,
              text: "In a group setting, do you usually wait for others to speak first before sharing your own opinion?",
              imageName: "mascot_scene_q3",
              category: "CONFIDENCE",
              reflectionTitle: "YOUR VOICE MATTERS",
              reflectionBody: "Notice the moments you hold back, and what you tell yourself before you do.",
              theme: .work),
        .init(id: 4,
              text: "Have you skipped joining something (a club, an event, a group chat) because you weren’t sure you’d fit in?",
              imageName: "mascot_scene_q4",
              category: "BELONGING",
              reflectionTitle: "TAKE UP SPACE",
              reflectionBody: "Think about the rooms you avoid, and whether the fear is louder than the truth.",
              theme: .other),
        .init(id: 5,
              text: "Within your existing friend group, is there something honest you’ve avoided saying to avoid an awkward moment?",
              imageName: "mascot_scene_q5",
              category: "FRIENDSHIP",
              reflectionTitle: "SMALL TRUTHS MATTER",
              reflectionBody: "Consider how small unspoken things can slowly grow into distance.",
              theme: .friends),
        .init(id: 6,
              text: "Do you find it hard to say no to family, even when something doesn’t work for you?",
              imageName: "mascot_scene_q6",
              category: "BOUNDARIES",
              reflectionTitle: "SAYING NO IS CARE",
              reflectionBody: "Reflect on the difference between keeping the peace and keeping yourself small.",
              theme: .family),
        .init(id: 7,
              text: "Do you replay conversations afterward, wondering if you said the wrong thing?",
              imageName: "mascot_scene_q7",
              category: "SELF TALK",
              reflectionTitle: "REPLAYS ARE NOT REALITY",
              reflectionBody: "Notice how your inner reviewer talks to you, and whether it would say that to a friend.",
              theme: .other),
        .init(id: 8,
              text: "When there’s tension at home, do you tend to stay quiet rather than say how you feel?",
              imageName: "mascot_scene_q8",
              category: "FAMILY & FEELINGS",
              reflectionTitle: "QUIET ISN’T PEACE",
              reflectionBody: "Think about what staying quiet keeps safe, and what it leaves unsaid.",
              theme: .family),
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

    /// Default 4 strengths when no saved assessment is present (e.g. previews).
    static let defaultStrengths: [ReflectionItem] = [
        allDefined["thoughtful_presence"]!,
        allDefined["deep_loyalty"]!,
        allDefined["social_initiative"]!,
        allDefined["present_moment_confidence"]!
    ]

    /// Default 4 areas to grow when no saved assessment is present (e.g. previews).
    static let defaultAreasToGrow: [ReflectionItem] = [
        allDefined["hesitant_participation"]!,
        allDefined["post_chat_overthinking"]!,
        allDefined["boundary_softening"]!,
        allDefined["unexpressed_thoughts"]!
    ]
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

    /// Exactly 4 strengths derived from the saved assessment.
    private var strengths: [ReflectionItem] {
        if let savedResult {
            let items = savedResult.strengthCategoryIDs.compactMap { ReflectionItem.item(for: $0) }
            if items.count == 4 { return items }
        }
        return ReflectionItem.defaultStrengths
    }

    /// Exactly 4 areas of growth derived from the saved assessment.
    private var areasToGrow: [ReflectionItem] {
        if let savedResult {
            let items = savedResult.developmentCategoryIDs.compactMap { ReflectionItem.item(for: $0) }
            if items.count == 4 { return items }
        }
        return ReflectionItem.defaultAreasToGrow
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Screen Title (aligned with Strengths and Areas to Grow headings)
                Text(displayName.isEmpty ? "This is you" : "This is you, \(displayName)")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(OBColor.ink)
                    .padding(.top, 28)

                // Strengths Section (gap reduced from 53 to 20 for tight, clean spacing)
                sectionHeading("Strengths")
                    .padding(.top, 20)

                VStack(alignment: .leading, spacing: 18) {
                    ForEach(strengths) { item in row(item, isStrength: true) }
                }
                .padding(.top, 16)

                // Areas to Grow Section (standardized label, well-spaced)
                sectionHeading("Areas to Grow")
                    .padding(.top, 32)

                VStack(alignment: .leading, spacing: 18) {
                    ForEach(areasToGrow) { item in row(item, isStrength: false) }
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
                        Circle().fill(OBColor.cardFill)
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

    /// The active side's colour: lime for Yes (right), terracotta for No (left).
    private var swipeColor: Color {
        swipeProgress >= 0 ? OBDeck.lime : OBColor.no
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
            chips
            questionTitle
            illustration
            reflectionBox
            // Thin divider keeps the answer row visually separate.
            Rectangle()
                .fill(Color.white.opacity(0.35))
                .frame(height: 1)
            answerButtons
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: cardMinHeight, alignment: .top)
        .background(question.theme.card, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            // Soft colour wash shows which way the card is being dragged.
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(swipeColor.opacity(swipeStrength * 0.10))
                .allowsHitTesting(false)
        }
        .overlay {
            // A thin outline keeps the card crisp without the heavy sticker edge.
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(OBDeck.ink, lineWidth: 1.5)
        }
    }

    /// Category tag on the left, XP reward on the right.
    private var chips: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(.white)
                    .frame(width: 7, height: 7)
                Text(question.category)
                    .font(.system(size: 10, weight: .heavy))
                    .tracking(0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            // The chip wears the same family colour, one shade darker.
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(question.theme.deep, in: Capsule())

            Spacer(minLength: 4)

            // Reward pill, same dark shade as the category chip.
            Text("+\(question.xp) XP")
                .font(.system(size: 10, weight: .heavy))
                .tracking(0.4)
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(question.theme.deep, in: Capsule())
        }
    }

    /// Big all-caps question in the theme's own colour family.
    private var questionTitle: some View {
        Text(question.text)
            .font(.system(size: 19, weight: .black, design: .rounded))
            .tracking(-0.3)
            .textCase(.uppercase)
            .foregroundStyle(.white)
            .lineLimit(5)
            .minimumScaleFactor(0.72)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Just the Purist mascot vectors, transparent background, filling the middle of the card.
    private var illustration: some View {
        Image(question.imageName)
            .resizable()
            .scaledToFill()
            .frame(maxWidth: .infinity)
            .frame(height: question.imageHeight)
            .clipShape(Rectangle())
            .accessibilityHidden(true)
    }

    /// Darker note that gives the question a calm, reflective frame.
    private var reflectionBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("REFLECT")
                .font(.system(size: 9, weight: .heavy))
                .tracking(1.4)
                .foregroundStyle(OBDeck.lime)
            Text(question.reflectionTitle)
                .font(.system(size: 12, weight: .heavy))
                .textCase(.uppercase)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(question.reflectionBody)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.78))
                // Let the sentence wrap to as many lines as it needs.
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(question.theme.deep, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(OBDeck.ink, lineWidth: 1.5)
        }
    }

    /// NO on the left, YES on the right. The matching side grows while dragging.
    private var answerButtons: some View {
        HStack(spacing: 8) {
            Button(action: onNo) {
                HStack(spacing: 5) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .black))
                    Text("NOT REALLY")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(0.3)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(OBDeck.ink, in: Capsule())
                .scaleEffect(1 + max(0, -swipeProgress) * 0.1, anchor: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Not really")

            Text("VS")
                .font(.system(size: 11, weight: .black))
                .foregroundStyle(OBDeck.ink)
                .frame(width: 38, height: 38)
                .background(.white, in: Circle())
                .overlay {
                    Circle().strokeBorder(OBDeck.ink, lineWidth: 1.5)
                }

            Button(action: onYes) {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .black))
                    Text("DEFINITELY YES")
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(0.2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(OBDeck.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(OBDeck.lime, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(OBDeck.ink, lineWidth: 1.5)
                }
                .scaleEffect(1 + max(0, swipeProgress) * 0.1, anchor: .trailing)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Definitely yes")
        }
    }
}

#Preview {
    SwipeQuestionCard(question: OnboardingCardQuestion.all[0])
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .background(OBDeck.screen)
}

// ==========================================================================
// MARK: - SharedUI
// ==========================================================================


/// Colors from the Done / Reflection Figma screens.
enum RColor {
    /// Headings and row titles.
    static let text    = Color(hex: 0x201A18)
    /// Longer body text (expanded row details).
    static let body    = Color(hex: 0x414943)
    /// Pill button fill and "strength" icons.
    static let green   = Color(hex: 0x28523B)
    /// The expand/collapse arrow on reflection rows.
    static let chevron = Color(hex: 0x1B422F)
    /// "Weak spot" / "Areas to grow" icons (warm brand brown, never red).
    static let brown   = Color(hex: 0x5C4330)
    /// Legacy rust tint.
    static let rust    = Color(hex: 0x9A442D)
    /// Soft circle backgrounds behind the Done screen's icons.
    static let mint    = Color(hex: 0xBFEDCF)
    static let peach   = Color(hex: 0xFFDEAB)
    static let lilac   = Color(hex: 0xDDD6F3)
    static let sky     = Color(hex: 0xCDE8F2)
}

/// Full-width dark-green capsule button with a soft double shadow.
struct PillButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(RColor.green))
        }
        // `.plain` stops SwiftUI adding its own blue tint / pressed style.
        .buttonStyle(.plain)
        // Two stacked shadows: a tight one for edge definition, a wide one for depth.
        .shadow(color: .black.opacity(0.1), radius: 6, y: 4)
        .shadow(color: .black.opacity(0.1), radius: 15, y: 10)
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

    @Environment(\.mokoTheme) private var theme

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
                .font(.system(size: 38, weight: .bold, design: .rounded))
                .tracking(-1)
                .multilineTextAlignment(.center)
                .foregroundStyle(theme.colors.ctaAccent)

            // Full-screen Rive scene when available; a clean emblem otherwise.
            celebration
                .frame(maxWidth: .infinity, minHeight: 340, maxHeight: 420)

            Text("You're ready")
                .font(.title.bold())
                .foregroundStyle(theme.colors.headingText)

            Text("You're all set to begin your mindful journey.")
                .font(.body)
                .foregroundStyle(theme.colors.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.top, 8)

            Spacer(minLength: 24)

            Button(action: onContinue) {
                Text("Get started")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(theme.colors.primaryButtonText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
                    .background(theme.colors.primaryButton, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
        }
        .background {
            LinearGradient(
                colors: [theme.colors.completionBackground, theme.colors.screenBackground],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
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
    @Environment(\.mokoTheme) private var theme

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(
                    colors: [theme.colors.secondaryText.opacity(0.9), theme.colors.tertiaryText.opacity(0.8)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: theme.colors.cardShadow.opacity(0.2), radius: 12, y: 8)

            Circle()
                .fill(LinearGradient(
                    colors: [theme.colors.success.opacity(0.8), theme.colors.ctaAccent],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .padding(12)

            Circle()
                .stroke(theme.colors.inverseText.opacity(0.35), lineWidth: 2)
                .padding(16)

            Circle()
                .fill(theme.colors.cardSurface)
                .frame(width: 70, height: 70)

            Image(systemName: "checkmark")
                .font(.system(size: 38, weight: .bold))
                .foregroundStyle(theme.colors.ctaAccent)
        }
        .frame(width: 168, height: 168)
    }
}

#Preview {
    OnboardingDoneView(name: "Sam")
        .mokoThemeRoot()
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
    /// Exactly 4 strength category IDs.
    let strengthCategoryIDs: [String]
    /// Exactly 4 development/growth category IDs.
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
        version: Int = 1,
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

    var errorDescription: String? {
        switch self {
        case .incompleteAnswers(let expected, let actual, let missing):
            let missingList = missing.map(String.init).joined(separator: ", ")
            return "Expected \(expected) answered questions, but received \(actual). Missing questions: \(missingList)"
        }
    }
}

// MARK: - Onboarding Reflection Service

enum OnboardingReflectionService {
    /// Total number of onboarding reflection questions.
    static let questionCount = 8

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

    /// Evaluates the 8 answers and deterministically produces 4 Strengths and 4 Areas to Grow.
    ///
    /// Algorithm:
    /// 1. Validate that all 8 questions (1...8) are answered.
    /// 2. Calculate strength score: No = 100, Yes = 0.
    /// 3. Sort by strength score descending, tie-breaking by question priority ascending (Q1 -> Q8).
    /// 4. Top 4 become Strengths; bottom 4 become Areas to Grow.
    /// 5. Map each question's actual answer to its predefined category ID.
    static func calculate(from answers: [Int: OnboardingAnswer]) throws -> OnboardingReflectionResult {
        // Step 1: Validate that every question has an answer.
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

        // Step 2: Calculate scores.
        struct ScoredQuestion {
            let id: Int
            let answer: OnboardingAnswer
            let strengthScore: Int
            let developmentScore: Int
        }

        var scored: [ScoredQuestion] = []
        scored.reserveCapacity(questionCount)

        for id in 1...questionCount {
            guard let answer = answers[id] else { continue }
            // Answering "No" means difficulty is not reported (strength score = 100).
            // Answering "Yes" means difficulty is present (strength score = 0).
            let strength = (answer == .no) ? 100 : 0
            let development = 100 - strength
            scored.append(ScoredQuestion(
                id: id,
                answer: answer,
                strengthScore: strength,
                developmentScore: development
            ))
        }

        // Step 3: Deterministic sort.
        // Primary: strengthScore descending.
        // Secondary: question ID ascending (Q1 -> Q2 -> ... -> Q8).
        let sorted = scored.sorted { a, b in
            if a.strengthScore != b.strengthScore {
                return a.strengthScore > b.strengthScore
            }
            return a.id < b.id
        }

        // Step 4: Partition into 4 strengths and 4 areas of growth.
        let strengthSlice = sorted.prefix(4)
        let developmentSlice = sorted.suffix(4)

        // Step 5: Resolve category IDs.
        // Questions allocated to Strengths resolve to their positive Strength category (noCategory).
        // Questions allocated to Areas to Grow resolve to their Growth/Weakness category (yesCategory).
        func categoryID(for questionID: Int, asStrength: Bool) -> String {
            guard let mapping = mappings[questionID] else { return "" }
            return asStrength ? mapping.noCategory : mapping.yesCategory
        }

        let strengthCategoryIDs = strengthSlice.map { categoryID(for: $0.id, asStrength: true) }
        let developmentCategoryIDs = developmentSlice.map { categoryID(for: $0.id, asStrength: false) }

        let strengthQuestionIDs = Set(strengthSlice.map(\.id))
        var selectedCategoryIDs: [String] = []
        selectedCategoryIDs.reserveCapacity(questionCount)
        for id in 1...questionCount {
            let isStrength = strengthQuestionIDs.contains(id)
            selectedCategoryIDs.append(categoryID(for: id, asStrength: isStrength))
        }

        // Convert answers map for Codable persistence.
        var boolAnswers: [Int: Bool] = [:]
        for (qID, ans) in answers {
            boolAnswers[qID] = (ans == .yes)
        }

        return OnboardingReflectionResult(
            answers: boolAnswers,
            selectedCategoryIDs: selectedCategoryIDs,
            strengthCategoryIDs: strengthCategoryIDs,
            developmentCategoryIDs: developmentCategoryIDs,
            version: 1,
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
        return try? JSONDecoder().decode(OnboardingReflectionResult.self, from: data)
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
