//
//  Start.swift
//  Moko
//
//  The first screens the user sees: splash, the Moko intro, and sign-in.
//  Merged from the former startScreens files.
//
//  One wave shape (WaveBottom) is used by all three screens, so the blue
//  band ends in the same curve everywhere.
//

import SwiftUI
import Auth
import AuthenticationServices


// ==========================================================================
// MARK: - The shared wave
// ==========================================================================

/// A color block whose bottom edge is a soft wave, a little lower on the left.
/// Splash, intro and sign-in all draw their blue band with this one shape.
/// If more screens need it, move it to Design/Components.swift.
struct WaveBottom: Shape {
    var amplitude: CGFloat = 22

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let base = rect.maxY - amplitude
        p.move(to: .zero)
        p.addLine(to: CGPoint(x: rect.maxX, y: 0))
        p.addLine(to: CGPoint(x: rect.maxX, y: base - amplitude))
        p.addCurve(
            to: CGPoint(x: rect.minX, y: base + amplitude / 2),
            control1: CGPoint(x: rect.maxX * 0.6, y: base + amplitude * 1.5),
            control2: CGPoint(x: rect.maxX * 0.3, y: base + amplitude * 1.5)
        )
        p.closeSubpath()
        return p
    }
}


// ==========================================================================
// MARK: - SplashScreenView
// ==========================================================================

//
//  Two steps in one screen:
//  1. A Sky blue screen with just Moko's face.
//  2. The blue slides up into a wave, the face turns into the full head,
//     and the name and tagline fade in on white.
//
//  Uses the existing Theme.swift as it is: MokoColor, MokoFont, MokoMotion.
//

struct SplashScreenView: View {
    /// When true the splash moves on by itself. Previews turn this off.
    var autoAdvance = true
    /// Called once when the splash is done, so the app can show the next screen.
    var onFinished: () -> Void = {}

    // The phone setting "Reduce Motion". If it is on, we fade instead of sliding.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // False = step 1 (face only). True = step 2 (reveal). Flipping it inside
    // withAnimation is what makes everything move.
    @State private var revealed = false

    // Remembers that we already left, so a tap and the timer can't both fire.
    @State private var didFinish = false

    private var animation: Animation {
        reduceMotion ? MokoMotion.crossfade : MokoMotion.mascotEntrance
    }

    var body: some View {
        // The whole screen is one big button, so a tap skips the wait.
        Button(action: finish) {
            GeometryReader { geometry in
                SplashCanvas(size: geometry.size, revealed: revealed, animation: animation)
            }
            .ignoresSafeArea()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Moko")
        .accessibilityHint("Continue to the app")
        // .task is cancelled by itself if the screen goes away.
        .task { await play() }
    }

    /// Shows the face, reveals the head, waits a moment, then moves on.
    private func play() async {
        do {
            try await Task.sleep(for: .milliseconds(900))      // the blue face screen
            withAnimation(animation) { revealed = true }

            guard autoAdvance else { return }
            try await Task.sleep(for: .milliseconds(2_000))    // the reveal screen
            finish()
        } catch {
            // Task.sleep only throws when the splash was closed early. Nothing to do.
        }
    }

    /// Leaves the splash exactly once.
    private func finish() {
        guard !didFinish else { return }
        didFinish = true
        onFinished()
    }
}

// MARK: - Layout

/// Draws both steps. The numbers below are fractions of the screen,
/// measured from the design. Change them to nudge things up or down.
private struct SplashCanvas: View {
    let size: CGSize
    let revealed: Bool
    let animation: Animation

    var body: some View {
        ZStack {
            MokoColor.surface

            // The Sky block. Full screen at first (its wave edge hangs below the
            // screen), then it slides up to about half the screen.
            WaveBottom()
                .fill(MokoColor.sky)
                .frame(height: revealed ? size.height * 0.52 : size.height + 60)
                .frame(maxHeight: .infinity, alignment: .top)

            // The first splash restores the brown face from the Stitch design.
            MokoFace(unit: size.width * 0.9)
                .scaleEffect(revealed ? 0.68 : 1)
                .position(
                    x: size.width / 2,
                    y: size.height * (revealed ? 0.34 : 0.46)
                )
                .opacity(revealed ? 0 : 1)
                .accessibilityHidden(true)

            // The full mascot appears only after the face-only splash.
            MokoMascot(mood: .wave, size: size.width * 0.62)
                .scaleEffect(revealed ? 1 : 0.72)
                .opacity(revealed ? 1 : 0)
                .position(x: size.width / 2,
                          y: size.height * (revealed ? 0.4 : 0.46))
                .accessibilityHidden(true)

            // The name and tagline fade in a moment after the head.
            VStack(spacing: 8) {
                Text("moko")
                    .font(MokoFont.headlineLG)
                    .tracking(-1)
                Text("Small daily steps for shy moments.")
                    .font(MokoFont.bodyMD)
            }
            .foregroundStyle(MokoColor.night)
            .opacity(revealed ? 1 : 0)
            .offset(y: revealed ? 0 : 12)
            .animation(animation.delay(0.3), value: revealed)
            .position(x: size.width / 2, y: size.height * 0.62)
        }
        .animation(animation, value: revealed)
        .frame(width: size.width, height: size.height)
        // Hides anything that hangs off the screen.
        .clipped()
    }
}

// MARK: - The face (step 1)

/// Moko's face on its own, drawn from shapes so no image file is needed.
/// Everything scales from `unit`, the screen width.
/// The brown and the blush belong to the mascot, not to the app palette.
private struct MokoFace: View {
    let unit: CGFloat

    private let brown = Color(hex: 0x6B4A35)
    private let blush = Color(hex: 0xE29AA0)

    var body: some View {
        ZStack {
            // Left and right: a cheek and an eye (side is -1 for left, 1 for right).
            ForEach([CGFloat(-1), CGFloat(1)], id: \.self) { side in
                Ellipse()
                    .fill(blush)
                    .frame(width: unit * 0.12, height: unit * 0.063)
                    .offset(x: side * unit * 0.244, y: -unit * 0.038)

                Circle()
                    .fill(MokoColor.night)
                    .frame(width: unit * 0.093, height: unit * 0.093)
                    .overlay(alignment: .topLeading) {
                        Circle().fill(.white)
                            .frame(width: unit * 0.036, height: unit * 0.036)
                            .offset(x: unit * 0.012, y: unit * 0.012)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Circle().fill(.white)
                            .frame(width: unit * 0.016, height: unit * 0.016)
                            .offset(x: -unit * 0.012, y: -unit * 0.012)
                    }
                    .offset(x: side * unit * 0.2, y: -unit * 0.133)
            }

            // The brown muzzle with two nostrils and a smile.
            Ellipse()
                .fill(brown)
                .frame(width: unit * 0.258, height: unit * 0.222)

            ForEach([CGFloat(-1), CGFloat(1)], id: \.self) { side in
                Capsule()
                    .fill(MokoColor.night)
                    .frame(width: unit * 0.025, height: unit * 0.012)
                    .offset(x: side * unit * 0.03, y: -unit * 0.05)
            }

            Smile()
                .stroke(MokoColor.night,
                        style: StrokeStyle(lineWidth: unit * 0.012, lineCap: .round))
                .frame(width: unit * 0.1, height: unit * 0.04)
                .offset(y: unit * 0.02)
        }
        // A fixed frame makes the muzzle the center, so scaling shrinks toward it.
        .frame(width: unit, height: unit * 0.5)
    }
}

/// Two small curves with a short line between them, like the smile in the design.
private struct Smile: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let mid = rect.midX
        let top = rect.minY + rect.height * 0.25
        p.move(to: CGPoint(x: mid, y: rect.minY))
        p.addLine(to: CGPoint(x: mid, y: top))
        p.move(to: CGPoint(x: rect.minX, y: top))
        p.addQuadCurve(to: CGPoint(x: mid, y: top), control: CGPoint(x: rect.width * 0.25, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: top), control: CGPoint(x: rect.width * 0.75, y: rect.maxY))
        return p
    }
}

#Preview("Splash") {
    SplashScreenView(autoAdvance: false)
}


// ==========================================================================
// MARK: - OnboardingIntroView
// ==========================================================================


struct OnboardingIntroView: View {
    /// Called when the user taps "Let's go".
    var onLetsBegin: () -> Void = {}
    /// Opens the sign-in screen for returning users.
    var onLogIn: () -> Void = {}

    // True once the screen has faded in.
    @State private var hasAppeared = false
    // Goes up on each tap so the haptic fires.
    @State private var tapTick = 0

    private let topBlue = MokoColor.sky
    private let forest = MokoColor.night
    private let brown = MokoColor.night

    var body: some View {
        GeometryReader { geo in
            // Moko is about 55% of the screen width.
            let imageWidth = min(geo.size.width * 0.55, 240)
            VStack(spacing: 0) {
                Spacer(minLength: 24)

                // Moko stands and waves, fully visible.
                wavingMoko(width: imageWidth)

                // Two lines of headline, centred and roomy.
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    MokoHandwrittenRevealText(text: "Hi", size: 34, color: MokoColor.night)
                    Text(", I'm ")
                        .font(MokoFont.headlineLG)
                        .foregroundStyle(forest)
                    MokoHandwrittenRevealText(text: "Moko", size: 38, color: MokoColor.tangerineEdge)
                }
                    .tracking(-0.5)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                    .padding(.top, 20)

                // One short paragraph with generous line spacing.
                Text("Let's practice real conversations,\none small step at a time")
                    .font(MokoFont.bodyMD)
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
            .background {
                MokoColor.surface.ignoresSafeArea()
                // The same wave as the splash and sign-in.
                WaveBottom()
                    .fill(topBlue)
                    .frame(height: 650)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()
            }
            .opacity(hasAppeared ? 1 : 0)
            .offset(y: hasAppeared ? 0 : 10)
        }
        // Fade the whole page in once.
        .task {
            withAnimation(.easeOut(duration: 0.45)) { hasAppeared = true }
        }
    }

    // MARK: - Moko

    /// Moko's short dance makes the first welcome feel warm.
    private func wavingMoko(width: CGFloat) -> some View {
        MokoAnimatedMascotView(mood: .wave, size: width)
            .frame(width: width, height: width * 1.25)
            .accessibilityHidden(true)
    }

    // MARK: - Button

    private var beginButton: some View {
        VStack(spacing: 14) {
            MokoPrimaryButton(title: "Let's go") {
                tapTick += 1
                onLetsBegin()
            }

            Button(action: onLogIn) {
                Text("Sign in")
                    .font(MokoFont.bodyBold)
                    .foregroundStyle(MokoColor.sky)
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: tapTick)
    }
}

#Preview ("Intro Screen"){
    OnboardingIntroView()
}


struct FontDiagnosticView: View {
    @State private var testMessage = "Waiting for button tap..."
    var body: some View {
        VStack(spacing: 20) {
            Text("SF Pro Rounded Test")
                .font(.custom("Montserrat", size: 36))

            Text(testMessage)
            Button("Test Button") {
                    testMessage = "BUTTON WORKS!"
                    print("BUTTON PRESSED")
                }

            Button("Print Fredoka Font Names") {
                print("🔥 BUTTON ACTION EXECUTED")
                for family in UIFont.familyNames.sorted() {
                    print("FAMILY:", family)
                    print("POSTSCRIPT:", UIFont.fontNames(forFamilyName: family))
                }
            }
        }
        .padding()
    }
}

#Preview{
    FontDiagnosticView()
}

// ==========================================================================
// MARK: - OnboardingAuthView
// ==========================================================================

/// Signs in with Apple and swaps Apple's answer for a Supabase session.
/// Debug builds skip Apple so the simulator can finish onboarding without an Apple ID.
struct MokoAppleSignInButton: View {
    var onStarted: () -> Void
    var onAuthenticated: (String) -> Void
    var onFailure: (String) -> Void
    var onCancelled: () -> Void

    // Remembers the secret for the request on screen, so Supabase can check Apple's answer.
    @State private var nonce = ""

    var body: some View {
        #if DEBUG
        Button {
            onStarted()
            onAuthenticated("debug-apple-skip@moko.local")
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "apple.logo")
                Text("Continue with Apple")
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(.black, in: Capsule())
        }
        .buttonStyle(MokoPressStyle())
        .accessibilityLabel("Continue with Apple")
        #else
        // Apple's own button: it shows the Face ID sheet and hands back a signed token.
        SignInWithAppleButton(.continue) { request in
            do {
                nonce = try AppleSignInNonce.generate()
            } catch {
                onFailure(error.localizedDescription)
                return
            }
            onStarted()
            request.requestedScopes = [.email]
            // Apple only sees the hash; Supabase gets the raw value to prove they match.
            request.nonce = AppleSignInNonce.hash(nonce)
        } onCompletion: { result in
            switch result {
            case .success(let authorization):
                guard
                    let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                    let tokenData = credential.identityToken,
                    let idToken = String(data: tokenData, encoding: .utf8)
                else {
                    onFailure("Apple did not return a sign-in token.")
                    return
                }
                Task {
                    do {
                        let user = try await AuthService().signInWithApple(idToken: idToken, nonce: nonce)
                        onAuthenticated(user.email ?? credential.email ?? "User")
                    } catch {
                        onFailure(error.localizedDescription)
                    }
                }
            case .failure(let error):
                if (error as? ASAuthorizationError)?.code == .canceled {
                    onCancelled()
                } else {
                    onFailure(error.localizedDescription)
                }
            }
        }
        .signInWithAppleButtonStyle(.black)
        .frame(height: 56)
        .clipShape(Capsule())
        #endif
    }

}

struct OnboardingAuthView: View {
    var onAuthenticated: ((String) -> Void)? = nil

    private let auth = AuthService()
    private let googleAuth = GoogleAuthService()

    // These are the credentials for the account being opened.
    @State private var email = ""
    @State private var password = ""
    // This remembers whether the password is visible.
    @State private var isPasswordVisible = false
    // This stops another request while sign-in is running.
    @State private var isAuthenticating = false
    // This shows a message if the sign-in or provider request fails.
    @State private var errorMessage: String?
    // This lets us explain that password recovery is not connected yet.
    @State private var isShowingPasswordResetNotice = false
    // These counters fire the matching haptic feedback.
    @State private var tapTick = 0
    @State private var successTick = 0
    @State private var errorTick = 0

    var body: some View {
        GeometryReader { geometry in
            // The blue hero takes up the same space as the Stitch sign-in design.
            let bandHeight = geometry.size.height * 0.4
            let sheetHeight = geometry.size.height - bandHeight

            ZStack(alignment: .top) {
                MokoColor.surface.ignoresSafeArea()

                WaveBottom()
                    .fill(MokoColor.sky)
                    .frame(height: bandHeight)

                VStack(spacing: 0) {
                    Spacer(minLength: 56)

                    signInSheet(bottomInset: geometry.safeAreaInsets.bottom)
                        .frame(height: sheetHeight)
                        .background(
                            MokoColor.surface,
                            in: UnevenRoundedRectangle(
                                topLeadingRadius: 32,
                                topTrailingRadius: 32,
                                style: .continuous
                            )
                        )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Moko peeks over the sign-in sheet without replacing native navigation.
                MokoAnimatedMascotView(mood: .wave, size: 112)
                    .frame(width: 112, height: 112)
                    .position(
                        x: geometry.size.width / 2,
                        y: bandHeight - 36
                    )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: tapTick)
        .sensoryFeedback(.success, trigger: successTick)
        .sensoryFeedback(.error, trigger: errorTick)
        // Keep the system Back button visible above the sign-in design.
        .toolbar(.visible, for: .navigationBar)
        // Keep the Stitch link visible while being honest that recovery is not wired yet.
        .alert("Forgot password?", isPresented: $isShowingPasswordResetNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Password recovery is not available yet.")
        }
    }

    private func signInSheet(bottomInset: CGFloat) -> some View {
        VStack(spacing: 24) {
            VStack(spacing: 16) {
                VStack(spacing: 4) {
                    Text("Welcome back")
                        .font(.custom("Fredoka", size: 30).weight(.bold))
                        .foregroundStyle(MokoColor.night)

                    Text("Moko's glad you're here.")
                        .font(.custom("DM Sans", size: 14))
                        .foregroundStyle(MokoColor.night.opacity(0.7))
                }
                .multilineTextAlignment(.center)

                VStack(spacing: 8) {
                    appleButton
                    googleButton
                }

                signInDivider

                VStack(spacing: 8) {
                    emailField
                    passwordField
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.custom("DM Sans", size: 14))
                        .foregroundStyle(MokoColor.error)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(spacing: 16) {
                MokoPrimaryButton(title: "Sign in", isEnabled: !isAuthenticating) {
                    tapTick += 1
                    Task { await signInWithEmail() }
                }

                // New people start with "Let's go" on the intro screen, so the
                // account form lives after onboarding instead.
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        // 34 as before, plus the home-indicator space the sheet now reaches into.
        .padding(.bottom, 34 + bottomInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var appleButton: some View {
        MokoAppleSignInButton(
            onStarted: {
                tapTick += 1
                isAuthenticating = true
                errorMessage = nil
            },
            onAuthenticated: { email in
                isAuthenticating = false
                successTick += 1
                onAuthenticated?(email)
            },
            onFailure: { message in
                isAuthenticating = false
                errorTick += 1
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
            tapTick += 1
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
    }

    private var signInDivider: some View {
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
        .accessibilityElement(children: .combine)
    }

    private var emailField: some View {
        TextField("Email address", text: $email)
            .font(MokoFont.bodyMD)
            .foregroundStyle(MokoColor.night)
            .padding(.horizontal, 20)
            .frame(height: 56)
            .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .textContentType(.emailAddress)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    private var passwordField: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Group {
                    if isPasswordVisible {
                        TextField("Password", text: $password)
                    } else {
                        SecureField("Password", text: $password)
                    }
                }
                .font(MokoFont.bodyMD)
                .foregroundStyle(MokoColor.night)
                .textContentType(.password)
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
            .padding(.trailing, 12)
            .frame(height: 56)
            .background(MokoColor.skyTint, in: RoundedRectangle(cornerRadius: 24, style: .continuous))

            HStack {
                Spacer()
                Button {
                    isShowingPasswordResetNotice = true
                } label: {
                    Text("Forgot password?")
                        .font(.custom("DM Sans", size: 12).weight(.medium))
                        .foregroundStyle(MokoColor.night.opacity(0.7))
                        .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @MainActor
    private func signInWithGoogle() async {
        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        do {
            try await googleAuth.signIn()
            let user = try await auth.getCurrentUser()
            successTick += 1
            onAuthenticated?(user.email ?? "User")
        } catch {
            errorTick += 1
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func signInWithEmail() async {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedEmail.contains("@") else {
            errorMessage = "Please enter a valid email address."
            errorTick += 1
            return
        }
        guard !password.isEmpty else {
            errorMessage = "Enter your password."
            errorTick += 1
            return
        }

        isAuthenticating = true
        errorMessage = nil
        defer { isAuthenticating = false }

        do {
            try await auth.signIn(email: trimmedEmail, password: password)
            let user = try await auth.getCurrentUser()
            successTick += 1
            onAuthenticated?(user.email ?? "User")
        } catch {
            errorTick += 1
            errorMessage = error.localizedDescription
        }
    }

}

#Preview {
    OnboardingAuthView()
}

// ==========================================================================
// MARK: - MokoAuthBackdrop
// ==========================================================================


struct MokoAuthBackdrop: View {
    var body: some View {
        MokoColor.surface
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

#Preview {
    MokoAuthBackdrop()
}
