//
//  Start.swift
//  Moko
//
//  The first screens the user sees: splash, the Moko intro, and sign-in.
//  Merged from the former startScreens files.
//

import SwiftUI
import Auth
import Supabase


// ==========================================================================
// MARK: - SplashScreenView
// ==========================================================================


struct SplashScreenView: View {
    /// When true the splash moves on by itself. Previews turn this off.
    var autoAdvance = true
    /// Called once when the splash is done, so the app can show the next screen.
    var onFinished: () -> Void = {}

    // The phone setting "Reduce Motion". If it is on, we fade instead of sliding.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mokoTheme) private var theme

    // False at the start, true after the entrance plays.
    // Flipping it inside withAnimation is what makes things move.
    @State private var hasAppeared = false

    // Remembers that we already left, so a tap and the timer can't both fire.
    @State private var didFinish = false

    /// How long the splash stays on screen after the mascot arrives.
    private let holdDuration: Duration = .milliseconds(1_500)

    var body: some View {
        // The whole screen is one big button so a tap skips the wait.
        Button(action: finish) {
            // GeometryReader tells us the screen size so the mascot fits any phone.
            GeometryReader { geometry in
                SplashLayout(size: geometry.size, hasAppeared: hasAppeared, reduceMotion: reduceMotion, theme: theme)
            }
            .ignoresSafeArea()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Moko")
        .accessibilityHint("Continue to the app")
        // .task runs when the screen shows up. It is cancelled by itself
        // if the screen goes away, so the timer never fires late.
        .task {
            await playEntranceThenFinish()
        }
    }

    /// Plays the entrance, waits a moment, then moves on.
    private func playEntranceThenFinish() async {
        do {
            // A tiny pause so the first frame is a clean screen.
            try await Task.sleep(for: .milliseconds(80))

            withAnimation(reduceMotion ? MokoScreenTheme.Motion.crossfade : MokoScreenTheme.Motion.mascotEntrance) {
                hasAppeared = true
            }

            guard autoAdvance else { return }
            try await Task.sleep(for: holdDuration)
            finish()
        } catch {
            // Task.sleep throws only when the splash was closed early. Nothing to do.
        }
    }

    /// Leaves the splash exactly once.
    private func finish() {
        guard !didFinish else { return }
        didFinish = true
        onFinished()
    }
}

/// Draws the name and the mascot. Kept apart so the splash `body` stays short.
private struct SplashLayout: View {
    let size: CGSize
    let hasAppeared: Bool
    let reduceMotion: Bool
    let theme: MokoResolvedTheme

    private var isLandscape: Bool { size.width > size.height }

    /// In portrait the mascot is a little wider than the screen, so it peeks up from the bottom.
    private var mascotWidth: CGFloat {
        min(size.width * (isLandscape ? 0.47 : 1.06),
            size.height * (isLandscape ? 0.72 : 0.62))
    }

    private var mascotHeight: CGFloat { mascotWidth * MokoScreenTheme.Size.mascotAspect }

    var body: some View {
        ZStack {
            MokoBackdrop()

            // The app name. A fixed size on purpose: it is the logo, not reading text.
            Text("Moko")
                .font(.system(size: 72, weight: .heavy, design: .rounded))
                .tracking(-3)
                .foregroundStyle(theme.colors.ctaAccent)
                .opacity(hasAppeared ? 1 : 0)
                .position(x: size.width * (isLandscape ? 0.27 : 0.5),
                          y: size.height * (isLandscape ? 0.44 : 0.30))

            // The mascot starts one full height below its spot, then springs up.
            // With Reduce Motion it stays in place and only fades in.
            Image("MokoMascot")
                .resizable()
                .scaledToFit()
                .frame(width: mascotWidth, height: mascotHeight)
                .position(x: size.width * (isLandscape ? 0.74 : 0.5),
                          y: size.height - mascotHeight * 0.28)
                .offset(y: hasAppeared || reduceMotion ? 0 : mascotHeight)
                .opacity(hasAppeared ? 1 : 0)
                .accessibilityHidden(true)
        }
        .frame(width: size.width, height: size.height)
        // Hides the parts of the mascot that hang off the screen.
        .clipped()
    }
}

#Preview("Splash") {
    SplashScreenView(autoAdvance: false)
}

// ==========================================================================
// MARK: - OnboardingIntroView
// ==========================================================================


struct OnboardingIntroView: View {
    /// Called when the user taps "Let's Begin".
    var onLetsBegin: () -> Void = {}

    // True once the screen has faded in.
    @State private var hasAppeared = false
    // Goes up on each tap so the haptic fires.
    @State private var tapTick = 0

    // Palette from the description: pale green to white, forest text, brown body.
    private let topGreen = Color(hex: 0xCFE6C4)
    private let forest = Color(hex: 0x1B422F)
    private let brown = Color(hex: 0x5C4330)

    var body: some View {
        GeometryReader { geo in
            // Moko is about 55% of the screen width.
            let imageWidth = min(geo.size.width * 0.55, 240)
            let scale = imageWidth / 592

            VStack(spacing: 0) {
                Spacer(minLength: 24)

                // Moko stands and waves, fully visible, with a soft shadow.
                wavingMoko(width: imageWidth, scale: scale)

                // Two lines of headline, centred and roomy.
                Text("Hello,\nI'm Moko.")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .tracking(-0.5)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(forest)
                    .padding(.top, 20)

                // One short paragraph with generous line spacing.
                Text("Small daily nudges,\nan honest chat after — that's it.")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(brown)
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
                    .padding(.top, 14)
                    .padding(.horizontal, 24)

                Spacer(minLength: 24)

                // Full-width pill, above the safe area.
                beginButton
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                LinearGradient(colors: [topGreen, .white], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            )
            .opacity(hasAppeared ? 1 : 0)
            .offset(y: hasAppeared ? 0 : 10)
        }
        // Fade the whole page in once.
        .task {
            withAnimation(.easeOut(duration: 0.45)) { hasAppeared = true }
        }
    }

    // MARK: - Moko

    /// The real mascot artwork with a soft ground shadow and a blink overlay.
    private func wavingMoko(width: CGFloat, scale: CGFloat) -> some View {
        ZStack {
            // Soft shadow under his feet, so he stands on the page.
            Ellipse()
                .fill(Color.black.opacity(0.10))
                .frame(width: 110 * scale, height: 14 * scale)
                .offset(y: 362 * scale)

            // The waving mascot image.
            Image("MokoMascot")
                .resizable()
                .scaledToFit()
                .frame(width: width)

            // Blinking eyes. Fur covers the open eyes for a moment,
            // then a calm closed line draws over it.
            BlinkingEyes(scale: scale)
        }
        .frame(width: width, height: 758 * scale)
        .accessibilityHidden(true)
    }

    // MARK: - Button

    private var beginButton: some View {
        Button {
            tapTick += 1
            onLetsBegin()
        } label: {
            Text("Let's Begin")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(forest, in: Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .medium), trigger: tapTick)
    }
}

/// Covers the two eyes with fur and draws closed lids, once every 3 seconds.
/// The offsets come from the eye positions in `MokoMascot.png`.
private struct BlinkingEyes: View {
    let scale: CGFloat
    @State private var isBlinking = false

    // Fur colour matches the artwork around the eyes.
    private let fur = Color(hex: 0xEA9D4F)
    private let outline = Color(hex: 0x42221A)

    var body: some View {
        ZStack {
            ForEach([-98.0, 139.0], id: \.self) { x in
                ZStack {
                    // Cover the open eye with the same fur colour.
                    Ellipse()
                        .fill(fur)
                        .frame(width: 52 * scale, height: 74 * scale)

                    // A soft closed eye line while blinking.
                    Capsule()
                        .fill(outline)
                        .frame(width: 34 * scale, height: 4 * scale)
                        .opacity(isBlinking ? 1 : 0)
                }
                .opacity(isBlinking ? 1 : 0)
                .offset(x: x * scale, y: -214 * scale)
            }
        }
        // Blink loop: wait 3s, close briefly, open again.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                withAnimation(.easeInOut(duration: 0.08)) { isBlinking = true }
                try? await Task.sleep(for: .milliseconds(120))
                withAnimation(.easeInOut(duration: 0.10)) { isBlinking = false }
            }
        }
        .allowsHitTesting(false)
    }
}

#Preview {
    OnboardingIntroView()
}

// ==========================================================================
// MARK: - OnboardingAuthView
// ==========================================================================


struct OnboardingAuthView: View {
    var onAuthenticated: ((User) -> Void)? = nil
    var onContinueWithEmail: ((String) -> Void)? = nil
    var onContinueWithApple: (() -> Void)? = nil
    var onContinueWithGoogle: (() -> Void)? = nil

    // Auth services, unchanged from before.
    private let auth = AuthService()
    private let googleAuth = GoogleAuthService()

    // Input fields.
    @State private var email = ""
    @State private var password = ""

    // Which screen is on top, and whether the email form is signing up.
    @State private var showEmailForm = false
    @State private var isSignUp = true

    // True while Supabase is checking the email/password.
    @State private var isAuthenticating = false

    // First-appearance fade and the tap counter for the soft haptic.
    @State private var hasAppeared = false
    @State private var tapTick = 0
    // Counters that drive the success and error haptics.
    @State private var successTick = 0
    @State private var errorTick = 0

    // Terms and privacy sheets.
    @State private var showTermsSheet = false
    @State private var showPrivacySheet = false

    // Room at the bottom for Moko's head to peek in.
    private let headSpace: CGFloat = 196

    var body: some View {
        ZStack(alignment: .bottom) {
            // Soft mint page with a few friendly shapes in the corners.
            MokoAuthBackdrop()

            // Moko's head peeks up from the bottom edge, behind the words.
            MokoBlinkingHead(size: 340)
                .offset(y: 130)
                .allowsHitTesting(false)

            VStack(spacing: 0) {
              

                Spacer(minLength: 6)

                // Swap between the welcome screen and the email form.
                Group {
                    if showEmailForm {
                        emailForm
                    } else {
                        welcome
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))

                Spacer(minLength: 0)

                // Leave room for the head at the bottom.
                Color.clear.frame(height: headSpace)
            }
            .padding(.horizontal, 24)
        }
        .opacity(hasAppeared ? 1 : 0)
        .offset(y: hasAppeared ? 0 : 10)
        .task {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) {
                hasAppeared = true
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: tapTick)
        .sensoryFeedback(.success, trigger: successTick)
        .sensoryFeedback(.error, trigger: errorTick)
        .sheet(isPresented: $showTermsSheet) { termsSheet }
        .sheet(isPresented: $showPrivacySheet) { privacySheet }
    }

    // MARK: - Small "SELF INSIGHTS" pill at the top

    
    // MARK: - Welcome screen

    private var welcome: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                Text("Your Social Quest")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .tracking(-0.5)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(MokoAuthPalette.ink)
                    .accessibilityAddTraits(.isHeader)

                Text("Make friends, keep honest promises, and grow a little every day.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(MokoAuthPalette.body)
                    .multilineTextAlignment(.center)
            }

            // Primary and secondary buttons.
            VStack(spacing: 12) {
                MokoAuthPillButton(title: "Continue with Email", systemImage: "envelope.fill",
                                   style: .dark) {
                    tapTick += 1
                    withAnimation { showEmailForm = true; isSignUp = true }
                }

                MokoAuthPillButton(title: "Log In", systemImage: nil, style: .outline) {
                    tapTick += 1
                    withAnimation { showEmailForm = true; isSignUp = false }
                }
            }

            orRow

            // Apple and Google side by side.
            socialRow

            // Small terms link.
            Button {
                showTermsSheet = true
            } label: {
                Text("By continuing you agree to our Terms & Privacy.")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(MokoAuthPalette.body.opacity(0.85))
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Email form screen

    private var emailForm: some View {
        VStack(spacing: 14) {
            HStack {
                Button {
                    withAnimation { showEmailForm = false }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MokoAuthPalette.ink)
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.7), in: Circle())
                }
                Spacer()
            }

            VStack(spacing: 6) {
                Text(isSignUp ? "Create your account" : "Welcome back")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .tracking(-0.5)
                    .foregroundStyle(MokoAuthPalette.ink)
                    .accessibilityAddTraits(.isHeader)

                Text(isSignUp ? "A small step, every day."
                              : "Good to see you again.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(MokoAuthPalette.body)
            }

            VStack(spacing: 12) {
                MokoAuthField(icon: "envelope.fill", placeholder: "you@example.com",
                              text: $email, isBusy: isAuthenticating)
                MokoAuthField(icon: "lock.fill", placeholder: "Password (min 6)",
                              text: $password, isSecure: true, isBusy: isAuthenticating)
            }

            MokoAuthPillButton(title: isSignUp ? "Create account" : "Sign In",
                               systemImage: nil, style: .dark) {
                tapTick += 1
                Task { await signInWithEmail() }
            }

            Button {
                withAnimation { isSignUp.toggle() }
            } label: {
                Text(isSignUp ? "Already have an account? Log in"
                              : "New here? Create an account")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(MokoAuthPalette.ink.opacity(0.7))
            }

            orRow
            socialRow
        }
    }

    // MARK: - Shared pieces

    private var orRow: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(MokoAuthPalette.border)
                .frame(height: 1)
            Text("OR")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(0.6)
                .foregroundStyle(MokoAuthPalette.body)
            Rectangle()
                .fill(MokoAuthPalette.border)
                .frame(height: 1)
        }
    }

    private var socialRow: some View {
        HStack(spacing: 16) {
            // Apple sign in.
            Button {
                tapTick += 1
                onContinueWithApple?()
            } label: {
                Image(systemName: "apple.logo")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(MokoAuthPalette.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(.white, in: Capsule())
                    .overlay { Capsule().strokeBorder(MokoAuthPalette.border, lineWidth: 1.5) }
            }

            // Google sign in.
            Button {
                tapTick += 1
                Task { await signInWithGoogle() }
            } label: {
                Image("google_logo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 24, height: 24)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(.white, in: Capsule())
                    .overlay { Capsule().strokeBorder(MokoAuthPalette.border, lineWidth: 1.5) }
            }
        }
    }

    // MARK: - Terms and privacy sheets

    private var termsSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Terms of Service")
                        .font(.title.bold())
                        .foregroundStyle(MokoAuthPalette.ink)
                    Text("Welcome to Moko. By using our social habit & capybara companionship service, you agree to treat fellow capybara companions with kindness, honesty, and respect. Small daily nudges, an honest chat after, that's it!")
                        .foregroundStyle(MokoAuthPalette.body)
                }
                .padding(24)
            }
            .background(MokoAuthBackdrop())
            .navigationTitle("Terms")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showTermsSheet = false }
                        .foregroundStyle(MokoAuthPalette.ink)
                }
            }
        }
    }

    private var privacySheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Privacy Policy")
                        .font(.title.bold())
                        .foregroundStyle(MokoAuthPalette.ink)
                    Text("Your privacy matters to Moko. We keep your chats, nudges, and personal reflections secure and private. We never sell your personal data.")
                        .foregroundStyle(MokoAuthPalette.body)
                }
                .padding(24)
            }
            .background(MokoAuthBackdrop())
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showPrivacySheet = false }
                        .foregroundStyle(MokoAuthPalette.ink)
                }
            }
        }
    }

    // MARK: - Google sign in, unchanged

    @MainActor
    private func signInWithGoogle() async {
        do {
            try await googleAuth.signIn()
            let user = try? await auth.getCurrentUser()
            successTick += 1
            if let user = user { onAuthenticated?(user) }
            onContinueWithGoogle?()
        } catch {
            errorTick += 1
        }
    }

    // MARK: - Email sign in / sign up

    /// Signs the user in (or creates the account) using the typed email and
    /// password, then tells ContentView the sign-in finished.
    @MainActor
    private func signInWithEmail() async {
        guard !email.isEmpty, !password.isEmpty else { return }

        isAuthenticating = true
        defer { isAuthenticating = false }

        do {
            if isSignUp {
                try await auth.signUp(email: email, password: password)
            } else {
                try await auth.signIn(email: email, password: password)
            }
            let user = try await auth.getCurrentUser()
            successTick += 1
            onAuthenticated?(user)
        } catch {
            errorTick += 1
        }
    }
}

// MARK: - Pill button

/// A rounded button in the auth colours. The two styles are "dark" (filled
/// ink) and "outline" (clear, with an ink border).
private struct MokoAuthPillButton: View {
    enum Style { case dark, outline }
    let title: String
    let systemImage: String?
    let style: Style
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(style == .dark ? .white : MokoAuthPalette.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                style == .dark ? AnyShapeStyle(MokoAuthPalette.ink)
                               : AnyShapeStyle(.clear),
                in: Capsule()
            )
            .overlay {
                if style == .outline {
                    Capsule().strokeBorder(MokoAuthPalette.ink, lineWidth: 1.5)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    OnboardingAuthView()
}

// ==========================================================================
// MARK: - MokoAuthBackdrop
// ==========================================================================


// MokoAuthPalette now lives in Design/Theme.swift.

struct MokoAuthBackdrop: View {
    var body: some View {
        ZStack {
            // A calm mint-to-white wash, like the top of the onboarding flow.
            LinearGradient(
                colors: [MokoAuthPalette.mintLight, .white],
                startPoint: .top,
                endPoint: .bottom
            )

            // Big lime blob, half off the top-left corner.
            Circle()
                .fill(MokoAuthPalette.lime)
                .frame(width: 250, height: 250)
                .offset(x: -175, y: -330)

            // Lavender circle on the top-right, peeking in from the edge.
            Circle()
                .fill(MokoAuthPalette.lavender)
                .frame(width: 170, height: 170)
                .offset(x: 172, y: -292)

            // One small ink dot, like a full stop in the sky.
            Circle()
                .fill(MokoAuthPalette.ink)
                .frame(width: 62, height: 62)
                .offset(x: 56, y: -344)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

#Preview {
    MokoAuthBackdrop()
}
