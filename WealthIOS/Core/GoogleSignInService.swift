import GoogleSignIn
import UIKit

enum GoogleSignInError: LocalizedError {
    case notConfigured
    case cancelled
    case missingIDToken
    case noPresenter

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Google Sign-In isn't configured yet. Add your iOS OAuth client ID to Config/Info.plist."
        case .cancelled:
            return nil
        case .missingIDToken:
            return "Google didn't return an ID token. Please try again."
        case .noPresenter:
            return "Unable to open Google Sign-In right now. Please try again."
        }
    }
}

/// Thin wrapper around Google's official `GoogleSignIn` SDK.
///
/// The SDK reads `GIDClientID` and `GIDServerClientID` from Info.plist. The server
/// client ID is the existing web OAuth client, so the ID token audience matches
/// the API's `GOOGLE_CLIENT_ID` check in `POST /auth/google`.
@MainActor
enum GoogleSignInService {
    private static let placeholderPrefix = "REPLACE_WITH"

    static var isConfigured: Bool {
        guard let clientID = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
              !clientID.isEmpty,
              !clientID.hasPrefix(placeholderPrefix),
              clientID.hasSuffix(".apps.googleusercontent.com") else {
            return false
        }
        return true
    }

    static func signIn() async throws -> String {
        guard isConfigured else {
            throw GoogleSignInError.notConfigured
        }
        guard let presenter = topViewController() else {
            throw GoogleSignInError.noPresenter
        }

        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            guard let token = result.user.idToken?.tokenString, !token.isEmpty else {
                throw GoogleSignInError.missingIDToken
            }
            return token
        } catch let error as NSError {
            // GIDSignInErrorCode.kGIDSignInErrorCodeCanceled == -5
            if error.domain == kGIDSignInErrorDomain, error.code == -5 {
                throw GoogleSignInError.cancelled
            }
            throw error
        }
    }

    static func signOut() {
        GIDSignIn.sharedInstance.signOut()
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
        var controller = window?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
}
