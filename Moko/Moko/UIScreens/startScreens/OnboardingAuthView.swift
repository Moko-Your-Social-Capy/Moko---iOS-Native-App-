//
//  OnboardingAuthView.swift
//  Moko
//
//  Start screen: log in or sign up with Supabase, Apple, or Google.
//  Backend calls are unchanged; only the look changed.
//

import SwiftUI
import Supabase
import Auth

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
                              text: $email, contentType: .emailAddress, isBusy: isAuthenticating)
                MokoAuthField(icon: "lock.fill", placeholder: "Password (min 6)",
                              text: $password, isSecure: true, contentType: .password, isBusy: isAuthenticating)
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
                MokoTheme.playFeedback(.medium)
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
            MokoTheme.playNotificationFeedback(.success)
            if let user = user { onAuthenticated?(user) }
            onContinueWithGoogle?()
        } catch {
            MokoTheme.playNotificationFeedback(.error)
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
            MokoTheme.playNotificationFeedback(.success)
            onAuthenticated?(user)
        } catch {
            MokoTheme.playNotificationFeedback(.error)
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
