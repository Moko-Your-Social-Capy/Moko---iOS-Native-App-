//
//  Relax.swift
//  Moko
//
//  The calm-down tools: box breathing, guided breathing, grounding, imagery
//  and mirror reflection, plus their completion screens. Merged from the
//  former relaxScreens feature folder.
//

import AVFoundation
import Combine
import Foundation
import Lottie
import OSLog
import Observation
import Supabase
import SwiftData
import SwiftUI
import UIKit


// ==========================================================================
// MARK: - RelaxScreen
// ==========================================================================


/// The four guided sessions shown in the grid.
enum RelaxSession: String, CaseIterable, Identifiable {
    case boxBreathing
    case grounding
    case imagery
    case mirror

    var id: String { rawValue }

    var title: String {
        switch self {
        case .boxBreathing: return "Box Breathing"
        case .grounding:    return "Grounding"
        case .imagery:      return "Imagery"
        case .mirror:       return "Mirror"
        }
    }

    /// Short text on the grid card.
    var cardDescription: String {
        switch self {
        case .boxBreathing: return "Breathe in, hold, breathe out, and repeat slowly."
        case .grounding:    return "Use senses to focus on the present."
        case .imagery:      return "Breathing and guided imagery paired together"
        case .mirror:       return "Look at yourself kindly and breathe slowly."
        }
    }

    /// Longer text shown in the session sheet.
    var detailText: String {
        switch self {
        case .boxBreathing:
            return "Breathe in for 4 seconds, hold for 4 seconds. Breathe out for 4 seconds, hold for 4 seconds. Repeat this cycle for 2–3 minutes, breathing comfortably at your own pace."
        case .grounding:
            return "Notice 5 things you can see, 4 you can feel, 3 you can hear, 2 you can smell and 1 you can taste. Take your time with each one and breathe slowly."
        case .imagery:
            return "Close your eyes and picture a calm, safe place in detail. Breathe slowly as you explore what you see, hear and feel there."
        case .mirror:
            return "Look at yourself in the mirror and relax your face. Breathe slowly and steadily, and say something kind to yourself."
        }
    }

    /// Illustration name in Assets.xcassets. If it is missing, the icon behind it shows instead.
    var bannerImageName: String {
        switch self {
        case .boxBreathing: return "relax_box_breathing"
        case .grounding:    return "relax_grounding"
        case .imagery:      return "relax_imagery"
        case .mirror:       return "relax_mirror"
        }
    }

    /// Top and bottom colours of the sheet banner gradient.
    var bannerColors: (top: Color, bottom: Color) {
        switch self {
        case .boxBreathing:
            return (MokoScreenTheme.Colors.accentBlueTint, MokoScreenTheme.Colors.surfaceLavender)
        case .grounding:
            return (MokoScreenTheme.Colors.canvasTop, MokoScreenTheme.Colors.canvasBottom)
        case .imagery:
            return (MokoScreenTheme.Colors.surfaceWhite, MokoScreenTheme.Colors.canvasBottom)
        case .mirror:
            return (MokoScreenTheme.Colors.surfaceLavender, MokoScreenTheme.Colors.avatarFill)
        }
    }
}

/// Which bottom sheet is open. `Identifiable` lets us use `.sheet(item:)`.
private enum ActiveRelaxSheet: Identifiable {
    case breathing
    case session(RelaxSession)

    var id: String {
        switch self {
        case .breathing: return "breathing"
        case .session(let session): return "session-\(session.id)"
        }
    }
}

/// Every screen you can push from the Relax tab. They all share one NavigationStack.
enum RelaxRoute: Hashable {
    case breathing(Int)                 // minutes
    case boxBreathing(cycles: Int)      // cycles picked in the sheet, carried on the route
    case session(RelaxSession)
    case guideSession(ImageryGuide)
    case guideComplete(ImageryGuide)
    case mirrorPrep(camera: Bool)       // camera: true = front camera, false = real mirror
    case mirrorTimer(camera: Bool)
    case mirrorComplete(camera: Bool)
}

struct RelaxScreen: View {
    // Minutes for the Breathing timer (1–60).
    @State private var minutes: Int = 1
    // Cycles for Box Breathing, picked in its info sheet.
    @State private var boxBreathingCycles: Int = 2
    // The open bottom sheet, or nil when none is open.
    @State private var activeSheet: ActiveRelaxSheet?
    // Screens to push once the sheet has finished closing (see step 3 at the top).
    @State private var pendingBreathing = false
    @State private var pendingSessionNavigation: RelaxSession?
    // The stack of pushed screens. Appending pushes, removing pops.
    @State private var navigationPath: [RelaxRoute] = []
    // Imagery guides store. Created here and shared below with `.environment`.
    @State private var imageryStore = ImageryGuideStore()
    // Brief completion overlay shown on Relax home after an exercise finishes.
    @State private var homeCompletionTitle: String?
    // Shows placeholder cards while the guided content is loading.
    @State private var isLoading = true

    // Reads the user's text size so the grid can drop to one column for very large text.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let accent = MokoScreenTheme.Colors.dataVioletDeep
    private let ink = MokoScreenTheme.Colors.textTitle
    private let bodyText = MokoScreenTheme.Colors.textBody
    private let stepperFill = MokoScreenTheme.Colors.surfaceLavender

    private var gridColumns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: MokoScreenTheme.Space.gapCard),
            count: dynamicTypeSize.isAccessibilitySize ? 1 : 2
        )
    }

    /// Returns to Relax home and shows the brief completion overlay for one second.
    private func completeExercise(_ title: String) {
        navigationPath.removeAll()
        homeCompletionTitle = title
    }

    var body: some View {
        // `path:` lets us push and pop screens from code by editing `navigationPath`.
        NavigationStack(path: $navigationPath) {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    headerSection

                    if isLoading {
                        VStack(alignment: .leading, spacing: 14) {
                            Text("Breathing")
                                .mokoText(MokoScreenTheme.Typeface.title2)
                                .foregroundStyle(ink)

                            MokoSkeletonView(style: MokoScreenTheme.Typeface.body, lines: 2)
                                .padding(.horizontal, MokoScreenTheme.Space.page)

                            LazyVGrid(columns: gridColumns, spacing: MokoScreenTheme.Space.gapCard) {
                                ForEach(0..<2) { _ in
                                    VStack(alignment: .leading, spacing: 10) {
                                        MokoSkeletonView(style: MokoScreenTheme.Typeface.cardTitle, lines: 1)
                                            .frame(height: 20, alignment: .leading)
                                        MokoSkeletonView(style: MokoScreenTheme.Typeface.body, lines: 2)
                                            .frame(height: 40, alignment: .leading)
                                    }
                                    .padding(MokoScreenTheme.Space.cardHorizontal)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .mokoCard()
                                }
                            }
                            .padding(.horizontal, MokoScreenTheme.Space.page)
                        }
                    } else {
                        breathingCard
                            .padding(.horizontal, MokoScreenTheme.Space.page)

                        VStack(alignment: .leading, spacing: 14) {
                            Text("Guided Sessions")
                                .mokoText(MokoScreenTheme.Typeface.title2)
                                .foregroundStyle(ink)

                            LazyVGrid(columns: gridColumns, spacing: MokoScreenTheme.Space.gapCard) {
                                ForEach(RelaxSession.allCases) { session in
                                    sessionCard(session)
                                }
                            }
                        }
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                    }
                }
                .padding(.bottom, 24)
            }
            .task {
                isLoading = false
            }
            .background { MokoBackdrop() }
            // Same header style as the Overview, Quests and Quest Library tabs.
            .navigationTitle("Relax")
            .toolbar(.hidden, for: .navigationBar)
            // Opens whenever `activeSheet` is set. `onDismiss` runs after it has fully closed.
            .sheet(item: $activeSheet, onDismiss: pushPendingScreen) { sheet in
                Group {
                    switch sheet {
                    case .breathing:
                        breathingSheet
                            // Breathing sheet is compact – just the timer picker + steps.
                            .presentationDetents([.fraction(0.52)])
                    case .session(let session):
                        RelaxSessionSheet(
                            session: session,
                            boxBreathingCycles: $boxBreathingCycles,
                            onContinue: {
                                pendingSessionNavigation = session
                                activeSheet = nil
                            }
                        )
                        // Session sheets have a large banner image, so they need more room.
                        .presentationDetents([.fraction(0.80)])
                    }
                }
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
            }
            // Tells the stack which screen to build for each `RelaxRoute`.
            .navigationDestination(for: RelaxRoute.self) { route in
                routeDestination(route)
            }
            // Brief translucent completion overlay on Relax home after an exercise finishes.
            .overlay {
                if let homeCompletionTitle {
                    RelaxCompletionScreen(exerciseTitle: homeCompletionTitle) {
                        self.homeCompletionTitle = nil
                    }
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }
            }
        }
        .tint(accent)
        // Lets every Imagery screen read the same store with `@Environment(ImageryGuideStore.self)`.
        .environment(imageryStore)
    }

    // MARK: - Navigation

    /// Runs after a sheet closes. Pushes the screen the user asked for, if any.
    private func pushPendingScreen() {
        if pendingBreathing {
            pendingBreathing = false
            navigationPath.append(.breathing(minutes))
        }
        if let session = pendingSessionNavigation {
            pendingSessionNavigation = nil
            if session == .boxBreathing {
                // The picked cycle count travels on the route itself, so the session
                // always starts with exactly the number the sheet showed.
                navigationPath.append(.boxBreathing(cycles: boxBreathingCycles))
            } else {
                navigationPath.append(.session(session))
            }
        }
    }

    /// Builds the screen for one route.
    @ViewBuilder
    private func routeDestination(_ route: RelaxRoute) -> some View {
        switch route {
        case .breathing(let duration):
            BreathingSessionScreen(minutes: duration, onFinish: { completeExercise("Gentle Breathing") })

        case .boxBreathing(let cycles):
            BoxBreathingView(
                initialCycles: cycles,
                onComplete: { completeExercise("Box Breathing") }
            )

        case .session(let session):
            switch session {
            case .imagery:
                ImageryGuideListView { guide in
                    navigationPath.append(.guideSession(guide))
                }

            case .boxBreathing:
                // Box breathing is pushed via `.boxBreathing(cycles:)` above; kept only
                // so the switch stays exhaustive.
                BoxBreathingView(
                    initialCycles: boxBreathingCycles,
                    onComplete: { completeExercise("Box Breathing") }
                )

            case .grounding:
                GroundingExerciseScreen(onContinue: { completeExercise("Grounding Exercise") })

            case .mirror:
                MirrorReflectionScreen(onSelectOption: { option in
                    navigationPath.append(.mirrorPrep(camera: option == .camera))
                })
                .navigationBarTitleDisplayMode(.inline)
            }

        case .guideSession(let guide):
            GuideSessionView(guide: guide) {
                // Return to Relax home and show the completion overlay there.
                completeExercise(guide.title)
            }
            .navigationTitle(guide.title)
            .navigationBarTitleDisplayMode(.inline)

        case .guideComplete(let guide):
            // Legacy route; completion now shows on Relax home.
            Color.clear
                .onAppear { completeExercise(guide.title) }

        case .mirrorPrep(let camera):
            mirrorPrepDestination(camera: camera)
                .navigationBarTitleDisplayMode(.inline)

        case .mirrorTimer(let camera):
            Group {
                if camera {
                    CameraTimerScreen(
                        onContinue: { completeExercise("Mirror Reflection") }
                    )
                } else {
                    MirrorTimerScreen(
                        onContinue: { completeExercise("Mirror Reflection") }
                    )
                }
            }
            .navigationBarTitleDisplayMode(.inline)

        case .mirrorComplete:
            // Legacy route; completion now shows on Relax home.
            Color.clear
                .onAppear { completeExercise("Mirror Reflection") }
        }
    }

    /// The "get ready" checklist before the mirror timer. Text depends on camera vs mirror.
    @ViewBuilder
    private func mirrorPrepDestination(camera: Bool) -> some View {
        if camera {
            MirrorPrepScreen(
                title: "Get ready with your iPhone",
                listTitle: "Your setup",
                items: [
                    "Find a comfortable spot",
                    "Hold your phone comfortably",
                    "Look at yourself gently",
                    "Let go of judgement"
                ],
                onContinue: { navigationPath.append(.mirrorTimer(camera: true)) }
            ) { level in
                CameraPhoneHero(level: level)
                    .scaleEffect(0.72)
                    .frame(height: 230)
            }
        } else {
            MirrorPrepScreen(
                title: "Arrive in Front of Your Mirror",
                items: [
                    "Find a comfortable spot",
                    "Take a gentle breath",
                    "Look at yourself kindly",
                    "Let go of judgement"
                ],
                onContinue: { navigationPath.append(.mirrorTimer(camera: false)) }
            ) { level in
                MirrorHero(level: level)
                    .scaleEffect(0.72)
                    .frame(height: 220)
            }
        }
    }

    /// Goes back one screen.
    private func popRelaxRoute() {
        popRelaxRoutes(1)
    }

    /// Goes back `count` screens. If there are fewer, goes back to the Relax tab itself.
    private func popRelaxRoutes(_ count: Int) {
        if navigationPath.count >= count {
            navigationPath.removeLast(count)
        } else {
            navigationPath.removeAll()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        Text("Relax")
            .mokoText(MokoScreenTheme.Typeface.title1)
            .foregroundStyle(ink)
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .padding(.top, 14)
    }

    // MARK: - Breathing card

    private var breathingCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Tapping the title or text opens the breathing sheet.
            Button {
                activeSheet = .breathing
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        Text("Breathing")
                            .mokoText(MokoScreenTheme.Typeface.section)
                            .foregroundStyle(accent)

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(ink)
                    }

                    Text("Set your own meditation timer for a calmer mind")
                        .mokoText(MokoScreenTheme.Typeface.body)
                        .foregroundStyle(bodyText)
                        .lineSpacing(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: 240, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Makes the empty space inside the label tappable too.
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // The stepper sits outside the button above, so tapping + or − never opens the sheet.
            minutesStepper(style: MokoScreenTheme.Typeface.slider, labelWidth: 44)
                .padding(.top, 20)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottomTrailing) {
            BreathingDotsIcon(color: accent)
                .frame(width: 56, height: 56)
                .padding(20)
                .allowsHitTesting(false)   // decoration only: taps pass through it
        }
        .mokoCard()
    }

    /// The "−  5 min  +" control. Used on the card and in the breathing sheet.
    private func minutesStepper(style: MokoScreenTheme.TextStyle, labelWidth: CGFloat) -> some View {
        HStack(spacing: 18) {
            stepperButton(systemName: "minus", enabled: minutes > 1) {
                minutes = max(1, minutes - 1)
            }

            Text("\(minutes) min")
                .mokoText(style)
                .foregroundStyle(ink)
                .monospacedDigit()   // digits all the same width, so the text does not jump
                .frame(minWidth: labelWidth)

            stepperButton(systemName: "plus", enabled: minutes < 60) {
                minutes = min(60, minutes + 1)
            }
        }
    }

    private func stepperButton(systemName: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(enabled ? ink : MokoScreenTheme.Colors.textMuted)
                .frame(width: 44, height: 44)
                .background(Circle().fill(stepperFill))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(systemName == "minus" ? "Decrease minutes" : "Increase minutes")
    }

    // MARK: - Session card

    private func sessionCard(_ session: RelaxSession) -> some View {
        Button {
            activeSheet = .session(session)
        } label: {
            VStack(spacing: 0) {
                HStack {
                    Text(session.title)
                        .mokoText(MokoScreenTheme.Typeface.cardTitle)
                        .foregroundStyle(accent)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(ink)
                }

                Spacer(minLength: 8)

                RelaxSessionIcon(session: session, color: accent)
                    .frame(height: 44)

                Spacer(minLength: 8)

                Text(session.cardDescription)
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(bodyText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    // Lets the text wrap onto more lines instead of being cut off with "…".
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, minHeight: 190)
            .mokoCard()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Breathing sheet

    private var breathingSheet: some View {
        RelaxDetailSheet(
            title: "Breathing",
            subtitle: "Set your own meditation timer for a calmer mind",
            steps: ["Sit comfortably and relax your shoulders",
                    "Breathe in slowly through your nose",
                    "Breathe out gently and let go of tension"],
            buttonTitle: "Start",
            onStart: { pendingBreathing = true },
            extra: { minutesStepper(style: MokoScreenTheme.Typeface.cardTitle, labelWidth: 60) }
        )
    }
}

// MARK: - Breathing sheet layout

/// A sheet with a title, subtitle, a custom `extra` view (the timer stepper),
/// numbered steps and a primary action button.
/// `Extra` is generic so the caller can pass any view without `AnyView`.
struct RelaxDetailSheet<Extra: View>: View {
    let title: String
    let subtitle: String
    let steps: [String]
    let buttonTitle: String
    let onStart: () -> Void
    private let extra: Extra

    // Closes this sheet.
    @Environment(\.dismiss) private var dismiss

    private let accent = MokoScreenTheme.Colors.dataVioletDeep

    init(title: String,
         subtitle: String,
         steps: [String],
         buttonTitle: String,
         onStart: @escaping () -> Void,
         @ViewBuilder extra: () -> Extra) {
        self.title = title
        self.subtitle = subtitle
        self.steps = steps
        self.buttonTitle = buttonTitle
        self.onStart = onStart
        self.extra = extra()
    }

    var body: some View {
        // Not a ScrollView — the content fits the compact sheet, so we fill it evenly.
        VStack(spacing: 0) {

            // ── Title + subtitle ─────────────────────────────────────────────
            VStack(spacing: 6) {
                Text(title)
                    .mokoText(MokoScreenTheme.Typeface.title2)
                    .foregroundStyle(MokoScreenTheme.Colors.textTitle)

                Text(subtitle)
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, MokoScreenTheme.Space.page)
            }
            .padding(.top, 24)

            Spacer()

            // ── Basic Timer stepper (the "extra" slot) ───────────────────────
            extra

            Spacer()

            // ── Numbered instructions ────────────────────────────────────────
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        // Numbered circle badge.
                        Text("\(index + 1)")
                            .mokoText(MokoScreenTheme.Typeface.caption)
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(accent))
                        Text(step)
                            .mokoText(MokoScreenTheme.Typeface.body)
                            .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, MokoScreenTheme.Space.page)

            Spacer()

            // ── Continue / Start button ──────────────────────────────────────
            Button {
                onStart()
                dismiss()
            } label: {
                Text(buttonTitle)
                    .mokoText(MokoScreenTheme.Typeface.slider)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: MokoScreenTheme.Control.trackHeight)
                    .background(Capsule().fill(accent))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { MokoBackdrop() }
    }
}

// MARK: - Session sheet (illustration, text, Continue / Not now)

/// The sheet for a guided session. Box Breathing has its own sheet with a cycle picker.
struct RelaxSessionSheet: View {
    let session: RelaxSession
    // @Binding: the cycle count lives in RelaxScreen, so it survives the sheet closing.
    @Binding var boxBreathingCycles: Int
    var onContinue: () -> Void = {}

    // Closes this sheet.
    @Environment(\.dismiss) private var dismiss

    private let accent = MokoScreenTheme.Colors.dataVioletDeep

    var body: some View {
        Group {
            if session == .boxBreathing {
                BoxBreathingInfoView(
                    cycles: $boxBreathingCycles,
                    onContinue: onContinue,
                    onNotNow: { dismiss() }
                )
            } else {
                standardContent
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var standardContent: some View {
        ScrollView {
            VStack(spacing: 0) {
                banner

                Text(session.title)
                    .mokoText(MokoScreenTheme.Typeface.title2)
                    .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                    .padding(.top, 24)

                Text(session.detailText)
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(MokoScreenTheme.Colors.textBody)
                    .multilineTextAlignment(.center)
                    .lineSpacing(5)
                    .padding(.top, 14)
                    .padding(.horizontal, 28)

                Button(action: onContinue) {
                    Text("Continue")
                        .mokoText(MokoScreenTheme.Typeface.cardTitle)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(Capsule().fill(accent))
                }
                .buttonStyle(.plain)
                .padding(.top, 32)
                .padding(.horizontal, 28)

                Button {
                    dismiss()
                } label: {
                    Text("Not now")
                        .mokoText(MokoScreenTheme.Typeface.cardTitle)
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        // Only bounce when the content is taller than the sheet.
        .scrollBounceBehavior(.basedOnSize)
        .background { MokoBackdrop() }
        // Let the banner run up to the very top edge of the sheet.
        .ignoresSafeArea(edges: .top)
    }

    /// Gradient + icon, with the illustration on top. If the image is missing, the icon shows through.
    private var banner: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 280)
            .background {
                LinearGradient(
                    colors: [session.bannerColors.top, session.bannerColors.bottom],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .overlay {
                RelaxSessionIcon(session: session, color: accent.opacity(0.6), size: 96)
            }
            .overlay {
                Image(session.bannerImageName)
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
    }
}

// MARK: - Session icons

/// The icon for each session. Used on the grid card and in the sheet banner.
struct RelaxSessionIcon: View {
    let session: RelaxSession
    var color: Color
    var size: CGFloat = 38

    var body: some View {
        switch session {
        case .boxBreathing:
            BoxBreathingIcon(color: color)
                .scaleEffect(size / 38)   // the icon is drawn at 38 pt, so scale it to `size`
        case .grounding:
            symbol("5.square")
        case .imagery:
            symbol("photo.tv")
        case .mirror:
            symbol("person.crop.square")
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(color)
    }
}

/// A small rounded square inside corner brackets.
struct BoxBreathingIcon: View {
    var color: Color

    var body: some View {
        ZStack {
            Image(systemName: "viewfinder")
                .font(.system(size: 42, weight: .semibold))
                .foregroundStyle(color)

            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(color, lineWidth: 3)
                .frame(width: 20, height: 20)
        }
    }
}

/// One dot in the middle, a ring of 6 dots and an outer ring of 12 dots.
struct BreathingDotsIcon: View {
    var color: Color

    var body: some View {
        // GeometryReader gives us the space we have, so the pattern scales to any frame.
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            // The pattern was designed on an 80 x 80 grid. `unit` scales it to the real size.
            let unit = min(geo.size.width, geo.size.height) / 80

            ZStack {
                dot(size: 11 * unit, at: center)

                ForEach(0..<6, id: \.self) { i in
                    dot(size: 9 * unit, at: point(center: center, radius: 17 * unit, index: i, count: 6))
                }

                ForEach(0..<12, id: \.self) { i in
                    dot(size: (i % 2 == 0 ? 6.5 : 4.5) * unit,
                        at: point(center: center, radius: 33 * unit, index: i, count: 12))
                }
            }
        }
    }

    private func dot(size: CGFloat, at position: CGPoint) -> some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .position(position)
    }

    /// Point number `index` of `count` points spaced evenly on a circle, starting at the top.
    private func point(center: CGPoint, radius: CGFloat, index: Int, count: Int) -> CGPoint {
        let angle = (Double(index) / Double(count)) * 2 * .pi - .pi / 2
        return CGPoint(
            x: center.x + radius * CGFloat(cos(angle)),
            y: center.y + radius * CGFloat(sin(angle))
        )
    }
}

#Preview {
    RelaxScreen()
}

// ==========================================================================
// MARK: - BoxBreathingInfoView
// ==========================================================================


/// The "Box Breathing" intro card, shown inside a modal sheet.
struct BoxBreathingInfoView: View {
    // @Binding: the number lives in the parent screen. Changing it here changes it there.
    @Binding var cycles: Int
    var onContinue: () -> Void = {}
    var onNotNow: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // Illustration: matches the banner height used by the other session sheets
                Color.clear
                    .frame(height: 280)
                    .frame(maxWidth: .infinity)
                    .overlay(
                        Image("box_breathing_intro")
                            .resizable()
                            .scaledToFill()
                    )
                    .clipped()
                    .accessibilityHidden(true)

                Text("Box Breathing")
                    .mokoText(MokoScreenTheme.Typeface.title2)
                    .foregroundStyle(BBColor.titleBrown)
                    .padding(.top, 20)

                Text("Breathe in for 4 seconds, hold for 4 seconds.\nBreathe out for 4 seconds, hold for 4 seconds.\nRepeat this cycle at your own pace.")
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .lineSpacing(3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(BBColor.muted)
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 10)

                // Cycle counter: minus and plus keep the number between 1 and 20.
                HStack(spacing: 20) {
                    Button(action: { cycles = max(1, cycles - 1) }) {
                        Image(systemName: "minus")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(cycles > 1 ? BBColor.button : .gray)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(MokoScreenTheme.Colors.surfaceLavender))
                    }
                    .buttonStyle(.plain)
                    .disabled(cycles <= 1)
                    .accessibilityLabel("Decrease cycles")

                    VStack(spacing: 2) {
                        Text("\(cycles)")
                            .mokoText(MokoScreenTheme.Typeface.title2)
                            .foregroundStyle(BBColor.title)
                        Text(cycles == 1 ? "Cycle" : "Cycles")
                            .mokoText(MokoScreenTheme.Typeface.caption)
                            .foregroundStyle(BBColor.subtitle)
                    }
                    .frame(minWidth: 70)

                    Button(action: { cycles = min(20, cycles + 1) }) {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(cycles < 20 ? BBColor.button : .gray)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(MokoScreenTheme.Colors.surfaceLavender))
                    }
                    .buttonStyle(.plain)
                    .disabled(cycles >= 20)
                    .accessibilityLabel("Increase cycles")
                }
                .padding(.top, 16)

                Button(action: onContinue) {
                    Text("Continue")
                        .mokoText(MokoScreenTheme.Typeface.cardTitle)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(Capsule().fill(BBColor.button))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.top, 20)

                Button(action: onNotNow) {
                    Text("Not now")
                        .mokoText(MokoScreenTheme.Typeface.cardTitle)
                        .foregroundStyle(BBColor.button)
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity)
        }
        // Only bounce when the content is taller than the sheet.
        .scrollBounceBehavior(.basedOnSize)
        .background { MokoBackdrop() }
        .ignoresSafeArea(edges: .top)
    }
}

#Preview {
    BoxBreathingInfoView(cycles: .constant(1))
}

// ==========================================================================
// MARK: - BoxBreathingView
// ==========================================================================


/// Box Breathing colours, shared with `BoxBreathingInfoView`.
enum BBColor {
    static let button     = MokoScreenTheme.Colors.dataVioletDeep   // buttons
    static let dark       = MokoScreenTheme.Colors.dataVioletDeep   // corner dots + filled box edges
    static let track      = MokoScreenTheme.Colors.surfaceLavender  // the empty box edges and arc
    static let title      = MokoScreenTheme.Colors.textTitle
    static let subtitle   = MokoScreenTheme.Colors.textMuted
    static let muted      = MokoScreenTheme.Colors.textBody
    static let titleBrown = MokoScreenTheme.Colors.textTitle
}

/// Where the session is right now.
private enum SessionState: Equatable {
    case idle        // Start screen
    case running
    case paused
    case finishing   // the short moment after the last phase, timer shows 0:00
    case complete    // "You did it!"
}

/// The four parts of one breath. The raw value (0–3) is also the box side that fills.
private enum BreathPhase: Int {
    case inhale, holdFull, exhale, holdEmpty

    var title: String {
        switch self {
        case .inhale: return "Inhale"
        case .exhale: return "Exhale"
        case .holdFull, .holdEmpty: return "Hold"
        }
    }
}

/// Corner positions of the box, measured from the Figma (inside a 245 x 238.4 frame).
private enum BoxGeometry {
    static let size = CGSize(width: 245, height: 238.4)
    static let topLeft     = CGPoint(x: 13.6,  y: 13.6)
    static let topRight    = CGPoint(x: 231.4, y: 13.6)
    static let bottomRight = CGPoint(x: 231.4, y: 224.8)
    static let bottomLeft  = CGPoint(x: 13.6,  y: 224.8)
}

/// One straight side of the box. Being a Shape lets us use `.trim` to fill it gradually.
private struct Edge: Shape {
    let from: CGPoint
    let to: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        return path
    }
}

// MARK: - The screen

struct BoxBreathingView: View {
    // How many full boxes (cycles) to do. Chosen on the info sheet.
    let initialCycles: Int
    // Runs when the user taps "Complete" on the done screen.
    var onComplete: () -> Void = {}

    init(initialCycles: Int = 2, onComplete: @escaping () -> Void = {}) {
        self.initialCycles = initialCycles
        self.onComplete = onComplete
    }

    // Tells us when the app goes to the background, so we can pause.
    @Environment(\.scenePhase) private var scenePhase
    // The SwiftData database. Used to save the finished session.
    @Environment(\.modelContext) private var modelContext

    @State private var state: SessionState = .idle
    @State private var elapsed: TimeInterval = 0          // seconds since the session began
    @State private var elapsedAtResume: TimeInterval = 0  // elapsed when the current run started
    @State private var resumeDate: Date?                  // when the current run started

    // Seconds per phase. One cycle = 4 phases = 16 s.
    private let phaseLength: TimeInterval = 4
    private var cycleLength: TimeInterval { phaseLength * 4 }
    private var totalLength: TimeInterval { cycleLength * Double(initialCycles) }

    // MARK: Values worked out from `elapsed`

    /// Which phase we are in, counted from the very start (0, 1, 2, ...).
    private var stepIndex: Int {
        min(Int(elapsed / phaseLength), initialCycles * 4 - 1)
    }

    private var phase: BreathPhase {
        BreathPhase(rawValue: stepIndex % 4) ?? .inhale
    }

    /// 1-based index of the cycle currently in progress (clamped to initialCycles).
    private var currentCycle: Int {
        guard state == .running || state == .paused || state == .finishing else { return 1 }
        return min(Int(elapsed / cycleLength) + 1, initialCycles)
    }

    /// How full one side of the box is, from 0 (empty) to 1 (full).
    private func sideProgress(_ side: Int) -> CGFloat {
        if state == .finishing { return 1 }
        let inCycle = elapsed.truncatingRemainder(dividingBy: cycleLength) / phaseLength
        return CGFloat(min(max(inCycle - Double(side), 0), 1))
    }

    /// Seconds left in the current phase, e.g. "0:03".
    private var timeString: String {
        switch state {
        case .idle, .finishing, .complete:
            return "0:00"
        case .running, .paused:
            let intoPhase = elapsed.truncatingRemainder(dividingBy: phaseLength)
            let secondsLeft = Int((phaseLength - intoPhase).rounded(.up))
            return String(format: "0:%02d", secondsLeft)
        }
    }

    private var cyclesText: String {
        initialCycles == 1 ? "1 cycle" : "\(initialCycles) cycles"
    }

    // MARK: Body

    @State private var didFinish = false

    var body: some View {
        ZStack {
            MokoBackdrop()
            breathingContent
        }
        .navigationBarTitleDisplayMode(.inline)
        // Immersive session: keep the tab bar out of the way.
        .toolbar(.hidden, for: .tabBar)
        // Restarts every time `state` changes. See `runClock()`.
        .task(id: state) { await runClock() }
        // If the app leaves the screen (phone call, home button), pause the session.
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active && state == .running { pause() }
        }
        // Return to Relax home once; completion overlay is shown there (single animation).
        .onChange(of: state) { _, newValue in
            guard newValue == .complete, !didFinish else { return }
            didFinish = true
            onComplete()
        }
        // A light buzz at the start of each new phase.
        .sensoryFeedback(trigger: stepIndex) { old, new in
            (state == .running && new > old) ? .impact(weight: .light) : nil
        }
        // A "success" buzz when the session is done.
        .sensoryFeedback(trigger: state) { _, new in
            new == .complete ? .success : nil
        }
    }

    // MARK: Start / running / paused screen

    private var breathingContent: some View {
        VStack(spacing: 0) {
            header
                .padding(.top, 12)

            boxView
                .padding(.top, 28)

            phaseLabel
                .padding(.top, 20)

            timerArc
                .padding(.top, 28)

            Spacer(minLength: 12)

            controls
                .padding(.bottom, 19)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Box Breathing")
                .mokoText(MokoScreenTheme.Typeface.title1)
                .foregroundStyle(BBColor.titleBrown)
                .padding(.horizontal, MokoScreenTheme.Space.page)

            HStack {
                Text(cyclesText)
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(BBColor.muted)

                Spacer()

                // Cycle counter — only visible once the session has started
                if state == .running || state == .paused || state == .finishing {
                    Text("Cycle \(currentCycle) of \(initialCycles)")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(BBColor.muted)
                        .monospacedDigit()
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .animation(.easeInOut(duration: 0.25), value: state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The box: 4 grey sides, 4 coloured sides on top that fill with `.trim`, and 4 corner dots.
    private var boxView: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { side in
                edge(side)
                    .stroke(BBColor.track, style: StrokeStyle(lineWidth: 9))
            }
            ForEach(0..<4, id: \.self) { side in
                edge(side)
                    .trim(from: 0, to: sideProgress(side))
                    .stroke(BBColor.dark, style: StrokeStyle(lineWidth: 9))
            }
            ForEach(0..<4, id: \.self) { corner in
                Circle()
                    .fill(BBColor.dark)
                    .frame(width: 27.2, height: 27.2)
                    .position(cornerPoint(corner))
            }
        }
        .frame(width: BoxGeometry.size.width, height: BoxGeometry.size.height)
        .accessibilityHidden(true)
    }

    /// Side 0 is the top, then right, bottom and left (clockwise).
    private func edge(_ side: Int) -> Edge {
        switch side {
        case 0:  return Edge(from: BoxGeometry.topLeft,     to: BoxGeometry.topRight)
        case 1:  return Edge(from: BoxGeometry.topRight,    to: BoxGeometry.bottomRight)
        case 2:  return Edge(from: BoxGeometry.bottomRight, to: BoxGeometry.bottomLeft)
        default: return Edge(from: BoxGeometry.bottomLeft,  to: BoxGeometry.topLeft)
        }
    }

    private func cornerPoint(_ corner: Int) -> CGPoint {
        [BoxGeometry.topLeft, BoxGeometry.topRight,
         BoxGeometry.bottomRight, BoxGeometry.bottomLeft][corner]
    }

    private var phaseLabel: some View {
        VStack(spacing: 0) {
            Text(phase.title)
                .mokoText(MokoScreenTheme.Typeface.title1)
                .tracking(-0.5)
                .foregroundStyle(BBColor.titleBrown)

            Text("For \(Int(phaseLength)) Seconds")
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(BBColor.subtitle)
                .opacity(state == .idle ? 0 : 1)
        }
        .accessibilityElement(children: .combine)
    }

    /// A half circle with the countdown under it.
    private var timerArc: some View {
        Circle()
            .trim(from: 0.5, to: 1)
            .stroke(BBColor.track, lineWidth: 5)
            .frame(width: 195, height: 195)
            .frame(width: 200, height: 100, alignment: .top)
            .overlay(alignment: .bottom) {
                Text(timeString)
                    .mokoText(MokoScreenTheme.Typeface.numeral)
                    .monospacedDigit()
                    .foregroundStyle(MokoScreenTheme.Colors.dataNumeral)
            }
    }

    /// The buttons change with the state: Start, or Pause/Resume + Reset.
    @ViewBuilder
    private var controls: some View {
        switch state {
        case .idle:
            BreathingPillButton(title: "Start", action: start)
                .padding(.horizontal, MokoScreenTheme.Space.page)

        case .running, .paused, .finishing:
            HStack {
                RoundIconButton(
                    systemName: state == .paused ? "play.fill" : "pause.fill",
                    label: state == .paused ? "Resume" : "Pause",
                    action: togglePause
                )
                Spacer(minLength: 0)
                RoundIconButton(systemName: "clock.arrow.circlepath", label: "Reset", action: reset)
            }
            .frame(width: 280)
            .disabled(state == .finishing)

        case .complete:
            EmptyView()
        }
    }

    // The shared completion screen with box-breathing-specific content.
    // RelaxCompletionScreen plays the GPay sound automatically on appear.
    private var completeContent: some View {
        RelaxCompletionScreen(
            exerciseTitle: "Box Breathing",
            onContinue: onComplete
        )
    }

    // MARK: Clock

    /// Runs inside `.task(id: state)`. SwiftUI cancels it when `state` changes.
    private func runClock() async {
        switch state {
        case .running:
            // About 30 updates a second keeps the box filling smoothly.
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                tick()
            }
        case .finishing:
            // Show 0:00 and the full box for a moment, then the done screen.
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) { state = .complete }
            // Save the session so it shows up in Insights and achievements.
            modelContext.logCalmDown("Box Breathing", seconds: totalLength)
        default:
            break
        }
    }

    /// Works out `elapsed` from the real clock, so pauses and slow frames never drift.
    private func tick() {
        guard state == .running, let began = resumeDate else { return }
        let now = elapsedAtResume + Date().timeIntervalSince(began)
        if now >= totalLength {
            elapsed = totalLength
            state = .finishing
        } else {
            elapsed = now
        }
    }

    // MARK: Buttons

    private func start() {
        elapsed = 0
        elapsedAtResume = 0
        resumeDate = Date()
        state = .running
    }

    private func pause() {
        // Update `elapsed` one last time so we resume from the exact spot.
        tick()
        if state == .running { state = .paused }
    }

    private func resume() {
        elapsedAtResume = elapsed
        resumeDate = Date()
        state = .running
    }

    private func togglePause() {
        state == .running ? pause() : resume()
    }

    private func reset() {
        elapsed = 0
        elapsedAtResume = 0
        resumeDate = nil
        withAnimation(.easeInOut(duration: 0.3)) { state = .idle }
    }
}

/// The big rounded "Start" / "Complete" button.
private struct BreathingPillButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .mokoText(MokoScreenTheme.Typeface.section)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 63)
                .background(Capsule().fill(BBColor.button))
        }
        .buttonStyle(.plain)
    }
}

/// A round button with an icon (pause, play, reset).
private struct RoundIconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 63, height: 63)
                .background(Circle().fill(BBColor.button))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

#Preview {
    NavigationStack { BoxBreathingView() }
}

// ==========================================================================
// MARK: - Breathingsessionscreen
// ==========================================================================


struct BreathingSessionScreen: View {
    let minutes: Int
    // Runs when the user taps Complete. If nil, the screen just closes itself.
    var onFinish: (() -> Void)? = nil

    // Closes this screen (used when there is no `onFinish`).
    @Environment(\.dismiss) private var dismiss
    // The SwiftData database. Used to save the finished session.
    @Environment(\.modelContext) private var modelContext
    // The phone setting "Reduce Motion". If it is on, the mascot stays still.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    fileprivate enum RunState {
        case idle, running, paused, completed
    }

    @State private var runState: RunState
    // Seconds of breathing done so far (pauses not counted).
    @State private var elapsed: TimeInterval = 0

    // One breath = 4 s in + 6 s out.
    private let inhaleDuration: TimeInterval = 4
    private let exhaleDuration: TimeInterval = 6

    private let accent = MokoScreenTheme.Colors.dataVioletDeep
    private let bodyText = MokoScreenTheme.Colors.textBody
    private let mist = MokoScreenTheme.Colors.surfaceLavender

    /// `previewCompleted` is only for the Xcode preview of the done screen.
    init(minutes: Int, onFinish: (() -> Void)? = nil, previewCompleted: Bool = false) {
        self.minutes = max(1, minutes)
        self.onFinish = onFinish
        // `_runState` is the @State wrapper itself. This is how you give @State a starting value in init.
        _runState = State(initialValue: previewCompleted ? .completed : .idle)
    }

    // MARK: - Values worked out from `elapsed`

    private var total: TimeInterval { TimeInterval(minutes * 60) }
    private var cycle: TimeInterval { inhaleDuration + exhaleDuration }
    /// 0 at the start, 1 at the end. Drives the ring.
    private var progress: Double { min(1, elapsed / total) }

    private var remainingSeconds: Int { max(0, Int(ceil(total - elapsed))) }
    /// Time left, e.g. "4:59".
    private var timeText: String {
        String(format: "%d:%02d", remainingSeconds / 60, remainingSeconds % 60)
    }

    /// True during the first 4 seconds of every 10-second breath.
    private var isInhaling: Bool {
        elapsed.truncatingRemainder(dividingBy: cycle) < inhaleDuration
    }

    /// How big the mascot is right now: it grows while you breathe in
    /// and shrinks while you breathe out.
    /// It is worked out from the session clock, so pause, resume and reset
    /// always line up with the timer.
    private var breathScale: CGFloat {
        guard !reduceMotion else { return 1 }
        // Where we are inside one inhale + exhale loop, in seconds.
        let phase = elapsed.truncatingRemainder(dividingBy: cycle)
        // 0 → 1 while breathing in, 1 → 0 while breathing out.
        let fraction = isInhaling ? phase / inhaleDuration : 1 - (phase - inhaleDuration) / exhaleDuration
        // The cosine curve makes the size change start and end gently, like real breath.
        let eased = (1 - cos(.pi * fraction)) / 2
        return 0.94 + 0.06 * CGFloat(eased)
    }

    private var phaseTitle: String {
        switch runState {
        case .idle:      return "Ready"
        case .running:   return isInhaling ? "Inhale" : "Exhale"
        case .paused:    return "Paused"
        case .completed: return "Well done"
        }
    }

    private var phaseHint: String {
        switch runState {
        case .idle:      return "Find a comfortable position, then press start"
        case .running:   return isInhaling ? "Breathe in slowly through your nose" : "Let it out gently through your mouth"
        case .paused:    return "Take a moment. Resume when you're ready"
        case .completed: return "You breathed mindfully for \(minutes) min"
        }
    }

    // MARK: - Body

    @State private var didFinish = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 12)
            breathingFocus
            Spacer(minLength: 12)
        }
        .padding(.horizontal, MokoScreenTheme.Space.page)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MokoBackdrop())
        // Pins the timer card to the bottom, above the home indicator.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomPanel
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        // Immersive session: keep the tab bar out of the way.
        .toolbar(.hidden, for: .tabBar)
        // Restarts every time `runState` changes. See `runClock()`.
        .task(id: runState) { await runClock() }
        // Return to Relax home once; completion overlay is shown there (single animation).
        .onChange(of: runState) { _, newValue in
            guard newValue == .completed, !didFinish else { return }
            didFinish = true
            if let onFinish { onFinish() } else { dismiss() }
        }
        // A buzz on start, pause/resume, and a "success" buzz when done.
        .sensoryFeedback(trigger: runState) { oldState, newState in
            switch (oldState, newState) {
            case (_, .completed): return .success
            case (.idle, .running): return .impact(weight: .medium)
            default: return .impact(weight: .light)
            }
        }
    }

    /// The mascot inside the progress ring, with the phase text under it.
    private var breathingFocus: some View {
        VStack(spacing: 10) {
            ZStack {
                if runState == .completed {
                    MokoCompletionAnimation(ringDiameter: 190)
                        .transition(.opacity)
                } else {
                    // Soft disc behind the mascot.
                    Circle()
                        .fill(mist.opacity(0.58))
                        .frame(width: 250, height: 250)
                    // Empty ring track.
                    Circle()
                        .stroke(accent.opacity(0.12), lineWidth: 5)
                        .frame(width: 270, height: 270)

                    // Filled part of the ring. `.trim` draws only 0…progress of the circle,
                    // and the -90° turn makes it start at 12 o'clock instead of 3 o'clock.
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .frame(width: 270, height: 270)
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 1.0 / 30.0), value: progress)
                        .accessibilityLabel("Session progress, \(Int(progress * 100)) percent")

                    // Brick breathing Lottie animates gently between inhale/exhale in the circle.
                    Image("MokoMascot")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 200, height: 200)
                        // Grows from the feet up, so the mascot looks like it is filling with air.
                        .scaleEffect(breathScale, anchor: .bottom)
                        .animation(
                            isInhaling
                                ? .easeInOut(duration: inhaleDuration)
                                : .easeInOut(duration: exhaleDuration),
                            value: breathScale
                        )
                        .accessibilityHidden(true)
                        // Tapping the mascot starts, pauses or resumes the timer.
                        .overlay {
                            Button(action: toggleMascotPlayback) {
                                Color.clear
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(mascotAccessibilityLabel)
                            .accessibilityHint("Starts the breathing timer, or pauses and resumes it")
                        }
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityLabel(runState == .completed ? "Breathing session complete" : "Moko breathing animation")

            Text(phaseTitle)
                .mokoText(MokoScreenTheme.Typeface.title1)
                .foregroundStyle(accent)
                // Fade between "Inhale" and "Exhale" instead of snapping.
                .contentTransition(.opacity)

            Text(phaseHint)
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(bodyText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .animation(.easeInOut(duration: 0.25), value: phaseTitle)
    }

    // MARK: - Bottom panel (timer + controls)

    private var bottomPanel: some View {
        VStack(spacing: 14) {
            if runState != .completed {
                Text(timeText)
                    .mokoText(MokoScreenTheme.Typeface.numeral)
                    .monospacedDigit()   // digits all the same width, so the text does not jump
                    .foregroundStyle(accent)
            }
            controls
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .mokoCard()
        .padding(.horizontal, MokoScreenTheme.Space.page)
        .padding(.bottom, 8)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Gentle Breathing")
                .mokoText(MokoScreenTheme.Typeface.title1)
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)

            Text("Set your own meditation timer for a calmer mind")
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(bodyText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Controls

    /// The buttons change with the state: Start, Reset + Pause/Play, or Complete.
    private var controls: some View {
        Group {
            switch runState {
            case .idle:
                primaryButton("Start", action: start)

            case .running, .paused:
                HStack {
                    circleButton(systemName: "arrow.counterclockwise", label: "Reset", action: reset)
                    Spacer()
                    circleButton(
                        systemName: runState == .running ? "pause.fill" : "play.fill",
                        label: runState == .running ? "Pause" : "Resume",
                        action: togglePause
                    )
                }
                .padding(.horizontal, 12)

            case .completed:
                primaryButton("Complete") {
                    if let onFinish {
                        onFinish()
                    } else {
                        dismiss()
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .animation(.easeInOut(duration: 0.2), value: runState)
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(accent))
        }
        .buttonStyle(.plain)
    }

    private func circleButton(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(Circle().fill(accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // VoiceOver reads this instead of the icon name.
        .accessibilityLabel(label)
    }

    // MARK: - Clock

    /// Runs inside `.task(id: runState)`. SwiftUI cancels it when `runState` changes.
    private func runClock() async {
        guard runState == .running else { return }
        var lastTick = Date()
        // About 30 updates a second keeps the ring and the mascot smooth.
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(33))
            // Paused or reset while we slept: do not add that time.
            guard !Task.isCancelled else { return }
            let now = Date()
            // Add the real time that passed, so slow frames never make the timer drift.
            advance(by: now.timeIntervalSince(lastTick))
            lastTick = now
        }
    }

    private func advance(by seconds: TimeInterval) {
        elapsed += seconds
        if elapsed >= total {
            elapsed = total
            runState = .completed
            // Save the session so it shows up in Insights and achievements.
            modelContext.logCalmDown("Gentle Breathing", seconds: total)
        }
    }

    // MARK: - Buttons

    private func start() {
        elapsed = 0
        runState = .running
    }

    private func togglePause() {
        runState = (runState == .running) ? .paused : .running
    }

    private func reset() {
        elapsed = 0
        runState = .idle
    }

    private func toggleMascotPlayback() {
        switch runState {
        case .idle:
            start()
        case .running, .paused:
            togglePause()
        case .completed:
            break
        }
    }

    private var mascotAccessibilityLabel: String {
        switch runState {
        case .idle: return "Start breathing session"
        case .running: return "Pause breathing session"
        case .paused: return "Resume breathing session"
        case .completed: return "Breathing session complete"
        }
    }
}

#Preview("Idle") {
    NavigationStack { BreathingSessionScreen(minutes: 1) }
}

#Preview("Completed") {
    NavigationStack { BreathingSessionScreen(minutes: 1, previewCompleted: true) }
}

// ==========================================================================
// MARK: - GroundingExerciseScreen
// ==========================================================================


struct GroundingExerciseScreen: View {
    // Runs when the user taps "Complete" on the done screen.
    var onContinue: () -> Void = {}

    // Which of the 5 steps is showing (0 = "See", 4 = "Taste").
    @State private var currentStepIndex = 0
    // The numbers picked in the current step, e.g. [1, 2, 3].
    @State private var selectedNumbers: Set<Int> = []
    // True once the last step is finished. Swaps in the done screen.
    @State private var isCompleted = false
    // Stopwatch start. @State keeps the first value, so it is set once when the screen opens.
    @State private var startDate = Date()

    // The SwiftData database. Used to save the finished session.
    @Environment(\.modelContext) private var modelContext

    // MARK: - Colors

    private let accent = MokoScreenTheme.Colors.dataVioletDeep
    private let track = MokoScreenTheme.Colors.surfaceLavender
    private let ink = MokoScreenTheme.Colors.textTitle
    private let bodyText = MokoScreenTheme.Colors.textBody

    // MARK: - Steps

    private struct GroundingStep {
        let number: Int
        let title: String
        let instruction: String
        let examples: String
    }

    private let steps: [GroundingStep] = [
        GroundingStep(
            number: 5,
            title: "See",
            instruction: "Notice five things you can see around you.",
            examples: "Look for colors, shapes, light, shadows, or objects nearby."
        ),
        GroundingStep(
            number: 4,
            title: "Touch",
            instruction: "Notice four things you can physically feel.",
            examples: "Feel your feet on the floor, your clothes, or the chair beneath you."
        ),
        GroundingStep(
            number: 3,
            title: "Hear",
            instruction: "Notice three things you can hear.",
            examples: "Listen for voices, distant traffic, a fan, or birds outside."
        ),
        GroundingStep(
            number: 2,
            title: "Smell",
            instruction: "Notice two things you can smell.",
            examples: "Notice the air around you, the scent of your surroundings, or your clothing."
        ),
        GroundingStep(
            number: 1,
            title: "Taste",
            instruction: "Notice one thing you can taste.",
            examples: "Notice the taste in your mouth. You can take a gentle breath and pay attention to the sensation."
        )
    ]

    private var currentStep: GroundingStep {
        steps[currentStepIndex]
    }

    private var isLastStep: Bool {
        currentStepIndex == steps.count - 1
    }

    private var isCurrentStepComplete: Bool {
        selectedNumbers.count == currentStep.number
    }

    /// The only number that can be added right now: "how many are picked, plus one".
    private var nextNumber: Int {
        selectedNumbers.count + 1
    }

    private func isSelected(_ number: Int) -> Bool {
        selectedNumbers.contains(number)
    }

    /// Tappable = the next number in order, or the last picked one (to undo a mis-tap).
    private func isAvailable(_ number: Int) -> Bool {
        number == nextNumber || number == selectedNumbers.count
    }

    // Used for step changes. `withAnimation(stepAnimation)` animates everything that changes.
    private let stepAnimation = Animation.easeInOut(duration: 0.25)

    // MARK: - Body

    @State private var didFinish = false

    var body: some View {
        ZStack {
            MokoBackdrop()
            exerciseScreen
        }
        .navigationBarTitleDisplayMode(.inline)
        // Immersive session: keep the tab bar out of the way.
        .toolbar(.hidden, for: .tabBar)
        // Return to Relax home once; completion overlay is shown there (single animation).
        .onChange(of: isCompleted) { _, newValue in
            guard newValue, !didFinish else { return }
            didFinish = true
            onContinue()
        }
    }

    // MARK: - Exercise screen

    private var exerciseScreen: some View {
        ScrollView {
            VStack(spacing: 0) {
                pill("Step \(currentStepIndex + 1) of \(steps.count)")
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 8)

                header
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 18)

                progressBars
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 24)

                Spacer(minLength: 4)

                sensoryContent
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .offset(y: -16)

                everydayAnchorsCard
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 1)

                numberButtons
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 24)

                Spacer(minLength: 20)

                continueButton
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.bottom, 28)
            }
        }
        // Only bounce when the content is taller than the screen.
        .scrollBounceBehavior(.basedOnSize)
    }

    /// The small rounded label in the top-right corner ("Step 2 of 5", "Complete").
    private func pill(_ text: String) -> some View {
        HStack {
            Spacer()

            Text(text)
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(accent)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(Capsule().fill(track.opacity(0.7)))
                // Digits roll up/down instead of snapping when the step changes.
                .contentTransition(.numericText())
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Grounding Exercise")
                .mokoText(MokoScreenTheme.Typeface.title1)
                .foregroundStyle(ink)

            Text("5-4-3-2-1 sensory reset")
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(bodyText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Five short bars. The ones up to the current step are filled.
    private var progressBars: some View {
        HStack(spacing: 6) {
            ForEach(steps.indices, id: \.self) { index in
                Capsule()
                    .fill(index <= currentStepIndex ? accent : track)
                    .frame(height: 5)
            }
        }
    }

    /// Big number, the sense ("See") and the instruction.
    private var sensoryContent: some View {
        VStack(spacing: 12) {
            numberCircle

            // Minimum heights keep the layout from jumping between steps.
            Text(currentStep.title)
                .mokoText(MokoScreenTheme.Typeface.title1)
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 34)

            Text(currentStep.instruction)
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(bodyText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .top)
        }
        .frame(maxWidth: .infinity)
        // Fade the text when it changes instead of snapping.
        .contentTransition(.opacity)
    }

    private var numberCircle: some View {
        ZStack {
            Circle()
                .fill(track.opacity(0.65))
                .frame(width: 140, height: 140)

            Circle()
                .fill(accent)
                .frame(width: 100, height: 100)

            Text("\(currentStep.number)")
                .mokoText(MokoScreenTheme.Typeface.numeral)
                .foregroundStyle(MokoScreenTheme.Colors.surfaceWhite)
                .contentTransition(.numericText())
        }
        .frame(width: 160, height: 160)
        .padding(.top, 15)
    }

    /// Card with example ideas for the current sense.
    private var everydayAnchorsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "leaf")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accent)

                Text("Everyday anchors")
                    .mokoText(MokoScreenTheme.Typeface.slider)
                    .foregroundStyle(ink)
            }

            Text(currentStep.examples)
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(bodyText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MokoScreenTheme.Space.cardHorizontal)
        .mokoCard()
    }

    // MARK: - Number buttons

    private var numberButtons: some View {
        VStack(alignment: .center, spacing: 12) {
            Text("Choose each one as you notice it")
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(bodyText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                ForEach(1...currentStep.number, id: \.self) { number in
                    numberButton(number)
                }
            }
            .frame(height: 48)
        }
        .frame(maxWidth: .infinity)
    }

    private func numberButton(_ number: Int) -> some View {
        let picked = isSelected(number)
        let shape = RoundedRectangle(cornerRadius: 14)

        return Button {
            selectNumber(number)
        } label: {
            Text("\(number)")
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(picked ? .white : accent)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(shape.fill(picked ? accent : .white))
                .overlay(shape.stroke(picked ? accent : track, lineWidth: 1))
                // Numbers further ahead are dimmed so the next one stands out.
                // We do not use `.disabled`: SwiftUI would also dim the picked ones.
                // `selectNumber` ignores out-of-order taps anyway.
                .opacity(picked || isAvailable(number) ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private var continueButton: some View {
        Button(action: advanceStep) {
            Text(isLastStep ? "Finish" : "Continue")
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(isCurrentStepComplete ? accent : accent.opacity(0.35)))
        }
        .buttonStyle(.plain)
        .disabled(!isCurrentStepComplete)
        .animation(stepAnimation, value: isCurrentStepComplete)
    }

    // MARK: - Done screen

    // The shared completion screen with grounding-specific content.
    // RelaxCompletionScreen plays the GPay sound automatically on appear.
    private var completionScreen: some View {
        RelaxCompletionScreen(
            exerciseTitle: "Grounding Exercise",
            onContinue: onContinue
        )
    }

    // MARK: - Actions

    /// Adds the next number, removes the last picked one, and ignores anything else.
    private func selectNumber(_ number: Int) {
        withAnimation(.easeInOut(duration: 0.15)) {
            if number == nextNumber {
                selectedNumbers.insert(number)
            } else if number == selectedNumbers.count {
                selectedNumbers.remove(number)
            }
        }
    }

    /// Continue / Finish: go to the next step, or save and show the done screen.
    private func advanceStep() {
        guard isCurrentStepComplete else { return }

        if isLastStep {
            logSession()
            withAnimation(.spring(response: 0.55, dampingFraction: 0.72)) {
                isCompleted = true
            }
        } else {
            withAnimation(stepAnimation) {
                currentStepIndex += 1
                selectedNumbers.removeAll()
            }
        }
    }

    /// Saves the time from opening the screen until finishing as one calm-down record.
    private func logSession() {
        guard !isCompleted else { return }   // never save twice
        let seconds = Date().timeIntervalSince(startDate)
        modelContext.logCalmDown("Grounding Exercise", seconds: seconds)
    }
}

#Preview {
    GroundingExerciseScreen()
        .modelContainer(for: CalmDownModel.self, inMemory: true)
}

// ==========================================================================
// MARK: - ImageryGuide
// ==========================================================================


// MARK: - Guide

/// One card in the Relax > Imagery guide list. Rows live in the
/// `imagery_guides` table in Supabase.
nonisolated struct ImageryGuide: Identifiable, Hashable, Decodable {
    let id: String
    let title: String
    let description: String
    /// Matches a row in `imagery_guide_tags`, used by the filter chips.
    let tag: String
    /// SF Symbol name.
    let icon: String
    let detailText: String
    /// Public URL in the `imagery-guide` Supabase Storage bucket.
    let imageURL: String?
    /// Public URL in the `imagery-guide` Supabase Storage bucket for the
    /// looping ambient background music of this session.
    let audioURL: String?
    /// Nudges the full-screen photo left (-) or right (+) to match the design.
    let imageShift: Double
    /// Zooms the full-screen photo in from the top edge to match the design.
    let imageScale: Double
    /// Instructions shown in order while the timer runs.
    let steps: [String]
    let completionText: String
    let durationSeconds: Int
    /// Short duration shown on the card, for example "2 min".
    let durationLabel: String

    var completionMessage: String { completionText }
    var sessionSteps: [String] { steps }

    var artworkURL: URL? {
        guard let imageURL else { return nil }
        return URL(string: imageURL)
    }

    var sessionImageShift: CGFloat { CGFloat(imageShift) }
    var sessionImageScale: CGFloat { CGFloat(imageScale) }

    var sessionAudioURL: URL? {
        guard let audioURL else { return nil }
        return URL(string: audioURL)
    }

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case tag
        case icon
        case steps
        case detailText = "detail_text"
        case imageURL = "image_url"
        case audioURL = "audio_url"
        case imageShift = "image_shift"
        case imageScale = "image_scale"
        case completionText = "completion_text"
        case durationSeconds = "duration_seconds"
        case durationLabel = "duration_label"
    }
}

// MARK: - Filter tag

/// A filter chip above the guide list. Rows live in `imagery_guide_tags`.
nonisolated struct ImageryGuideTag: Identifiable, Hashable, Decodable {
    let title: String
    /// SF Symbol name.
    let icon: String

    var id: String { title }
}

// MARK: - Screen copy

/// Shared labels and copy for every Imagery Guide screen. Stored as the single
/// row with `id = 1` in `imagery_guide_screen_content`.
nonisolated struct ImageryGuideScreenContent: Hashable, Decodable {
    let eyebrow: String
    let title: String
    let guidesCountFormat: String
    let allFilterTitle: String
    let allFilterIcon: String
    let errorIcon: String
    let emptyIcon: String
    let cardOpenIcon: String
    let durationIcon: String
    let listAccessibilityHint: String
    let accessibilityLabelFormat: String
    let loadingText: String
    let errorTitle: String
    let errorMessage: String
    let retryButtonTitle: String
    let emptyTitle: String
    let emptyMessage: String
    let sessionStepFormat: String
    let sessionPausedSuffix: String
    let sessionCompleteHeader: String
    let sessionCompleteInstructionFormat: String
    let sessionElapsedFormat: String
    let sessionRemainingFormat: String
    let sessionRestartLabel: String
    let sessionPauseLabel: String
    let sessionPlayLabel: String
    let sessionRestartIcon: String
    let sessionPauseIcon: String
    let sessionPlayIcon: String
    let sessionContinueButton: String
    let completeTitle: String
    let completeSubtitle: String
    let completeHeadline: String
    let completeDoneButton: String
    let completeDefaultMessage: String
    let sessionCompleteNavigationTitle: String

    /// Replaces `{placeholders}` in a Supabase template string.
    func format(_ template: String, _ values: [String: String]) -> String {
        values.reduce(template) { result, pair in
            result.replacingOccurrences(of: "{\(pair.key)}", with: pair.value)
        }
    }

    enum CodingKeys: String, CodingKey {
        case eyebrow
        case title
        case guidesCountFormat = "guides_count_format"
        case allFilterTitle = "all_filter_title"
        case allFilterIcon = "all_filter_icon"
        case errorIcon = "error_icon"
        case emptyIcon = "empty_icon"
        case cardOpenIcon = "card_open_icon"
        case durationIcon = "duration_icon"
        case listAccessibilityHint = "list_accessibility_hint"
        case accessibilityLabelFormat = "accessibility_label_format"
        case loadingText = "loading_text"
        case errorTitle = "error_title"
        case errorMessage = "error_message"
        case retryButtonTitle = "retry_button_title"
        case emptyTitle = "empty_title"
        case emptyMessage = "empty_message"
        case sessionStepFormat = "session_step_format"
        case sessionPausedSuffix = "session_paused_suffix"
        case sessionCompleteHeader = "session_complete_header"
        case sessionCompleteInstructionFormat = "session_complete_instruction_format"
        case sessionElapsedFormat = "session_elapsed_format"
        case sessionRemainingFormat = "session_remaining_format"
        case sessionRestartLabel = "session_restart_label"
        case sessionPauseLabel = "session_pause_label"
        case sessionPlayLabel = "session_play_label"
        case sessionRestartIcon = "session_restart_icon"
        case sessionPauseIcon = "session_pause_icon"
        case sessionPlayIcon = "session_play_icon"
        case sessionContinueButton = "session_continue_button"

        case completeTitle = "complete_title"
        case completeSubtitle = "complete_subtitle"
        case completeHeadline = "complete_headline"
        case completeDoneButton = "complete_done_button"
        case completeDefaultMessage = "complete_default_message"
        case sessionCompleteNavigationTitle = "session_complete_navigation_title"
    }
}

// MARK: - Loaded content

/// Everything the Imagery Guide flow needs from Supabase in one value.
nonisolated struct ImageryGuideContent: Hashable {
    let guides: [ImageryGuide]
    let tags: [ImageryGuideTag]
    let screen: ImageryGuideScreenContent
}

#if DEBUG
extension ImageryGuide {
    /// Preview-only sample. Runtime content always comes from Supabase.
    static let preview = ImageryGuide(
        id: "cozy-room",
        title: "A Cozy Room",
        description: "Imagine yourself in a cozy room where you feel safe, comfortable, and relaxed.",
        tag: "Cozy",
        icon: "sofa",
        detailText: "Imagine a quiet, warm room. Picture the soft sofa beneath you and the gentle light around you.",
        imageURL: nil,
        audioURL: nil,
        imageShift: 0,
        imageScale: 1,
        steps: [
            "Picture a comfortable room. Notice the soft light on the walls.",
            "Notice the soft sofa and the warm blanket. Let your body settle.",
            "Take one slow breath. When you are ready, come back to the room."
        ],
        completionText: "You took a moment to slow down, breathe, and imagine a place where you feel at peace.",
        durationSeconds: 120,
        durationLabel: "2 min"
    )
}
#endif

// ==========================================================================
// MARK: - ImageryGuideListView
// ==========================================================================


struct ImageryGuideListView: View {
    // What to do when a card is tapped. RelaxFlow passes this in.
    var onSelect: (ImageryGuide) -> Void = { _ in }

    // The shared store that RelaxFlow put in the environment.
    @Environment(ImageryGuideStore.self) private var store
    // The chip the user picked. `nil` means "All".
    @State private var selectedTag: String? = nil
    // @ScaledMetric makes the card taller when the user picks a bigger text size.
    @ScaledMetric(relativeTo: .title2) private var cardHeight: CGFloat = 240

    private let accent = MokoScreenTheme.Colors.dataVioletDeep
    private let ink = MokoScreenTheme.Colors.textTitle
    private let lavender = MokoScreenTheme.Colors.surfaceLavender

    private var screen: ImageryGuideScreenContent? { store.screen }

    /// The guides that match the selected chip.
    private var visibleGuides: [ImageryGuide] {
        guard let selectedTag else { return store.guides }
        return store.guides.filter { $0.tag == selectedTag }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.top, 18)

            chips
                .padding(.top, 8)

            guideContent
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { MokoBackdrop() }
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let screen {
                    Text(screen.format(screen.guidesCountFormat, ["count": "\(store.guides.count)"]))
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .tracking(0.7)
                        .foregroundStyle(accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(lavender))
                }
            }
        }
        // `.task` runs when the screen appears: download the guides the first time.
        .task { await store.loadIfNeeded() }
        // Animate the list whenever the selected chip changes.
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: selectedTag)
        // A light tap on the phone (haptic) when a chip is picked.
        .sensoryFeedback(.selection, trigger: selectedTag)
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        if let screen {
            VStack(alignment: .leading, spacing: 7) {
                Text(screen.eyebrow)
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .tracking(1.6)
                    .foregroundStyle(accent)

                Text(screen.title)
                    .mokoText(MokoScreenTheme.Typeface.title1)
                    .tracking(-0.7)
                    .foregroundStyle(ink)
            }
        }
    }

    // MARK: Filter chips

    @ViewBuilder
    private var chips: some View {
        if let screen {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    chip(title: screen.allFilterTitle,
                         symbol: screen.allFilterIcon,
                         isSelected: selectedTag == nil) {
                        selectedTag = nil
                    }

                    ForEach(store.tags) { tag in
                        chip(title: tag.title, symbol: tag.icon, isSelected: selectedTag == tag.title) {
                            selectedTag = tag.title
                        }
                    }
                }
                .padding(.horizontal, MokoScreenTheme.Space.page)
            }
            .scrollClipDisabled()
        }
    }

    /// One filter chip. The picked chip is lavender, the others white.
    private func chip(title: String, symbol: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))

                Text(title)
                    .mokoText(MokoScreenTheme.Typeface.caption)
            }
            .foregroundStyle(MokoScreenTheme.Colors.textTitle)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(isSelected ? lavender : Color.white))
            .overlay(Capsule().stroke(isSelected ? accent.opacity(0.22) : Color.black.opacity(0.06), lineWidth: 1))
            .shadow(color: Color.black.opacity(isSelected ? 0.08 : 0.03), radius: 7, x: 0, y: 3)
            .contentShape(Capsule())
        }
        .buttonStyle(ImageryGuidePressStyle())
    }

    // MARK: Content

    /// Four states: loading, error, no guides, or the list of cards.
    @ViewBuilder
    private var guideContent: some View {
        if store.isLoading && store.guides.isEmpty {
            VStack(spacing: 12) {
                MokoInlineLoader(size: 48, tint: accent)
                if let text = screen?.loadingText, !text.isEmpty {
                    Text(text)
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(MokoScreenTheme.Colors.textBody)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 40)
        } else if store.guides.isEmpty, let error = store.errorMessage {
            ContentUnavailableView {
                Label(screen?.errorTitle ?? "Couldn't load guides", systemImage: screen?.errorIcon ?? "wifi.exclamationmark")
            } description: {
                Text(screen?.errorMessage ?? error)
            } actions: {
                Button(screen?.retryButtonTitle ?? "Try Again") {
                    Task { await store.load() }
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 40)
        } else if store.guides.isEmpty {
            ContentUnavailableView {
                Label(screen?.emptyTitle ?? "No guides yet", systemImage: screen?.emptyIcon ?? "sparkles")
            } description: {
                Text(screen?.emptyMessage ?? "")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 40)
        } else {
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 16) {
                    ForEach(visibleGuides) { guide in
                        Button {
                            onSelect(guide)
                        } label: {
                            card(for: guide)
                        }
                        .buttonStyle(ImageryGuidePressStyle())
                        // Cards shrink and fade a little as they scroll off the edge.
                        .scrollTransition(.interactive, axis: .vertical) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.97)
                                .opacity(phase.isIdentity ? 1 : 0.85)
                        }
                        .accessibilityLabel(accessibilityLabel(for: guide))
                        .accessibilityHint(screen?.listAccessibilityHint ?? "")
                    }
                }
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.top, 18)
                .padding(.bottom, 28)
            }
            .padding(.top, 12)
            // Pull down on the list to download the guides again.
            .refreshable { await store.load() }
        }
    }

    /// What VoiceOver reads for a card, e.g. "A Cozy Room, Cozy, 2 min".
    private func accessibilityLabel(for guide: ImageryGuide) -> String {
        guard let screen else {
            return "\(guide.title), \(guide.tag), \(guide.durationLabel)"
        }
        return screen.format(screen.accessibilityLabelFormat, [
            "title": guide.title,
            "tag": guide.tag,
            "duration": guide.durationLabel
        ])
    }

    // MARK: Guide card

    /// One big card: photo, dark fade at the bottom, title, and two pills on top.
    private func card(for guide: ImageryGuide) -> some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: cardHeight)
            .background {
                cardImage(for: guide)
            }
            .overlay {
                LinearGradient(
                    stops: [
                        .init(color: Color.black.opacity(0.12), location: 0),
                        .init(color: Color.clear, location: 0.28),
                        .init(color: accent.opacity(0.18), location: 0.58),
                        .init(color: MokoScreenTheme.Colors.dataNode.opacity(0.95), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .bottom) {
                cardDetails(for: guide)
            }
            .overlay(alignment: .topLeading) {
                tagPill(for: guide)
                    .padding(14)
            }
            .overlay(alignment: .topTrailing) {
                durationPill(for: guide)
                    .padding(14)
            }
            .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.card, style: .continuous))
            .mokoCard()
    }

    /// The card photo. AsyncImage downloads it and gives us a `phase`:
    /// `.empty` = still loading, `.success` = got it, `.failure` = could not load.
    @ViewBuilder
    private func cardImage(for guide: ImageryGuide) -> some View {
        if let url = guide.artworkURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .empty:
                    ZStack {
                        LinearGradient(
                            colors: [lavender, accent.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )

                        MokoInlineLoader(size: 24, tint: accent)
                    }
                case .failure:
                    iconFallback(for: guide)
                @unknown default:
                    iconFallback(for: guide)
                }
            }
        } else {
            iconFallback(for: guide)
        }
    }

    /// Shown when a guide has no photo: a soft gradient with its SF Symbol.
    private func iconFallback(for guide: ImageryGuide) -> some View {
        ZStack {
            LinearGradient(
                colors: [lavender, accent.opacity(0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: guide.icon)
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(accent.opacity(0.6))
        }
    }

    private func cardDetails(for guide: ImageryGuide) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(guide.title)
                    .mokoText(MokoScreenTheme.Typeface.title2)
                    .tracking(-0.3)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)

                Text(guide.description)
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineSpacing(2)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.16))

                Circle()
                    .stroke(Color.white.opacity(0.25), lineWidth: 1)

                Image(systemName: screen?.cardOpenIcon ?? "arrow.up.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)
        }
        .padding(18)
    }

    private func tagPill(for guide: ImageryGuide) -> some View {
        // Use the chip's icon for this tag, or the guide's own icon if the tag is unknown.
        let symbol = store.tags.first(where: { $0.title == guide.tag })?.icon ?? guide.icon

        return HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))

            Text(guide.tag)
                .mokoText(MokoScreenTheme.Typeface.caption)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(MokoScreenTheme.Colors.dataNode))
    }

    private func durationPill(for guide: ImageryGuide) -> some View {
        HStack(spacing: 4) {
            Image(systemName: screen?.durationIcon ?? "clock")
                .font(.system(size: 10, weight: .semibold))

            Text(guide.durationLabel)
                .mokoText(MokoScreenTheme.Typeface.caption)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(MokoScreenTheme.Colors.dataNode))
    }
}

/// Makes a button shrink slightly while a finger is on it.
private struct ImageryGuidePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

#Preview {
    NavigationStack {
        ImageryGuideListView()
    }
    .environment(ImageryGuideStore())
}

// ==========================================================================
// MARK: - ImageryGuideStore
// ==========================================================================


// MARK: - Service

/// Reads the three Imagery Guide tables from Supabase.
struct ImageryGuideService {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseManager.shared.client) {
        self.client = client
    }

    /// Fetches everything the Imagery Guide flow renders in one request round.
    /// `async let` starts all three downloads at the same time instead of one after another.
    func fetchContent() async throws -> ImageryGuideContent {
        async let guides = fetchGuides()
        async let tags = fetchTags()
        async let screen = fetchScreenContent()

        let (loadedGuides, loadedTags, loadedScreen) = try await (guides, tags, screen)
        return ImageryGuideContent(guides: loadedGuides, tags: loadedTags, screen: loadedScreen)
    }

    /// SELECT * FROM imagery_guides WHERE is_active = true ORDER BY sort_order
    /// `.value` decodes the JSON rows into `[ImageryGuide]`.
    private func fetchGuides() async throws -> [ImageryGuide] {
        try await client
            .from("imagery_guides")
            .select()
            .eq("is_active", value: true)
            .order("sort_order")
            .execute()
            .value
    }

    private func fetchTags() async throws -> [ImageryGuideTag] {
        try await client
            .from("imagery_guide_tags")
            .select()
            .eq("is_active", value: true)
            .order("sort_order")
            .execute()
            .value
    }

    /// The single row (id = 1) that holds every label used on the screens.
    private func fetchScreenContent() async throws -> ImageryGuideScreenContent {
        try await client
            .from("imagery_guide_screen_content")
            .select()
            .eq("id", value: 1)
            .single()
            .execute()
            .value
    }
}

// MARK: - Store

/// Holds the downloaded guides for the screens.
/// `@Observable` makes every screen that reads these properties redraw when they change.
@MainActor
@Observable
final class ImageryGuideStore {
    // `private(set)` means screens can read these, but only the store can change them.
    private(set) var content: ImageryGuideContent?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let service: ImageryGuideService
    // True after the first successful load, so we do not download again on every screen.
    private var hasLoaded = false

    // Build the service on the same main actor as the screens that use it.
    init(service: ImageryGuideService? = nil) {
        self.service = service ?? ImageryGuideService()
    }

    var guides: [ImageryGuide] { content?.guides ?? [] }
    var tags: [ImageryGuideTag] { content?.tags ?? [] }
    var screen: ImageryGuideScreenContent? { content?.screen }

    /// Loads once when the screen first appears. Pull to refresh calls `load()`.
    func loadIfNeeded() async {
        guard !hasLoaded else { return }
        await load()
    }

    /// Always downloads again (used by pull to refresh and "Try Again").
    func load() async {
        // Ignore extra taps while a download is already running.
        guard !isLoading else { return }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            content = try await service.fetchContent()
            hasLoaded = true
        } catch {
            // Write the real error to the Xcode console; show a friendly message on screen.
            Logger.network.error("Failed to load imagery guides: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Couldn't load guides. Check your connection and try again."
        }
    }
}

// ==========================================================================
// MARK: - GuideSessionView
// ==========================================================================

import Combine        // only for the "is the song ready?" listener below

struct GuideSessionView: View {
    let guide: ImageryGuide
    var onContinue: () -> Void = {}

    // Shared text and settings loaded from Supabase (titles, button labels, …).
    @Environment(ImageryGuideStore.self) private var store
    // SwiftData's "save box". We use it to record the finished session.
    @Environment(\.modelContext) private var modelContext

    // Seconds played so far.
    @State private var elapsed: TimeInterval = 0
    // True while the timer is counting. Starts as soon as the screen opens.
    @State private var isRunning = true
    // The music player. `nil` until the music is set up.
    @State private var audioPlayer: AVPlayer?
    // Listens for "song finished" so we can loop it.
    @State private var loopObserver: NSObjectProtocol?
    // Keeps the "is the song ready?" listener alive.
    @State private var audioCancellables = Set<AnyCancellable>()

    private let accent   = MokoScreenTheme.Colors.dataVioletDeep
    private let tileFill = MokoScreenTheme.Colors.surfaceLavender
    private let ink      = MokoScreenTheme.Colors.textTitle
    private let caption  = MokoScreenTheme.Colors.textBody
    private let track    = MokoScreenTheme.Colors.surfaceLavender

    // MARK: Derived state

    private var screen: ImageryGuideScreenContent? { store.screen }
    private var totalSeconds: TimeInterval { TimeInterval(guide.durationSeconds) }
    private var steps: [String] { guide.sessionSteps.isEmpty ? [""] : guide.sessionSteps }
    private var isComplete: Bool { elapsed >= totalSeconds }

    /// Which step to show. The session is split into equal time slices, one per step.
    private var stepIndex: Int {
        let perStep = totalSeconds / Double(steps.count)
        return min(Int(elapsed / perStep), steps.count - 1)
    }

    private var headerText: String {
        guard let screen else { return "" }
        if isComplete { return screen.sessionCompleteHeader }

        let step = screen.format(screen.sessionStepFormat, [
            "current": "\(stepIndex + 1)",
            "total": "\(steps.count)"
        ])
        return isRunning ? step : step + screen.sessionPausedSuffix
    }

    private var instruction: String {
        if isComplete {
            guard let screen else { return "" }
            return screen.format(screen.sessionCompleteInstructionFormat, [
                "duration": format(Int(totalSeconds))
            ])
        }
        return steps[stepIndex]
    }

    /// Turns seconds into "m:ss", for example 75 → "1:15".
    private func format(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    // MARK: Body

    var body: some View {
        ZStack(alignment: .bottom) {
            background

            panel
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.bottom, 22)
        }
        .navigationTitle(guide.title)
        .navigationBarTitleDisplayMode(.inline)
        // Immersive session: give the guidance panel the full screen.
        .toolbar(.hidden, for: .tabBar)
        // `.task` runs when the screen appears and is cancelled when it goes away.
        .task { await store.loadIfNeeded() }
        .onAppear { setupAmbientAudio() }
        // Restarts every time the timer is played or paused. See `runClock()`.
        .task(id: isRunning) { await runClock() }
        // Play or pause the music whenever the timer is played or paused.
        .onChange(of: isRunning, initial: false) { _, newValue in
            if newValue { playAmbientAudio() } else { pauseAmbientAudio() }
        }
        // Stop the timer and music when the user leaves the screen.
        .onDisappear {
            isRunning = false
            stopAmbientAudio()
        }
        // A light buzz on every new step, and a success buzz at the end.
        .sensoryFeedback(.impact(weight: .light), trigger: stepIndex)
        .sensoryFeedback(.success, trigger: isComplete)
    }

    // MARK: Background photo

    private var background: some View {
        // Keep the photo in an overlay so its intrinsic size can never stretch
        // the session's layout beyond the screen edges.
        Color.clear
            .overlay {
                ZStack {
                    tileFill

                    if let url = guide.artworkURL {
                        // AsyncImage downloads the photo. `phase` tells us loading / done / failed.
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFill()
                                    .scaleEffect(guide.sessionImageScale, anchor: .top)
                                    .offset(x: guide.sessionImageShift)   // framing comes from Supabase
                            case .empty:
                                MokoInlineLoader(size: 28, tint: accent)
                            case .failure:
                                iconArtwork
                            @unknown default:
                                iconArtwork
                            }
                        }
                    } else {
                        iconArtwork
                    }
                }
            }
            .clipped()
            .ignoresSafeArea()
    }

    private var iconArtwork: some View {
        Image(systemName: guide.icon)
            .font(.system(size: 140, weight: .semibold))
            .foregroundStyle(accent.opacity(0.35))
    }

    // MARK: Guidance panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Step label + subtle controls
            HStack {
                Text(headerText)
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .tracking(0.3)
                    .foregroundStyle(caption)
                Spacer()
                if !isComplete { controls }
            }
            .frame(minHeight: 44)

            // Instruction (cross-fades when it changes)
            ZStack(alignment: .topLeading) {
                Text(instruction)
                    .mokoText(MokoScreenTheme.Typeface.section)
                    .lineSpacing(3)
                    .foregroundStyle(ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .id(instruction)
                    .transition(.opacity)
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading)
            .padding(.top, 4)
            .animation(.easeInOut(duration: 0.4), value: instruction)

            // Progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(track)
                    Capsule().fill(accent)
                        .frame(width: geo.size.width * CGFloat(elapsed / totalSeconds))
                }
            }
            .frame(height: 6)
            .padding(.top, 14)

            // Elapsed / remaining
            HStack {
                Text(elapsedLabel)
                Spacer()
                Text(remainingLabel)
            }
            .mokoText(MokoScreenTheme.Typeface.body)
            .monospacedDigit()
            .foregroundStyle(caption)
            .padding(.top, 10)

            // Appears once the timer is over
            if isComplete {
                Button(action: onContinue) {
                    Text(screen?.sessionContinueButton ?? "")
                        .mokoText(MokoScreenTheme.Typeface.cardTitle)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(accent, in: Capsule())
                }
                .padding(.top, 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 20)
        .mokoCard()
        .animation(.spring(duration: 0.4), value: isComplete)
    }

    private var elapsedLabel: String {
        guard let screen else { return "" }
        return screen.format(screen.sessionElapsedFormat, [
            "duration": format(Int(elapsed))
        ])
    }

    private var remainingLabel: String {
        guard let screen else { return "" }
        return screen.format(screen.sessionRemainingFormat, [
            "duration": format(Int(totalSeconds) - Int(elapsed))
        ])
    }

    // MARK: Subtle reset + play/pause

    private var controls: some View {
        HStack(spacing: 8) {
            controlButton(icon: screen?.sessionRestartIcon ?? "",
                          label: screen?.sessionRestartLabel ?? "") {
                elapsed = 0
                // Restart the ambient music from the beginning too.
                audioPlayer?.seek(to: .zero)
                isRunning = true
                playAmbientAudio()
            }
            controlButton(icon: isRunning ? (screen?.sessionPauseIcon ?? "") : (screen?.sessionPlayIcon ?? ""),
                          label: isRunning ? (screen?.sessionPauseLabel ?? "") : (screen?.sessionPlayLabel ?? "")) {
                isRunning.toggle()
            }
        }
    }

    private func controlButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(caption)
                .frame(width: 44, height: 44)
                .background(Circle().fill(track))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: Clock

    /// Runs inside `.task(id: isRunning)`. SwiftUI cancels it when `isRunning` changes.
    private func runClock() async {
        guard isRunning else { return }
        var lastTick = Date()
        while !Task.isCancelled && !isComplete {
            try? await Task.sleep(for: .milliseconds(100))
            // Paused while we slept: do not add that time.
            guard !Task.isCancelled else { return }
            let now = Date()
            // Capped at 0.5 s, so a frozen app cannot jump ahead.
            elapsed = min(totalSeconds, elapsed + min(now.timeIntervalSince(lastTick), 0.5))
            lastTick = now
            if isComplete {
                isRunning = false
                // Save the session so it shows up in Insights and achievements.
                modelContext.logCalmDown("Imagery Guide", seconds: totalSeconds)
            }
        }
    }

    // MARK: Ambient background music

    /// Creates the AVPlayer for the guide's ambient track and starts it if the
    /// session is already running. The track loops softly for the whole session.
    private func setupAmbientAudio() {
        guard audioPlayer == nil else { return }
        guard let audioURL = guide.sessionAudioURL else {
            Logger.audio.info("No audio URL for guide \(guide.title, privacy: .public)")
            return
        }

        // Configure the audio session so sound plays through the speakers
        // even on Mac / when the device is silent.
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playback,
                options: [.mixWithOthers, .duckOthers]
            )
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            Logger.audio.error("Failed to configure audio session: \(error.localizedDescription, privacy: .public)")
        }

        let player = AVPlayer(url: audioURL)
        // Don't stop at the end of the song; we loop it ourselves below.
        player.actionAtItemEnd = .none
        player.volume = 0.5

        // Loop the ambient track seamlessly.
        loopObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { [weak player] _ in
            player?.seek(to: .zero)
            player?.play()
        }

        // Log when the song is ready or fails, so a bad URL is easy to spot in the console.
        let fileName = audioURL.lastPathComponent
        player.currentItem?.publisher(for: \.status)
            .sink { [weak player] status in
                switch status {
                case .readyToPlay:
                    Logger.audio.info("Ready to play: \(fileName, privacy: .public)")
                case .failed:
                    let reason = player?.currentItem?.error?.localizedDescription ?? "unknown"
                    Logger.audio.error("Failed to load \(fileName, privacy: .public): \(reason, privacy: .public)")
                default:
                    break
                }
            }
            .store(in: &audioCancellables)

        audioPlayer = player
        if isRunning { playAmbientAudio() }
    }

    private func playAmbientAudio() {
        audioPlayer?.play()
    }

    private func pauseAmbientAudio() {
        audioPlayer?.pause()
    }

    /// Stops the music and removes the loop listener so nothing keeps running in the background.
    private func stopAmbientAudio() {
        if let observer = loopObserver {
            NotificationCenter.default.removeObserver(observer)
            loopObserver = nil
        }
        audioPlayer?.pause()
        audioPlayer?.seek(to: .zero)
        audioPlayer = nil
    }
}

#if DEBUG
// The sample guide only exists in Debug builds, so the preview must too.
#Preview {
    GuideSessionView(guide: .preview)
        .environment(ImageryGuideStore())
}
#endif

// ==========================================================================
// MARK: - SessionCompleteView
// ==========================================================================


struct SessionCompleteView: View {
    // The guide's own title/message context isn't required by overlay spec; show exercise title.
    var message: String = ""
    var exerciseTitle: String = "Guided Imagery"
    // Runs when the overlay auto-dismisses.
    var onDone: () -> Void = {}

    @Environment(ImageryGuideStore.self) private var store

    var body: some View {
        // Completion overlay appears briefly and automatically returns to Relax home.
        RelaxCompletionScreen(exerciseTitle: exerciseTitle, onContinue: onDone)
            .task { await store.loadIfNeeded() }
    }
}

#Preview {
    SessionCompleteView()
        .environment(ImageryGuideStore())
}

// ==========================================================================
// MARK: - Frontcamera
// ==========================================================================


// MARK: - Capture session (runs off the main thread)

/// Talks to the real camera. Starting a camera is slow, so all the work happens
/// on its own background queue and the screen never freezes.
nonisolated final class FrontCameraSession: @unchecked Sendable {
    // AVCaptureSession is Apple's object that connects the camera to the screen.
    let session = AVCaptureSession()
    // A private background "line" of work. Apple asks us to use one for camera setup.
    private let queue = DispatchQueue(label: "moko.front-camera")
    private var isConfigured = false

    /// Starts the session. `completion(false)` means no usable front camera (e.g. the simulator).
    func start(completion: @escaping @Sendable (Bool) -> Void) {
        queue.async { [self] in
            if !isConfigured {
                session.beginConfiguration()
                session.sessionPreset = .high

                guard
                    let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                    let input = try? AVCaptureDeviceInput(device: device),
                    session.canAddInput(input)
                else {
                    session.commitConfiguration()
                    completion(false)
                    return
                }

                session.addInput(input)
                session.commitConfiguration()
                isConfigured = true
            }

            if !session.isRunning {
                session.startRunning()
            }
            completion(true)
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning {
                session.stopRunning()
            }
        }
    }
}

// MARK: - Permission + state for the UI

/// Asks for camera permission and tells the screen what to show.
/// `@Observable` makes the screen redraw by itself when `status` changes.
@MainActor
@Observable
final class FrontCameraModel {
    enum Status {
        case checking      // asking for permission / starting up
        case running       // preview is live
        case denied        // user said no (or it's restricted)
        case unavailable   // no front camera, e.g. the simulator
    }

    /// What the screen should show right now.
    var status: Status = .checking

    let camera = FrontCameraSession()

    func start() {
        // Has the user already said yes or no to the camera?
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            launch()
        case .notDetermined:
            Task {
                // Shows Apple's "Allow camera?" popup and waits for the answer.
                let granted = await AVCaptureDevice.requestAccess(for: .video)
                if granted {
                    launch()
                } else {
                    status = .denied
                }
            }
        default:
            status = .denied
        }
    }

    func stop() {
        camera.stop()
    }

    private func launch() {
        camera.start { success in
            Task { @MainActor in
                self.status = success ? .running : .unavailable
            }
        }
    }
}

// MARK: - Preview view

/// SwiftUI has no live camera view, so we wrap a small UIKit view.
/// `UIViewRepresentable` is the bridge that lets a UIKit view sit inside SwiftUI.
struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.backgroundColor = .black
        view.previewLayer?.session = session
        view.previewLayer?.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {}
}

final class CameraPreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    /// The view's layer, seen as a camera layer. `layerClass` above makes this always succeed,
    /// but `as?` keeps us safe without a force cast.
    var previewLayer: AVCaptureVideoPreviewLayer? {
        layer as? AVCaptureVideoPreviewLayer
    }
}

/// Opens this app's page in the Settings app (for when camera access was denied).
func mokoOpenAppSettingsURL() -> URL? {
    // Deep link straight into this app's Settings page.
    return URL(string: "app-settings:")
}

// ==========================================================================
// MARK: - MirrorAffirmations
// ==========================================================================


// MARK: - Store

/// Eight affirmation slots, persisted as a plain string array.
///
/// Every slot always holds a non-empty line: blanks fall back to the matching
/// default, which keeps a timer that divides 2:00 by the slot count well defined.
///
/// `@Observable` means any screen that reads `quotes` redraws by itself when they change.
@Observable
final class MirrorAffirmationStore {

    /// One shared copy, so the mirror and camera screens always show the same lines.
    static let shared = MirrorAffirmationStore()

    /// Seconds each line stays highlighted. `slotCount * slotDuration` is the
    /// practice length (8 x 15 = 120 s).
    static let slotDuration: TimeInterval = 15
    static let slotCount = 8

    static let defaultQuotes: [String] = [
        "I am good and getting better.",
        "I am growing and I am going at my own pace.",
        "I am held and supported by those who love me.",
        "I am in charge of how I feel and I choose to feel happy.",
        "I am allowed to take up space exactly as I am.",
        "I can be gentle with myself and still want more.",
        "I don't have to earn my own kindness.",
        "I can meet this moment softly, and let it be enough."
    ]

    private static let storageKey = "mirror.affirmations.v1"

    /// The eight lines. Every change is saved to the phone straight away.
    var quotes: [String] {
        didSet { persist() }
    }

    private init() {
        let stored = UserDefaults.standard.stringArray(forKey: Self.storageKey) ?? []
        quotes = Self.normalized(stored)
    }

    /// Forces exactly `slotCount` trimmed, non-empty lines.
    func normalize() {
        let fixed = Self.normalized(quotes)
        if fixed != quotes { quotes = fixed }
    }

    func resetToDefaults() {
        quotes = Self.defaultQuotes
    }

    private static func normalized(_ values: [String]) -> [String] {
        (0..<slotCount).map { index in
            let line = index < values.count
                ? values[index].trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            return line.isEmpty ? defaultQuotes[index] : line
        }
    }

    /// UserDefaults is a tiny on-phone notebook for small settings. It survives app restarts.
    private func persist() {
        UserDefaults.standard.set(quotes, forKey: Self.storageKey)
    }
}

// MARK: - Edit affordance

/// The session screens don't list all eight lines at once: they show a scrolling
/// window about four rows tall and keep the highlighted line in view. Four is the
/// cap, not a page size -- the rest are one swipe (or 15 s) away.
enum MirrorAffirmationsWindow {
    /// ~4 rows of `moko.type.body` (22 pt line + 10 pt gap) plus padding. Rows that
    /// wrap to two lines trade a row for a line, never more than four blocks.
    static let height: CGFloat = 136
}

/// The small "Edit" pill that opens the editor. Screens hide it while a session
/// is actually running, so the timer can't advance behind the sheet.
struct MirrorEditAffirmationsButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 12, weight: .semibold))

                Text("Edit")
                    .mokoText(MokoScreenTheme.Typeface.caption)
            }
            .foregroundStyle(MirrorPalette.accent)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(MirrorPalette.track))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Edit affirmations")
    }
}

// MARK: - Editor

struct MirrorAffirmationsSheet: View {
    // @Bindable lets the text fields below write straight into `store.quotes`.
    @Bindable var store: MirrorAffirmationStore
    @Environment(\.dismiss) private var dismiss

    private var slotSeconds: Int { Int(MirrorAffirmationStore.slotDuration) }

    private var practiceMinutes: String {
        let seconds = Double(MirrorAffirmationStore.slotCount) * MirrorAffirmationStore.slotDuration
        return String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("These lines play one at a time during the \(practiceMinutes) practice, \(slotSeconds) seconds each. Rewrite any of them so they sound like you.")
                        .mokoText(MokoScreenTheme.Typeface.body)
                        .foregroundStyle(MirrorPalette.subtext)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(store.quotes.indices, id: \.self) { index in
                        editorRow(index)
                    }

                    Button {
                        store.resetToDefaults()
                    } label: {
                        Text("Reset to the default lines")
                            .mokoText(MokoScreenTheme.Typeface.caption)
                            .foregroundStyle(MirrorPalette.accent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.vertical, 18)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(MokoBackdrop())
            .navigationTitle("Your affirmations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Cross, not a "Cancel" title -- matches the app-wide dismiss convention.
                    Button(role: .close) { close() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Close")
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { close() }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(MirrorPalette.accent)
                }
            }
        }
    }

    private func editorRow(_ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Line \(index + 1)")
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(MirrorPalette.subtext)

                Spacer()

                Text("\(slotSeconds)s")
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(MirrorPalette.accent.opacity(0.6))
            }

            TextField("Write your affirmation", text: $store.quotes[index], axis: .vertical)
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(MirrorPalette.title)
                .tint(MirrorPalette.accent)
                .lineLimit(1...3)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MokoScreenTheme.Space.cardHorizontal)
        .mokoCard()
    }

    /// Edits persist as they're typed; this only tidies blanks left behind.
    private func close() {
        store.normalize()
        dismiss()
    }
}

#Preview("Affirmations editor") {
    MirrorAffirmationsSheet(store: .shared)
}

// ==========================================================================
// MARK: - MirrorVoiceCoach
// ==========================================================================


// MARK: - State

/// What the voice coach is doing. The screens show a small pill for this.
enum MirrorVoiceState: Equatable {
    case idle
    case preparing
    case ready
    case listening
    case unavailable(String)
}

// MARK: - Coach

@MainActor
@Observable
final class MirrorVoiceCoach {

    // MARK: What the screen reads

    /// The current microphone state.
    private(set) var state: MirrorVoiceState = .idle
    /// True while the microphone hears a voice.
    private(set) var isSpeaking = false
    /// 0...1 loudness. Moko and the listening bars breathe with this.
    private(set) var audioLevel: Double = 0
    /// When this is not nil, the screen shows "Continue saying."
    private(set) var nudge: String?
    /// Goes up each time a nudge appears, so the screen can play a soft haptic.
    private(set) var nudgeCount = 0

    /// True when voice is not available, so the screen can explain why.
    var isUnavailable: Bool {
        if case .unavailable = state { return true }
        return false
    }

    // MARK: Private

    // The audio engine is Apple's object that listens to the microphone.
    private var audioEngine: AVAudioEngine?
    // Watches the microphone level and decides when the user has gone quiet.
    private var monitorTask: Task<Void, Never>?
    // Hides the nudge after a few seconds so it stays subtle.
    private var nudgeHideTask: Task<Void, Never>?
    // The last time we heard the user's voice.
    private var lastVoiceAt = Date()
    // The last time we showed a nudge, so we do not nag too often.
    private var lastNudgeAt: Date?
    // One shared permission request, so two callers never ask twice.
    private var prepareTask: Task<Void, Never>?

    // How long the user can be quiet before Moko nudges them.
    private let silenceBeforeNudge: TimeInterval = 4.5
    // How long the nudge stays on screen.
    private let nudgeDuration: TimeInterval = 4
    // How long to wait before nudging again if the user stays quiet.
    private let nudgeCooldown: TimeInterval = 8
    // A voice is "speaking" for this long after the last loud moment.
    private let speakingMemory: TimeInterval = 0.8

    // MARK: - Permissions

    /// Asks for microphone access before the session starts.
    /// Safe to call more than once: the same request is shared.
    func prepare() async {
        switch state {
        case .ready, .listening, .unavailable:
            return
        case .preparing:
            if let prepareTask { await prepareTask.value }
            return
        case .idle:
            break
        }

        let task = Task { [weak self] in
            guard let self else { return }
            await self.requestMicrophone()
            self.prepareTask = nil
        }
        prepareTask = task
        await task.value
    }

    private func requestMicrophone() async {
        state = .preparing

        let granted: Bool
        switch AVAudioApplication.shared.recordPermission {
        case .granted:
            granted = true
        case .undetermined:
            // First time: show Apple's "Allow microphone?" popup.
            granted = await AVAudioApplication.requestRecordPermission()
        case .denied:
            granted = false
        @unknown default:
            granted = await AVAudioApplication.requestRecordPermission()
        }

        state = granted ? .ready : .unavailable("Microphone access is off")
    }

    // MARK: - Listening

    /// Starts the microphone. The screen calls this when the timer starts.
    func startListening() async {
        guard state != .listening else { return }
        await prepare()
        // The user may have paused or left while the permission popup was open.
        guard !Task.isCancelled, state == .ready else { return }

        do {
            try startAudioEngine()
            // The screen may have moved on while the engine was starting.
            guard !Task.isCancelled else {
                stopAudioEngine()
                return
            }
            state = .listening
            lastVoiceAt = Date()
            lastNudgeAt = nil
            nudge = nil
            isSpeaking = false
            startMonitor()
        } catch {
            // Leave a breadcrumb if the microphone cannot start on a device.
            Logger.audio.error("Mirror voice could not start: \(error.localizedDescription, privacy: .public)")
            stopAudioEngine()
            state = .unavailable("Voice is unavailable")
        }
    }

    /// Stops the microphone and hides the nudge. Safe to call when already stopped.
    func stopListening() {
        guard state == .listening else { return }
        monitorTask?.cancel()
        monitorTask = nil
        nudgeHideTask?.cancel()
        nudgeHideTask = nil
        nudge = nil
        isSpeaking = false
        audioLevel = 0
        stopAudioEngine()
        state = .ready
    }

    /// Stops everything when the screen goes away.
    func stop() {
        stopListening()
        prepareTask?.cancel()
        prepareTask = nil
        if state == .ready { state = .idle }
    }

    /// Call when the affirmation changes, so the user gets a fresh moment
    /// to start reading before Moko nudges again.
    func affirmationChanged() {
        guard state == .listening else { return }
        lastVoiceAt = Date()
        lastNudgeAt = nil
        nudgeHideTask?.cancel()
        nudgeHideTask = nil
        nudge = nil
    }

    // MARK: - Audio engine

    private func startAudioEngine() throws {
        #if targetEnvironment(simulator)
        // CoreAudio can abort inside the Simulator when the Mac has no audio
        // input route for it. Skip the real engine there, so the timer and the
        // nudge can still be tested. A real iPhone uses the code below.
        Logger.audio.info("Mirror voice: Simulator fallback, microphone engine skipped.")
        audioEngine = nil
        return
        #else
        let session = AVAudioSession.sharedInstance()
        // .playAndRecord lets us listen without stopping other audio.
        // .mixWithOthers keeps any background music playing softly.
        try session.setCategory(
            .playAndRecord,
            mode: .measurement,
            options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothHFP]
        )
        try session.setActive(true)

        let engine = AVAudioEngine()
        audioEngine = engine

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else {
            throw MirrorVoiceError.noMicrophone
        }

        input.removeTap(onBus: 0)
        // The tap receives small pieces of microphone audio about ten times a second.
        input.installTap(onBus: 0, bufferSize: 4_096, format: format) { [weak self] buffer, _ in
            let level = Self.loudness(from: buffer)
            // Hop back to the main actor before touching screen state.
            Task { @MainActor [weak self] in
                self?.handleLevel(level)
            }
        }

        engine.prepare()
        try engine.start()
        #endif
    }

    private func stopAudioEngine() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Turns one audio buffer into a 0.08...1.0 loudness value.
    private nonisolated static func loudness(from buffer: AVAudioPCMBuffer) -> Double {
        guard let channel = buffer.floatChannelData?[0] else { return 0.08 }
        let frames = Int(buffer.frameLength)
        guard frames > 0 else { return 0.08 }

        var sum: Float = 0
        for index in 0..<frames {
            let sample = channel[index]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frames))
        return min(1, max(0.08, Double(rms) * 7.5))
    }

    private func handleLevel(_ level: Double) {
        guard state == .listening else { return }
        audioLevel = level
        // Anything clearly above room noise counts as the user speaking.
        if level > 0.16 {
            noteVoice()
        }
    }

    // MARK: - Silence and nudges

    private func startMonitor() {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self, !Task.isCancelled else { return }
                self.tick()
            }
        }
    }

    private func tick() {
        guard state == .listening else { return }
        let now = Date()
        let speaking = now.timeIntervalSince(lastVoiceAt) < speakingMemory

        if speaking != isSpeaking {
            isSpeaking = speaking
        }

        guard !speaking else { return }
        guard now.timeIntervalSince(lastVoiceAt) >= silenceBeforeNudge else { return }

        if let lastNudgeAt, now.timeIntervalSince(lastNudgeAt) < nudgeCooldown {
            return
        }

        showNudge()
    }

    private func noteVoice() {
        lastVoiceAt = Date()
        lastNudgeAt = nil
        if !isSpeaking { isSpeaking = true }

        if nudge != nil {
            nudgeHideTask?.cancel()
            nudgeHideTask = nil
            nudge = nil
        }
    }

    private func showNudge() {
        nudge = "Continue saying."
        lastNudgeAt = Date()
        nudgeCount += 1

        let duration = nudgeDuration
        nudgeHideTask?.cancel()
        nudgeHideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard let self, !Task.isCancelled else { return }
            // Only hide it if the user is still quiet.
            if Date().timeIntervalSince(self.lastVoiceAt) > 2 {
                self.nudge = nil
            }
        }
    }
}

// MARK: - Errors

enum MirrorVoiceError: LocalizedError {
    case noMicrophone

    var errorDescription: String? {
        switch self {
        case .noMicrophone:
            return "No microphone is available."
        }
    }
}

// ==========================================================================
// MARK: - MirrorVoiceViews
// ==========================================================================


// MARK: - Moko in the mirror

/// The Moko mascot, used wherever the old drawn face appeared.
/// Moko breathes a little when the microphone hears the user's voice.
struct MokoMirrorMascot: View {
    var size: CGFloat = 96
    var isSpeaking: Bool = false
    var level: Double = 0

    // The phone setting "Reduce Motion". If it is on, Moko stays still.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image("MokoMascot")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            // A small, soft pulse while the user speaks.
            .scaleEffect(reduceMotion ? 1 : CGFloat(isSpeaking ? 1.04 + level * 0.06 : 1))
            .animation(.spring(response: 0.35, dampingFraction: 0.7), value: isSpeaking)
            // Smooth the small size changes as the voice gets louder or softer.
            .animation(.easeOut(duration: 0.12), value: level)
            // The picture is decoration; the words next to it carry the meaning.
            .accessibilityHidden(true)
    }
}

// MARK: - Listening pill

/// A tiny pill that shows whether Moko can hear the user.
struct MirrorVoicePill: View {
    let state: MirrorVoiceState
    let isSpeaking: Bool
    let level: Double

    private var text: String {
        switch state {
        case .idle:
            return "Moko will listen"
        case .preparing:
            return "Turning on mic…"
        case .ready:
            return "Moko is ready"
        case .listening:
            return isSpeaking ? "I hear you" : "Listening"
        case .unavailable:
            return "Voice is off"
        }
    }

    private var icon: String {
        switch state {
        case .unavailable:
            return "mic.slash.fill"
        case .listening:
            return isSpeaking ? "waveform" : "mic.fill"
        default:
            return "mic.fill"
        }
    }

    private var tint: Color {
        if case .unavailable = state { return MirrorPalette.subtext }
        return MirrorPalette.accent
    }

    var body: some View {
        HStack(spacing: 6) {
            if state == .listening {
                MirrorListeningBars(level: level, isActive: isSpeaking)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
            }

            Text(text)
                .mokoText(MokoScreenTheme.Typeface.caption)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .frame(height: 26)
        .background(Capsule().fill(MirrorPalette.track.opacity(0.8)))
        // VoiceOver reads the pill as one short sentence.
        .accessibilityElement(children: .combine)
    }
}

/// Three tiny bars that move with the microphone level.
struct MirrorListeningBars: View {
    let level: Double
    let isActive: Bool

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(MirrorPalette.accent)
                    .frame(width: 3, height: height(for: index))
            }
        }
        .frame(height: 16)
        .animation(.easeOut(duration: 0.12), value: level)
        .opacity(isActive ? 1 : 0.35)
        .accessibilityHidden(true)
    }

    private func height(for index: Int) -> CGFloat {
        guard isActive else { return 5 }
        // Different heights make the three bars look like a tiny waveform.
        let shapes = [0.55, 1.0, 0.75]
        return 5 + CGFloat(level * 18 * shapes[index])
    }
}

// MARK: - Mirror nudge

/// A small speech bubble that appears near Moko when the user goes quiet.
struct MirrorNudgeBubble: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image("MokoMascot")
                .resizable()
                .scaledToFit()
                .frame(width: 30, height: 30)
                .accessibilityHidden(true)

            Text(text)
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(MirrorPalette.title)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
                .shadow(color: MirrorPalette.accent.opacity(0.16), radius: 10, y: 4)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MirrorPalette.track, lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Camera nudge

/// A notification-style banner for the camera version.
/// The camera shows the user's real face, so there is no Moko picture to
/// attach a speech bubble to. This banner slides in at the top instead.
struct CameraNudgeBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(MirrorPalette.accent.opacity(0.14))

                Image(systemName: "waveform")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MirrorPalette.accent)
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("Moko")
                    .mokoText(MokoScreenTheme.Typeface.caption)
                    .foregroundStyle(MirrorPalette.subtext)

                Text(text)
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(MirrorPalette.title)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.regularMaterial)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.6), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.16), radius: 14, y: 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Previews

#Preview("Moko in the mirror") {
    ZStack {
        MokoBackdrop()
        MokoMirrorMascot(size: 180)
    }
}

#Preview("Listening pill") {
    VStack(spacing: 14) {
        MirrorVoicePill(state: .listening, isSpeaking: true, level: 0.7)
        MirrorVoicePill(state: .listening, isSpeaking: false, level: 0.08)
        MirrorVoicePill(state: .unavailable("Microphone access is off"), isSpeaking: false, level: 0)
    }
    .padding()
    .background(MokoBackdrop())
}

#Preview("Nudges") {
    VStack(spacing: 18) {
        MirrorNudgeBubble(text: "Continue saying.")
        CameraNudgeBanner(text: "Continue saying.")
    }
    .padding()
    .background(MokoBackdrop())
}

// ==========================================================================
// MARK: - Mirrorcameraflow
// ==========================================================================


// MARK: - Checklist illustration: an iPhone framing your face

/// A tilted phone showing a face in a viewfinder. It floats gently up and down.
struct CameraPhoneHero: View {
    /// 0...1: how bright the glow is. The prep screen raises it as points appear.
    var level: Double

    // The phone setting "Reduce Motion". If it is on, the phone stays still.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Flipped once on appear. `repeatForever` then moves the phone up and down on its own.
    @State private var float = false

    private let green = MirrorPalette.accent
    private let phoneEdge = Color(red: 40/255, green: 50/255, blue: 45/255)

    var body: some View {
        ZStack {
            // Halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [green.opacity(0.10 + 0.20 * level), green.opacity(0)],
                        center: .center,
                        startRadius: 20,
                        endRadius: 170
                    )
                )
                .frame(width: 340, height: 340)

            // Phone
            ZStack {
                // Side buttons
                Capsule().fill(phoneEdge)
                    .frame(width: 4, height: 34).offset(x: -75, y: -62)
                Capsule().fill(phoneEdge)
                    .frame(width: 4, height: 54).offset(x: 75, y: -40)

                // Body
                RoundedRectangle(cornerRadius: 36, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 62/255, green: 74/255, blue: 68/255),
                                     Color(red: 28/255, green: 36/255, blue: 32/255)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 148, height: 278)
                    .shadow(color: green.opacity(0.28), radius: 20, x: 0, y: 12)

                // Screen
                RoundedRectangle(cornerRadius: 29, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 240/255, green: 248/255, blue: 243/255),
                                     MirrorPalette.track],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 134, height: 264)

                // Glare, cut to the screen shape.
                Capsule()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: 22, height: 250)
                    .rotationEffect(.degrees(20))
                    .offset(x: -34)
                    .clipShape(RoundedRectangle(cornerRadius: 29, style: .continuous))
                    .frame(width: 134, height: 264)
                    .clipped()

                // Dynamic island
                Capsule()
                    .fill(Color.black)
                    .frame(width: 46, height: 13)
                    .offset(y: -118)

                // Face inside the viewfinder
                ViewfinderCorners()
                    .stroke(green, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .frame(width: 92, height: 108)
                    .offset(y: -10)

                // Moko peeks out of the phone instead of the old drawn face.
                MokoMirrorMascot(size: 86)
                    .offset(y: -10)

                // Shutter
                Circle()
                    .stroke(green, lineWidth: 3)
                    .frame(width: 38, height: 38)
                    .offset(y: 100)
                Circle()
                    .fill(green)
                    .frame(width: 28, height: 28)
                    .offset(y: 100)
            }
            .rotationEffect(.degrees(-5))
            .offset(y: float ? -5 : 5)

            // Twinkles
            Image(systemName: "sparkle")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(green.opacity(0.55))
                .offset(x: 108, y: -108)
            Image(systemName: "sparkle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(green.opacity(0.45))
                .offset(x: -112, y: 80)
        }
        .frame(height: 320)
        .accessibilityHidden(true)   // decoration only
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) {
                float = true
            }
        }
    }
}

/// Four rounded corner brackets, like a camera viewfinder.
/// Each corner: a short line, a small curve round the corner, then another short line.
struct ViewfinderCorners: Shape {
    var length: CGFloat = 18
    var radius: CGFloat = 8

    func path(in rect: CGRect) -> Path {
        var p = Path()

        // top-left
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + length))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        p.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY),
                       control: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))

        // top-right
        p.move(to: CGPoint(x: rect.maxX - length, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + radius),
                       control: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + length))

        // bottom-right
        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - length))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
                       control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - length, y: rect.maxY))

        // bottom-left
        p.move(to: CGPoint(x: rect.minX + length, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius),
                       control: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - length))

        return p
    }
}

// MARK: - Timer screen with live camera (fixed 2:00)

struct CameraTimerScreen: View {
    var onContinue: () -> Void

    // Owns the camera and its permission state. @State keeps it alive while this screen is open.
    @State private var camera = FrontCameraModel()
    // The 2:00 clock. See `MirrorSessionClock` in MirrorFlow.swift.
    @State private var clock = MirrorSessionClock()
    // Listens for the user's voice and nudges them when they go quiet.
    @State private var voice = MirrorVoiceCoach()
    // Opens the "edit affirmations" sheet.
    @State private var isEditingAffirmations = false
    // Opens links such as the Settings app.
    @Environment(\.openURL) private var openURL
    // The SwiftData database. Used to save the finished session.
    @Environment(\.modelContext) private var modelContext

    private let cardRadius = MokoScreenTheme.Radius.card

    // The shared affirmation lines. It is @Observable, so this screen redraws when they are edited.
    private let affirmationStore = MirrorAffirmationStore.shared

    /// Before Start: a preview of the lines. After Start: only the current line.
    private var showsCurrentLine: Bool { clock.runState != .idle }
    /// True when the live camera picture is showing. Text turns white to stay readable on it.
    private var hasFeed: Bool { camera.status == .running }

    var body: some View {
        ZStack {
            MokoBackdrop()

            VStack(spacing: 0) {
                MirrorHeader()
                    .overlay(alignment: .topTrailing) {
                        // Hidden while running: the timer would keep going behind the sheet.
                        if clock.runState != .running {
                            MirrorEditAffirmationsButton {
                                isEditingAffirmations = true
                            }
                        }
                    }
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 18)

                cameraCard
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 18)

                Text(clock.timeText)
                    .mokoText(MokoScreenTheme.Typeface.numeral)
                    .monospacedDigit()   // digits all the same width, so the text does not jump
                    .foregroundStyle(MirrorPalette.accent)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
            }
        }
        .safeAreaInset(edge: .bottom) {
            MirrorTimerControls(clock: clock, onContinue: onContinue, onReset: reset)
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
        }
        // Immersive session: keep the tab bar out of the way.
        .toolbar(.hidden, for: .tabBar)
        // Turn the camera on while this screen is visible, and off when it goes away.
        .onAppear { camera.start() }
        .onDisappear {
            camera.stop()
            voice.stop()
        }
        // Ask for the microphone while the user is still reading the lines.
        .task {
            await voice.prepare()
        }
        // Restarts every time the run state changes. See `MirrorSessionClock.run()`.
        .task(id: clock.runState) {
            switch clock.runState {
            case .running:
                // Start listening before the clock starts, so the first line is heard too.
                await voice.startListening()
            case .idle, .paused, .completed:
                voice.stopListening()
            }

            if await clock.run() {
                camera.stop()
                voice.stopListening()
                // Save the session so it shows up in Insights and achievements.
                modelContext.logCalmDown("Mirror Reflection", seconds: MirrorSessionClock.total)
            }
        }
        // A new affirmation is a fresh chance to start speaking before a nudge.
        .onChange(of: clock.lineIndex(count: affirmationStore.quotes.count)) { _, _ in
            voice.affirmationChanged()
        }
        // A very soft tap when Moko nudges, so it is felt without being loud.
        .sensoryFeedback(.impact(weight: .light), trigger: voice.nudgeCount)
        .sheet(isPresented: $isEditingAffirmations) {
            MirrorAffirmationsSheet(store: affirmationStore)
        }
    }

    // MARK: Camera card

    /// The big card: camera picture (or a message), affirmations at the bottom,
    /// a status chip top-left, and the progress drawn around the edge.
    private var cameraCard: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [MirrorPalette.track.opacity(0.55), Color.white],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

            if clock.runState == .completed {
                MokoCompletionAnimation(ringDiameter: 150)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                cameraLayer
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if hasFeed {
                    // Darkens the lower part so the affirmations stay readable
                    LinearGradient(
                        colors: [Color.black.opacity(0), Color.black.opacity(0.72)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 250)
                    .allowsHitTesting(false)
                }

                affirmationsArea
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
            }
        }
        .overlay(alignment: .topLeading) {
            Text(clock.statusText)
                .mokoText(MokoScreenTheme.Typeface.caption)
                .foregroundStyle(MokoScreenTheme.Colors.dataVioletDeep)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(MokoScreenTheme.Colors.surfaceLavender, in: Capsule())
                .padding(14)
        }
        .overlay(alignment: .topTrailing) {
            // The pill sits opposite the status chip so both stay readable.
            if clock.runState == .running || voice.isUnavailable {
                MirrorVoicePill(
                    state: voice.state,
                    isSpeaking: voice.isSpeaking,
                    level: voice.audioLevel
                )
                .padding(14)
            }
        }
        .overlay(alignment: .top) {
            // In the camera version Moko is not on screen, so the nudge
            // arrives like a small notification instead of a speech bubble.
            if let nudge = voice.nudge {
                CameraNudgeBanner(text: nudge)
                    .padding(.horizontal, 16)
                    .padding(.top, 58)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: voice.nudge)
        .clipShape(RoundedRectangle(cornerRadius: cardRadius, style: .continuous))
        .overlay { progressOutline }
        .mokoCard()
        .frame(maxHeight: .infinity)
    }

    /// Track + progress drawn around the card's edge. `.trim` draws only part of the outline.
    private var progressOutline: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .stroke(MirrorPalette.track, lineWidth: 6)

            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .trim(from: 0, to: clock.runState == .completed ? 1 : CGFloat(clock.progress))
                .stroke(MirrorPalette.accent, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
    }

    /// What fills the card: the live camera, a loader, or a "camera is off" message.
    @ViewBuilder
    private var cameraLayer: some View {
        switch camera.status {
        case .running:
            CameraPreviewView(session: camera.camera.session)

        case .checking:
            MokoLoadingView()
                .frame(width: 84, height: 84)

        case .denied, .unavailable:
            VStack(spacing: 10) {
                Image(systemName: "video.slash")
                    .font(.system(size: 34, weight: .regular))
                    .foregroundStyle(MirrorPalette.accent)

                Text(camera.status == .denied ? "Camera access is off" : "Camera isn’t available here")
                    .mokoText(MokoScreenTheme.Typeface.cardTitle)
                    .foregroundStyle(MirrorPalette.title)

                Text(camera.status == .denied
                     ? "Turn it on in Settings to see yourself during the practice. You can still continue without it."
                     : "Try this on an iPhone to see yourself here. You can still continue without it.")
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(MirrorPalette.subtext)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, MokoScreenTheme.Space.page)

                if camera.status == .denied {
                    Button {
                        if let url = mokoOpenAppSettingsURL() {
                            openURL(url)
                        }
                    } label: {
                        Text("Open Settings")
                            .mokoText(MokoScreenTheme.Typeface.slider)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .frame(height: 36)
                            .background(Capsule().fill(MirrorPalette.accent))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }
            .padding(.bottom, 150) // keep clear of the affirmations
        }
    }

    /// Same as the mirror version: a preview of the lines before Start, then only the current line.
    private var affirmationsArea: some View {
        ZStack {
            if showsCurrentLine {
                currentAffirmation
                    .transition(.opacity)
            } else {
                affirmationWindow
                    .transition(.opacity)
            }
        }
        .frame(height: MirrorAffirmationsWindow.height)
        .animation(.easeInOut(duration: 0.35), value: showsCurrentLine)
    }

    /// The current line, big. It crossfades into the next one every 15 seconds.
    private var currentAffirmation: some View {
        let index = clock.lineIndex(count: affirmationStore.quotes.count)

        return ZStack {
            Text(affirmationStore.quotes[index])
                .mokoText(MokoScreenTheme.Typeface.title2)
                .foregroundStyle(hasFeed ? Color.white : MirrorPalette.title)
                .shadow(color: hasFeed ? Color.black.opacity(0.55) : Color.clear, radius: 4, y: 1)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .lineLimit(4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // A new `id` makes SwiftUI treat it as a new view, so the transition plays.
                .id(index)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.3), value: index)
    }

    /// All lines in a small scrolling window, shown before Start.
    private var affirmationWindow: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 8) {
                ForEach(affirmationStore.quotes.indices, id: \.self) { index in
                    Text(affirmationStore.quotes[index])
                        .mokoText(MokoScreenTheme.Typeface.body)
                        .foregroundStyle(hasFeed ? Color.white : MirrorPalette.subtext)
                        .shadow(color: hasFeed ? Color.black.opacity(0.5) : Color.clear, radius: 3, y: 1)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 8)
        }
        .defaultScrollAnchor(.top)
    }

    // MARK: Actions

    private func reset() {
        clock.reset()
        camera.start() // the camera was stopped when the session finished, so turn it back on
    }
}

#Preview("Camera timer") {
    CameraTimerScreen(onContinue: {})
}

#Preview("Phone hero") {
    CameraPhoneHero(level: 0.5)
        .padding()
        .background { MokoBackdrop() }
}

// ==========================================================================
// MARK: - Mirrorflow
// ==========================================================================


// MARK: - Shared palette

enum MirrorPalette {
    static let accent = MokoScreenTheme.Colors.dataVioletDeep     // buttons, ring, icons
    static let accentSoft = MokoScreenTheme.Colors.dataViolet     // start of the ring gradient
    static let track = MokoScreenTheme.Colors.surfaceLavender     // empty ring, chips, soft fills
    static let title = MokoScreenTheme.Colors.textTitle
    static let subtext = MokoScreenTheme.Colors.textBody
}

// MARK: - Shared 2:00 clock

/// The 2-minute timer used by both `MirrorTimerScreen` and `CameraTimerScreen`.
///
/// How it works (good place to start debugging):
/// - The screen keeps one clock in `@State` and calls `run()` from `.task(id: clock.runState)`.
/// - `run()` adds the real time that passed about 30 times a second, but only while running.
/// - Pausing changes `runState`, which cancels the task, so time stops being added.
@Observable
final class MirrorSessionClock {
    enum RunState {
        case idle, running, paused, completed
    }

    /// The session is always 2 minutes: 8 affirmations × 15 seconds.
    static let total: TimeInterval = 120

    private(set) var runState: RunState = .idle
    private(set) var elapsed: TimeInterval = 0

    /// 0 at the start, 1 at the end. Drives the ring / card outline.
    var progress: Double { min(1, elapsed / Self.total) }

    /// Time left, e.g. "1:45".
    var timeText: String {
        let remaining = max(0, Int(ceil(Self.total - elapsed)))
        return String(format: "%d:%02d", remaining / 60, remaining % 60)
    }

    /// Short status for the title / chip.
    var statusText: String {
        switch runState {
        case .idle:              return "Let’s Start"
        case .running, .paused:  return "Keep Going!"
        case .completed:         return "Well done"
        }
    }

    /// Which affirmation to show: a new one every 15 seconds.
    func lineIndex(count: Int) -> Int {
        max(0, min(count - 1, Int(elapsed / MirrorAffirmationStore.slotDuration)))
    }

    func start() {
        elapsed = 0
        runState = .running
    }

    func togglePause() {
        runState = (runState == .running) ? .paused : .running
    }

    func reset() {
        elapsed = 0
        runState = .idle
    }

    /// Call from `.task(id: clock.runState)`.
    /// Returns `true` only when the 2 minutes have just finished, so the screen can save the session.
    func run() async -> Bool {
        guard runState == .running else { return false }
        var lastTick = Date()
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(33))
            // Paused or reset while we slept: do not add that time.
            guard !Task.isCancelled else { return false }
            let now = Date()
            elapsed += now.timeIntervalSince(lastTick)
            lastTick = now
            if elapsed >= Self.total {
                elapsed = Self.total
                runState = .completed
                return true
            }
        }
        return false
    }
}

// MARK: - Shared views

/// "Mirror Reflection" title with its subtitle.
struct MirrorHeader: View {
    var centered = false

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 4) {
            Text("Mirror Reflection")
                .mokoText(MokoScreenTheme.Typeface.title1)
                .foregroundStyle(MirrorPalette.title)

            Text("A self-reflective confidence practice")
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(MirrorPalette.subtext)
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }
}

/// The big rounded button ("Start", "Continue", "Done").
struct MirrorPrimaryButton: View {
    let title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .mokoText(MokoScreenTheme.Typeface.cardTitle)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(MirrorPalette.accent))
        }
        .buttonStyle(.plain)
    }
}

/// A round icon button (pause, play, reset).
struct MirrorCircleButton: View {
    let systemName: String
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(Circle().fill(MirrorPalette.accent))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        // VoiceOver reads this instead of the icon name.
        .accessibilityLabel(label)
    }
}

/// The timer buttons, shared by both timer screens:
/// Start → Pause/Play + Reset → Continue + Reset.
struct MirrorTimerControls: View {
    let clock: MirrorSessionClock
    var onContinue: () -> Void
    // The camera screen also restarts the camera on reset, so the caller decides.
    var onReset: () -> Void

    var body: some View {
        Group {
            switch clock.runState {
            case .idle:
                MirrorPrimaryButton(title: "Start", action: clock.start)

            case .running, .paused:
                HStack {
                    MirrorCircleButton(
                        systemName: clock.runState == .running ? "pause.fill" : "play.fill",
                        label: clock.runState == .running ? "Pause" : "Resume",
                        action: clock.togglePause
                    )
                    Spacer()
                    MirrorCircleButton(systemName: "arrow.counterclockwise", label: "Reset", action: onReset)
                }
                .padding(.horizontal, 8)

            case .completed:
                HStack(spacing: 16) {
                    MirrorPrimaryButton(title: "Continue", action: onContinue)
                    MirrorCircleButton(systemName: "arrow.counterclockwise", label: "Reset", action: onReset)
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: clock.runState)
        // A buzz on start, pause/resume, and a "success" buzz when done.
        .sensoryFeedback(trigger: clock.runState) { oldState, newState in
            switch (oldState, newState) {
            case (_, .completed):    return .success
            case (.idle, .running):  return .impact(weight: .medium)
            default:                 return .impact(weight: .light)
            }
        }
    }
}

// MARK: - Prep screen (four points, then Continue)

/// "Get ready" checklist. The points fade in one by one, and the picture
/// (`hero`) glows a little brighter with each one.
struct MirrorPrepScreen<Hero: View>: View {
    let title: String
    let listTitle: String
    let items: [String]
    var onContinue: () -> Void
    /// The picture at the top. It gets 0...1: how many points have appeared so far.
    private let hero: (Double) -> Hero

    // How many points are visible right now.
    @State private var revealed = 0

    init(title: String,
         listTitle: String = "Before you begin",
         items: [String],
         onContinue: @escaping () -> Void,
         @ViewBuilder hero: @escaping (Double) -> Hero) {
        self.title = title
        self.listTitle = listTitle
        self.items = items
        self.onContinue = onContinue
        self.hero = hero
    }

    var body: some View {
        ZStack {
            MokoBackdrop()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    MirrorHeader()
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                        .padding(.top, 18)

                    hero(Double(revealed) / Double(max(items.count, 1)))
                        .padding(.top, 8)

                    Text(title)
                        .mokoText(MokoScreenTheme.Typeface.title2)
                        .foregroundStyle(MirrorPalette.title)
                        .multilineTextAlignment(.center)
                        .padding(.top, 10)
                        .padding(.horizontal, MokoScreenTheme.Space.page)

                    Text(listTitle)
                        .mokoText(MokoScreenTheme.Typeface.body)
                        .foregroundStyle(MirrorPalette.subtext)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                        .padding(.top, 24)

                    bulletCard
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                        .padding(.top, 10)

                    // Set expectations: the microphone is part of the practice,
                    // and it only listens for voice level, not words.
                    Text("Moko will listen while you say each line. If you pause, Moko will gently nudge you to continue.")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(MirrorPalette.subtext)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                        .padding(.top, 14)
                        .opacity(revealed == items.count ? 1 : 0)

                    Text("Take your time. Continue when you’re ready.")
                        .mokoText(MokoScreenTheme.Typeface.body)
                        .foregroundStyle(MirrorPalette.subtext)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                        .opacity(revealed == items.count ? 1 : 0)
                }
            }
        }
        // Pins the Continue button to the bottom, above the home indicator.
        .safeAreaInset(edge: .bottom) {
            MirrorPrimaryButton(title: "Continue", action: onContinue)
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.bottom, 12)
        }
        // `.task` runs when the screen appears and stops by itself if the user leaves early.
        .task {
            await revealPoints()
        }
    }

    // MARK: Bullet points

    private var bulletCard: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                bulletRow(items[index], index: index)

                // Thin divider between rows (not after the last one).
                if index < items.count - 1 {
                    Rectangle()
                        .fill(Color.black.opacity(0.06))
                        .frame(height: 1)
                        .padding(.leading, 62)
                        .opacity(index < revealed ? 1 : 0)
                }
            }
        }
        .padding(.vertical, 4)
        .clipShape(RoundedRectangle(cornerRadius: MokoScreenTheme.Radius.card, style: .continuous))
        .mokoCard()
    }

    private func bulletRow(_ text: String, index: Int) -> some View {
        let isVisible = index < revealed

        return HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(MirrorPalette.track.opacity(0.8))
                    .frame(width: 30, height: 30)

                Circle()
                    .fill(MirrorPalette.accent)
                    .frame(width: 10, height: 10)
            }

            Text(text)
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(MirrorPalette.title)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        // Hidden rows sit 10 pt lower, so they slide up a little as they fade in.
        .opacity(isVisible ? 1 : 0)
        .offset(y: isVisible ? 0 : 10)
        // VoiceOver reads the row as one item.
        .accessibilityElement(children: .combine)
    }

    /// Shows the points one after another so each gets a moment of attention.
    private func revealPoints() async {
        guard revealed == 0 else { return }

        // Short pause before the first point, then 0.22 s between points.
        try? await Task.sleep(for: .milliseconds(250))
        for index in items.indices {
            if index > 0 {
                try? await Task.sleep(for: .milliseconds(220))
            }
            // Stop if the user already left this screen.
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) {
                revealed = index + 1
            }
        }
    }
}

// MARK: - Mirror timer screen (fixed 2:00)

/// The timer for the "real mirror" version: affirmations on top, a ring in the middle.
struct MirrorTimerScreen: View {
    var onContinue: () -> Void

    // The 2:00 clock. See `MirrorSessionClock`.
    @State private var clock = MirrorSessionClock()
    // Listens for the user's voice and nudges them when they go quiet.
    @State private var voice = MirrorVoiceCoach()
    // Opens the "edit affirmations" sheet.
    @State private var isEditingAffirmations = false
    // The SwiftData database. Used to save the finished session.
    @Environment(\.modelContext) private var modelContext

    // The shared affirmation lines. It is @Observable, so this screen redraws when they are edited.
    private let affirmationStore = MirrorAffirmationStore.shared

    /// Before Start: a preview of the lines. After Start: only the current line.
    private var showsCurrentLine: Bool { clock.runState != .idle }

    var body: some View {
        ZStack {
            MokoBackdrop()

            VStack(spacing: 0) {
                MirrorHeader()
                    .overlay(alignment: .topTrailing) {
                        // Hidden while running: the timer would keep going behind the sheet.
                        if clock.runState != .running {
                            MirrorEditAffirmationsButton {
                                isEditingAffirmations = true
                            }
                        }
                    }
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.top, 18)

                affirmationsArea
                    .padding(.top, 22)
                    .padding(.horizontal, MokoScreenTheme.Space.page)

                statusArea
                    .padding(.top, 18)

                MirrorTimerRing(
                    progress: clock.progress,
                    isRunning: clock.runState == .running,
                    isCompleted: clock.runState == .completed,
                    isSpeaking: voice.isSpeaking,
                    voiceLevel: voice.audioLevel
                )
                .frame(width: 230, height: 230)
                .padding(.top, 10)

                Text(clock.timeText)
                    .mokoText(MokoScreenTheme.Typeface.numeral)
                    .monospacedDigit()   // digits all the same width, so the text does not jump
                    .foregroundStyle(MirrorPalette.accent)
                    .padding(.top, 4)
                    .padding(.bottom, 16)

                // Before Start, explain why the microphone will turn on.
                if clock.runState == .idle {
                    Text("Say each line out loud. Moko will listen and gently nudge you if you pause.")
                        .mokoText(MokoScreenTheme.Typeface.caption)
                        .foregroundStyle(MirrorPalette.subtext)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                }

                Spacer(minLength: 0)
            }
        }
        .safeAreaInset(edge: .bottom) {
            MirrorTimerControls(clock: clock, onContinue: onContinue, onReset: clock.reset)
                .padding(.horizontal, MokoScreenTheme.Space.page)
                .padding(.bottom, 12)
        }
        // Immersive session: keep the tab bar out of the way.
        .toolbar(.hidden, for: .tabBar)
        // Ask for the microphone while the user is still reading the lines.
        .task {
            await voice.prepare()
        }
        // Restarts every time the run state changes. See `MirrorSessionClock.run()`.
        .task(id: clock.runState) {
            switch clock.runState {
            case .running:
                // Start listening before the clock starts, so the first line is heard too.
                await voice.startListening()
            case .idle, .paused, .completed:
                voice.stopListening()
            }

            if await clock.run() {
                // Save the session so it shows up in Insights and achievements.
                voice.stopListening()
                modelContext.logCalmDown("Mirror Reflection", seconds: MirrorSessionClock.total)
            }
        }
        // A new affirmation is a fresh chance to start speaking before a nudge.
        .onChange(of: clock.lineIndex(count: affirmationStore.quotes.count)) { _, _ in
            voice.affirmationChanged()
        }
        // A very soft tap when Moko nudges, so it is felt without being loud.
        .sensoryFeedback(.impact(weight: .light), trigger: voice.nudgeCount)
        .onDisappear {
            voice.stop()
        }
        .sheet(isPresented: $isEditingAffirmations) {
            MirrorAffirmationsSheet(store: affirmationStore)
        }
    }

    // MARK: Status + voice

    /// The status line normally shows "Keep Going!" next to the listening pill.
    /// When the user goes quiet, Moko replaces it with a small speech bubble.
    private var statusArea: some View {
        ZStack {
            if let nudge = voice.nudge {
                MirrorNudgeBubble(text: nudge)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            } else {
                HStack(spacing: 10) {
                    Text(clock.statusText)
                        .mokoText(MokoScreenTheme.Typeface.title2)
                        .foregroundStyle(MirrorPalette.title)

                    if clock.runState == .running || voice.isUnavailable {
                        MirrorVoicePill(
                            state: voice.state,
                            isSpeaking: voice.isSpeaking,
                            level: voice.audioLevel
                        )
                    }
                }
                .transition(.opacity)
            }
        }
        // Fixed height keeps the ring from jumping when the bubble appears.
        .frame(height: 46)
        .animation(.easeInOut(duration: 0.25), value: voice.nudge)
    }

    // MARK: Affirmations

    private var affirmationsArea: some View {
        ZStack {
            if showsCurrentLine {
                currentAffirmation
                    .transition(.opacity)
            } else {
                affirmationWindow
                    .transition(.opacity)
            }
        }
        // Fixed height, so swapping the list for one line does not move the ring.
        .frame(height: MirrorAffirmationsWindow.height)
        .animation(.easeInOut(duration: 0.35), value: showsCurrentLine)
    }

    /// The current line, big. It crossfades into the next one every 15 seconds.
    private var currentAffirmation: some View {
        let index = clock.lineIndex(count: affirmationStore.quotes.count)

        return ZStack {
            Text(affirmationStore.quotes[index])
                .mokoText(MokoScreenTheme.Typeface.title2)
                .foregroundStyle(MirrorPalette.title)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                .lineLimit(4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // A new `id` makes SwiftUI treat it as a new view, so the transition plays.
                .id(index)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.3), value: index)
    }

    /// All lines in a small scrolling window, shown before Start.
    private var affirmationWindow: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 10) {
                ForEach(affirmationStore.quotes.indices, id: \.self) { index in
                    Text(affirmationStore.quotes[index])
                        .mokoText(MokoScreenTheme.Typeface.body)
                        .foregroundStyle(MirrorPalette.subtext)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 8)
        }
        .defaultScrollAnchor(.top)
    }
}

/// Progress ring with a glowing end dot and a breathing Moko in the middle.
/// When the time is up, Moko is replaced by the completion animation.
struct MirrorTimerRing: View {
    var progress: Double
    var isRunning: Bool
    var isCompleted: Bool
    var isSpeaking: Bool = false
    var voiceLevel: Double = 0

    // The phone setting "Reduce Motion". If it is on, the glow and Moko stay still.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Flipped once on appear. `repeatForever` then animates it back and forth on its own.
    @State private var pulse = false

    private let diameter: CGFloat = 206
    private let lineWidth: CGFloat = 16

    /// Where the end dot sits, in radians. -π/2 is 12 o'clock.
    private var endAngle: Double {
        -Double.pi / 2 + 2 * Double.pi * progress
    }

    var body: some View {
        ZStack {
            // Soft glow, stronger while running.
            Circle()
                .fill(
                    RadialGradient(
                        // The glow gets a little brighter as the user's voice rises.
                        colors: [MirrorPalette.accent.opacity(isRunning ? 0.18 + voiceLevel * 0.16 : 0.10),
                                 MirrorPalette.accent.opacity(0)],
                        center: .center,
                        startRadius: 40,
                        endRadius: 150
                    )
                )
                .frame(width: 300, height: 300)
                .scaleEffect(isRunning ? (pulse ? 1.06 : 0.94) : 1)

            // Empty track
            Circle()
                .stroke(MirrorPalette.track, lineWidth: lineWidth)
                .frame(width: diameter, height: diameter)

            // Filled part. The -90° turn makes it start at 12 o'clock.
            Circle()
                .trim(from: 0, to: isCompleted ? 1 : CGFloat(progress))
                .stroke(
                    AngularGradient(
                        colors: [MirrorPalette.accentSoft, MirrorPalette.accent],
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(isCompleted ? 360 : max(1, 360 * progress))
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: diameter, height: diameter)

            // White dot at the end of the filled part.
            if !isCompleted && progress > 0.005 {
                Circle()
                    .fill(Color.white)
                    .frame(width: lineWidth * 0.95, height: lineWidth * 0.95)
                    .overlay(Circle().stroke(MirrorPalette.accent, lineWidth: 3))
                    .shadow(color: MirrorPalette.accent.opacity(0.4), radius: 6)
                    .offset(
                        x: CGFloat(cos(endAngle)) * diameter / 2,
                        y: CGFloat(sin(endAngle)) * diameter / 2
                    )
            }

            // Middle
            if isCompleted {
                MokoCompletionAnimation(ringDiameter: 140)
                    .transition(.opacity)
            } else {
                // Moko sits in the middle and breathes with the user's voice.
                MokoMirrorMascot(size: 72, isSpeaking: isSpeaking, level: voiceLevel)
                    .scaleEffect(1.5)
                    .scaleEffect(isRunning ? (pulse ? 1.05 : 0.95) : 1)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.75), value: isCompleted)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

// MARK: - Done screen

struct MirrorCompletionScreen: View {
    var onDone: () -> Void

    var body: some View {
        // The shared completion screen with mirror-reflection-specific content.
        // RelaxCompletionScreen plays the GPay sound automatically on appear.
        RelaxCompletionScreen(
            exerciseTitle: "Mirror Reflection",
            onContinue: onDone
        )
        // Open the mint panels once to mark this moment of kindness.
        .mokoCompletionReveal()
    }
}

#Preview("Mirror timer") {
    MirrorTimerScreen(onContinue: {})
}

#Preview("Done") {
    MirrorCompletionScreen(onDone: {})
}

// ==========================================================================
// MARK: - Mirrorreflectionscreen
// ==========================================================================


struct MirrorReflectionScreen: View {
    enum Option: Hashable {
        case mirror
        case camera
    }

    // Runs when the user picks one of the two options.
    var onSelectOption: ((Option) -> Void)? = nil

    private let accent = MokoScreenTheme.Colors.dataVioletDeep
    private let ink = MokoScreenTheme.Colors.textTitle
    private let bodyText = MokoScreenTheme.Colors.textBody

    var body: some View {
        ZStack {
            MokoBackdrop()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    header
                        .padding(.horizontal, MokoScreenTheme.Space.page)
                        .padding(.top, 18)

                    MirrorHero()
                        .padding(.top, 28)

                    Text("Meet yourself with kindness")
                        .mokoText(MokoScreenTheme.Typeface.title2)
                        .foregroundStyle(ink)
                        .multilineTextAlignment(.center)
                        .padding(.top, 28)
                        .padding(.horizontal, MokoScreenTheme.Space.page)

                    Text("Take a moment to look at yourself without judging. You don’t need to be perfect to be proud of who you are. Find one thing you appreciate about yourself and give yourself some credit.")
                        .mokoText(MokoScreenTheme.Typeface.body)
                        .foregroundStyle(bodyText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.top, 12)
                        .padding(.horizontal, 32)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Options")
                            .mokoText(MokoScreenTheme.Typeface.body)
                            .foregroundStyle(bodyText)
                            .padding(.leading, 8)

                        optionRow("I have access to a mirror") {
                            onSelectOption?(.mirror)
                        }

                        optionRow("I want to continue with my camera") {
                            onSelectOption?(.camera)
                        }
                    }
                    .padding(.top, 30)
                    .padding(.horizontal, MokoScreenTheme.Space.page)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Mirror Reflection")
                .mokoText(MokoScreenTheme.Typeface.title1)
                .foregroundStyle(ink)

            Text("A self-reflective confidence practice")
                .mokoText(MokoScreenTheme.Typeface.body)
                .foregroundStyle(bodyText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Option row

    /// A white card row with a chevron. The whole row is one button.
    private func optionRow(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .mokoText(MokoScreenTheme.Typeface.body)
                    .foregroundStyle(ink)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .padding(.horizontal, MokoScreenTheme.Space.page)
            .padding(.vertical, MokoScreenTheme.Space.cardVertical)
            .frame(minHeight: 58)
            .mokoCard()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Hero: glowing arch mirror with Moko

/// A rounded mirror with a soft glow behind it and three twinkling sparkles.
struct MirrorHero: View {
    /// 0...1: how bright the glow is. The prep screen raises it as the user gets ready.
    var level: Double = 0.5

    // The phone setting "Reduce Motion". If it is on, the glow and sparkles stay still.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Flipped once on appear. `repeatForever` then animates them back and forth on its own.
    @State private var glow = false
    @State private var sparkle = false

    private let frameTop = Color(red: 226/255, green: 238/255, blue: 229/255)
    private let frameBottom = Color(red: 200/255, green: 222/255, blue: 208/255)
    private let glassTop = Color(red: 253/255, green: 254/255, blue: 253/255)
    private let glassBottom = Color(red: 232/255, green: 243/255, blue: 236/255)
    private let accent = MokoScreenTheme.Colors.dataVioletDeep

    var body: some View {
        ZStack {
            // Soft glow that slowly grows and shrinks.
            Circle()
                .fill(
                    RadialGradient(
                        colors: [accent.opacity(0.10 + 0.20 * level), accent.opacity(0)],
                        center: .center,
                        startRadius: 20,
                        endRadius: 170
                    )
                )
                .frame(width: 340, height: 340)
                .scaleEffect(glow ? 1.06 : 0.94)

            // Mirror frame
            RoundedRectangle(cornerRadius: 104, style: .continuous)
                .fill(LinearGradient(colors: [frameTop, frameBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: 212, height: 282)
                .shadow(color: accent.opacity(0.16), radius: 18, x: 0, y: 10)

            // Glass
            RoundedRectangle(cornerRadius: 88, style: .continuous)
                .fill(LinearGradient(colors: [glassTop, glassBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: 176, height: 246)
                .overlay {
                    RoundedRectangle(cornerRadius: 88, style: .continuous)
                        .stroke(Color.white.opacity(0.9), lineWidth: 2)
                }
                // Two light streaks across the glass, cut to the glass shape.
                .overlay {
                    ZStack {
                        Capsule()
                            .fill(Color.white.opacity(0.55))
                            .frame(width: 26, height: 260)
                            .rotationEffect(.degrees(24))
                            .offset(x: -42)
                        Capsule()
                            .fill(Color.white.opacity(0.4))
                            .frame(width: 9, height: 260)
                            .rotationEffect(.degrees(24))
                            .offset(x: -14)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 88, style: .continuous))
                }

            // Moko stands in the mirror instead of the old drawn face.
            MokoMirrorMascot(size: 126)

            // Sparkles around the mirror. Two fade in while the other fades out.
            sparkleIcon(size: 18, opacity: 0.55)
                .offset(x: 112, y: -112)
                .opacity(sparkle ? 1 : 0.25)
                .scaleEffect(sparkle ? 1 : 0.7)

            sparkleIcon(size: 12, opacity: 0.45)
                .offset(x: -118, y: 84)
                .opacity(sparkle ? 0.25 : 1)
                .scaleEffect(sparkle ? 0.7 : 1)

            sparkleIcon(size: 9, opacity: 0.4)
                .offset(x: 120, y: 70)
                .opacity(sparkle ? 1 : 0.3)
        }
        .frame(height: 300)
        .accessibilityHidden(true)   // decoration only
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) {
                glow = true
            }
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                sparkle = true
            }
        }
    }

    private func sparkleIcon(size: CGFloat, opacity: Double) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(accent.opacity(opacity))
    }
}

#Preview {
    MirrorReflectionScreen()
}

// ==========================================================================
// MARK: - RelaxCompletionScreen
// ==========================================================================


/// Full-screen blurred completion overlay for Relax exercises.
struct RelaxCompletionScreen: View {
    // The completed Relax exercise's actual title, e.g. "Box Breathing".
    let exerciseTitle: String
    // Runs after the overlay is dismissed (return to Relax home / continue flow).
    var onContinue: () -> Void = {}

    // Kept for call-site compatibility; the overlay always auto-returns.
    var accent: Color = MokoScreenTheme.Colors.dataVioletDeep
    var title: String = "Completed"
    var subtitle: String = ""
    var buttonLabel: String = "Complete"

    @Environment(\.mokoTheme) private var theme
    // Prevents duplicate completion callbacks/navigation from multiple triggers.
    @State private var hasCompleted = false
    // Remembers whether the success sound has played, so it only happens once.
    @State private var hasPlayedSound = false

    var body: some View {
        ZStack {
            // Very light translucent blur so the Relax home remains clearly visible underneath.
            Rectangle()
                .fill(.ultraThinMaterial.opacity(0.55))
                .ignoresSafeArea()
            // Soft tint keeps it readable without heavy frosting.
            theme.colors.screenBackground.opacity(0.08)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                // Confetti 2 plays immediately in the centre.
                MokoLottieView(animation: .confetti2, loopMode: .playOnce)
                    .frame(width: 260, height: 260)

                Text("Completed")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(theme.colors.textPrimary)
                    .multilineTextAlignment(.center)

                Text(exerciseTitle)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, MokoScreenTheme.Space.page)
        }
        .transition(.opacity)
        .onAppear {
            guard !hasPlayedSound else { return }
            hasPlayedSound = true
            // Play the celebration chime once when the completion overlay appears.
            DebriefSoundPlayer.shared.playSuccess()
        }
        // Show briefly on Relax home, then dismiss automatically.
        .task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, !hasCompleted else { return }
            hasCompleted = true
            onContinue()
        }
    }
}

#Preview {
    ZStack {
        MokoBackdrop()
        RelaxCompletionScreen(exerciseTitle: "Box Breathing")
    }
}

// ==========================================================================
// MARK: - RelaxCompleteView
// ==========================================================================


/// Calm, meditative completion screen for relaxation activities.
/// Features expanding ripples, breathing mascot, and soft haptic feedback.
struct RelaxCompleteView: View {
    @State private var expand = false
    @State private var showText = false
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        VStack(spacing: 28) {
            ZStack {
                // Concentric expanding ripples (3 layers)
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(MokoScreenTheme.Colors.dataViolet.opacity(0.18))
                        .frame(width: 160, height: 160)
                        .scaleEffect(expand ? 2.2 : 0.6)
                        .opacity(expand ? 0 : 1)
                        .animation(
                            reduceMotion
                                ? .linear(duration: 0)
                                : Animation.easeOut(duration: 3)
                                    .repeatForever(autoreverses: false)
                                    .delay(Double(i) * 0.15),
                            value: expand
                        )
                }

                // Breathing mascot in the center
                MokoMascot(mood: .idle, size: 130)
            }

            // Delayed message fade-in
            Text("Nicely done. Take one slow breath.")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(MokoScreenTheme.Colors.textTitle)
                .multilineTextAlignment(.center)
                .opacity(showText ? 1 : 0)
                .animation(
                    reduceMotion
                        ? .linear(duration: 0)
                        : MokoMotion.calm.delay(0.8),
                    value: showText
                )
        }
        .padding(32)
        .sensoryFeedback(.impact(weight: .light), trigger: showText)
        .onAppear {
            if !reduceMotion {
                expand = true
                showText = true
            } else {
                // If reduce motion is on, just show text immediately
                showText = true
            }
        }
    }
}

#Preview {
    RelaxCompleteView()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MokoScreenTheme.Colors.canvasTop)
}
