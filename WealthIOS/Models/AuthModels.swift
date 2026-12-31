import Foundation

struct AuthUser: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let email: String
    let role: String
    let householdId: String?
    let taxRegime: String
    let taxSlabRate: Double
}

struct AuthResponse: Decodable {
    let user: AuthUser
    let accessToken: String
}

struct MeResponse: Decodable {
    let user: AuthUser
}

struct LoginRequest: Encodable {
    let email: String
    let password: String
}

struct RegisterRequest: Encodable {
    let name: String
    let email: String
    let password: String
    let householdName: String?
}

struct GoogleLoginRequest: Encodable {
    let idToken: String
}

struct SuccessResponse: Decodable {
    let success: Bool
}
