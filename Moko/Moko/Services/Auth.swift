//
//  Auth.swift
//  Moko
//
//  Everything about accounts and sign-in: the one Supabase client, email
//  sign up/in, Google sign-in, and account deletion. Merged from the former
//  AuthService, GoogleAuthService and SupabaseManager files.
//

import Foundation
import Supabase
import Auth
import GoogleSignIn
import CryptoKit
import Security
import UIKit


// ==========================================================================
// MARK: - SupabaseManager
// ==========================================================================


final class SupabaseManager {
    /// One shared copy for the whole app (a "singleton").
    static let shared = SupabaseManager()

    /// Address of our Supabase project. Edge Functions live under this too.
    static let projectURL: URL = {
        // `URL(string:)` returns nil only if the text is not a valid web address.
        // This text never changes, so if it fails we made a typo and want to know right away.
        guard let url = URL(string: "https://qyxnhmnfzcxbtphzwsiq.supabase.co") else {
            fatalError("The Supabase project URL is not a valid URL.")
        }
        return url
    }()

    /// The public ("publishable") key. It is safe in the app; Supabase row rules protect the data.
    static let publishableKey = "sb_publishable_FQ9z4QOjVYI-KUG_sRnujQ_kRI-In5P"

    /// The Supabase client: use `.auth` for sign in and `.from("table")` for data.
    let client: SupabaseClient

    // `private init` stops anyone from making a second copy by accident.
    private init() {
        client = SupabaseClient(
            supabaseURL: Self.projectURL,
            supabaseKey: Self.publishableKey
        )
    }
}

// ==========================================================================
// MARK: - AuthService
// ==========================================================================


final class AuthService {
    private let supabase = SupabaseManager.shared.client

    /// Creates a new account with email and password.
    func signUp(email: String, password: String) async throws -> User? {
        let response = try await supabase.auth.signUp(
            email: email,
            password: password
        )
        return response.session?.user
    }

    /// Signs in to an existing account.
    func signIn(email: String, password: String) async throws {
        try await supabase.auth.signIn(
            email: email,
            password: password
        )
    }

    /// Exchanges Apple's identity token for a signed-in Supabase session.
    func signInWithApple(idToken: String, nonce: String) async throws -> User {
        let session = try await supabase.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(
                provider: .apple,
                idToken: idToken,
                nonce: nonce
            )
        )
        return session.user
    }

    /// Signs out on this phone. Data stays saved on the server.
    func signOut() async throws {
        // Forget how the last account signed in, so the next one's method is shown, not this one's.
        UserDefaults.standard.removeObject(forKey: "moko.signInMethod")
        UserDefaults.standard.removeObject(forKey: "moko.signInEmail")
        try await supabase.auth.signOut()
    }

    /// True when a sign-in is saved on this phone. Reads local storage only, so it
    /// works offline. Someone who skipped the account step has none.
    var hasSavedAccount: Bool {
        supabase.auth.currentSession != nil
    }

    /// The signed-in user. Throws if nobody is signed in.
    func getCurrentUser() async throws -> User {
        try await supabase.auth.session.user
    }

    /// Calls the authenticated Supabase Edge Function. The function must be
    /// deployed with SUPABASE_SERVICE_ROLE_KEY configured on the server.
    /// (Code: `supabase/functions/delete-account/index.ts`.)
    func deleteAccount() async throws {
        // The session holds the user's login token, which proves who is asking.
        let session = try await supabase.auth.session

        let url = SupabaseManager.projectURL.appending(path: "functions/v1/delete-account")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(SupabaseManager.publishableKey, forHTTPHeaderField: "apikey")
        request.httpBody = Data("{}".utf8)

        // Send the request and wait for the answer.
        let (_, response) = try await URLSession.shared.data(for: request)

        // Any status outside 200–299 means the server said no.
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
    }
}

/// Makes the one-time value Apple uses to protect each sign-in request.
enum AppleSignInNonce {
    enum NonceError: LocalizedError {
        case randomGenerationFailed

        var errorDescription: String? {
            "A secure Apple sign-in request could not be created."
        }
    }

    static func generate() throws -> String {
        let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var bytes = [UInt8](repeating: 0, count: 32)

        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw NonceError.randomGenerationFailed
        }

        return bytes.map { String(alphabet[Int($0) % alphabet.count]) }.joined()
    }

    static func hash(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }
}

// ==========================================================================
// MARK: - GoogleAuthService
// ==========================================================================


final class GoogleAuthService {
    private let supabase = SupabaseManager.shared.client

    /// Our app's IDs from the Google Cloud console.
    /// `clientID` is the iOS app, `serverClientID` is the one Supabase checks.
    private let configuration = GIDConfiguration(
        clientID: "431501174320-7d0a18atrmlqedt15le8039j21qdkdih.apps.googleusercontent.com",
        serverClientID: "431501174320-5fihd9ep0guqbkd8t4ihosg8ije0uo6j.apps.googleusercontent.com"
    )

    /// The two things that can go wrong before Supabase is even called.
    enum GoogleAuthError: LocalizedError {
        case noPresenter
        case missingIDToken

        var errorDescription: String? {
            switch self {
            case .noPresenter: "Unable to find a view controller for Google Sign-In."
            case .missingIDToken: "Google did not return an ID token."
            }
        }
    }

    // @MainActor: this touches windows and screens, which must happen on the main thread.
    @MainActor
    func signIn() async throws {
        // Google's SDK is UIKit-based and needs a UIViewController to show its sheet on.
        // SwiftUI has no option for this, so we look up the app's current window.
        guard
            let windowScene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive }),
            let window = windowScene.windows.first(where: \.isKeyWindow),
            let presenter = window.rootViewController
        else {
            throw GoogleAuthError.noPresenter
        }

        GIDSignIn.sharedInstance.configuration = configuration

        // Shows the Google sheet and waits until the user finishes or cancels.
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)

        guard let idToken = result.user.idToken?.tokenString else {
            throw GoogleAuthError.missingIDToken
        }

        // Swap Google's tokens for a Supabase session (this signs the user in to Moko).
        try await supabase.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(
                provider: .google,
                idToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )
        )
    }
}
