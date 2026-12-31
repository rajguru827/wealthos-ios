import Foundation
import Observation

@MainActor
@Observable
final class AuthStore {
    enum Phase: Equatable {
        case loading
        case signedOut
        case signedIn
    }

    var phase: Phase = .loading
    var user: AuthUser?
    var errorMessage: String?
    var isSubmitting = false

    let api: APIClient

    init(api: APIClient? = nil) {
        let client = api ?? APIClient()
        self.api = client
        client.onUnauthenticated = { [weak self] in
            guard let self else { return }
            self.user = nil
            self.phase = .signedOut
            self.errorMessage = "Your session expired. Please sign in again."
        }
    }

    func bootstrap() async {
        phase = .loading
        do {
            if let restoredUser = try await api.restoreSession() {
                user = restoredUser
                phase = .signedIn
            } else {
                user = nil
                phase = .signedOut
            }
        } catch is CancellationError {
            return
        } catch {
            user = nil
            errorMessage = error.localizedDescription
            phase = .signedOut
        }
    }

    func signIn(email: String, password: String) async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        do {
            let response = try await api.login(email: normalizedEmail, password: password)
            user = response.user
            api.setCachedUser(response.user)
            phase = .signedIn
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func register(name: String, email: String, password: String, householdName: String) async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        do {
            let response = try await api.register(
                name: trimmedName,
                email: normalizedEmail,
                password: password,
                householdName: householdName
            )
            user = response.user
            api.setCachedUser(response.user)
            phase = .signedIn
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signInWithGoogle() async {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }

        do {
            let idToken = try await GoogleSignInService.signIn()
            let response = try await api.googleLogin(idToken: idToken)
            user = response.user
            api.setCachedUser(response.user)
            phase = .signedIn
        } catch GoogleSignInError.cancelled {
            // The user dismissed the Google sheet; no error to show.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() async {
        isSubmitting = true
        await api.logout()
        GoogleSignInService.signOut()
        user = nil
        api.setCacheUserID(nil)
        errorMessage = nil
        phase = .signedOut
        isSubmitting = false
    }

    func updateBaseURL(_ value: String) -> Bool {
        let previousURL = api.baseURLString
        guard api.updateBaseURL(value) else { return false }
        guard previousURL != api.baseURLString else { return true }

        user = nil
        phase = .signedOut
        errorMessage = "The API server changed. Sign in again to continue."
        return true
    }
}
