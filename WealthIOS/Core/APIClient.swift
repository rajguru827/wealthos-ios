import CryptoKit
import Foundation

private final class SameOriginRedirectDelegate: NSObject, URLSessionTaskDelegate {
    private struct Origin: Equatable {
        let scheme: String
        let host: String
        let port: Int
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let source = task.originalRequest?.url,
              let destination = request.url,
              destination.user == nil,
              destination.password == nil,
              let sourceOrigin = origin(for: source),
              let destinationOrigin = origin(for: destination),
              sourceOrigin == destinationOrigin else {
            completionHandler(nil)
            return
        }

        completionHandler(request)
    }

    private func origin(for url: URL) -> Origin? {
        guard let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased() else {
            return nil
        }
        let port: Int
        if let explicitPort = url.port {
            port = explicitPort
        } else if scheme == "https" {
            port = 443
        } else if scheme == "http" {
            port = 80
        } else {
            return nil
        }
        return Origin(scheme: scheme, host: host, port: port)
    }
}

@MainActor
final class APIClient {
    static let defaultBaseURL = "https://wealthos-api.vercel.app"
    static let baseURLValidationMessage =
        "Use an HTTPS API URL. HTTP is allowed only for a local development server in Debug builds."
    private static let baseURLDefaultsKey = "wealthos.apiBaseURL"

    private let session: URLSession
    private let keychain = KeychainStore(service: "com.wealthos.ios", account: "access-token")
    private let responseCache: PersistentAPICache?
    private let encoder = JSONEncoder()
    private let decoder: JSONDecoder

    private(set) var accessToken: String?
    var onUnauthenticated: (() -> Void)?
    private var cacheUserID: String?
    private var forcedRefreshDepth = 0

    private static let cacheableReadPaths: Set<String> = [
        "accounts",
        "categories",
        "categories/usage",
        "review/monthly",
        "subcategories",
        "subcategories/usage",
        "transactions",
    ]
    private static let cacheFreshnessInterval: TimeInterval = 5 * 60
    private static let cacheMaximumStaleInterval: TimeInterval = 30 * 24 * 60 * 60

    var baseURLString: String {
        get {
            let configured = UserDefaults.standard.string(forKey: Self.baseURLDefaultsKey) ?? Self.defaultBaseURL
            return Self.normalizedBaseURL(configured) ?? Self.defaultBaseURL
        }
        set {
            _ = updateBaseURL(newValue)
        }
    }

    var hasAccessToken: Bool { accessToken != nil }

    func setCacheUserID(_ userID: String?) {
        guard cacheUserID != userID else { return }
        cacheUserID = userID
        if let userID {
            responseCache?.removeEntries(except: userID, serverURL: baseURLString)
        } else {
            responseCache?.removeAll()
        }
    }

    func setCachedUser(_ user: AuthUser) {
        setCacheUserID(user.id)
        responseCache?.saveUser(user, serverURL: baseURLString)
    }

    func refreshFromServer<T>(_ operation: () async -> T) async -> T {
        forcedRefreshDepth += 1
        defer { forcedRefreshDepth -= 1 }
        return await operation()
    }

    private func clearCurrentCachedResponses() {
        guard let cacheUserID else { return }
        responseCache?.removeAll(userID: cacheUserID, serverURL: baseURLString)
    }

    init(responseCache: PersistentAPICache? = nil) {
        self.responseCache = responseCache ?? PersistentAPICache.make()

        let configuration = URLSessionConfiguration.default
        configuration.httpCookieStorage = HTTPCookieStorage.shared
        configuration.httpShouldSetCookies = true
        configuration.httpCookieAcceptPolicy = .always
        configuration.timeoutIntervalForRequest = 30
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        session = URLSession(
            configuration: configuration,
            delegate: SameOriginRedirectDelegate(),
            delegateQueue: nil
        )

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            guard let date = WealthDate.parseISO(value) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO8601 date: \(value)"
                )
            }
            return date
        }

        accessToken = keychain.read()
    }

    @discardableResult
    func updateBaseURL(_ value: String) -> Bool {
        guard let normalized = Self.normalizedBaseURL(value) else { return false }
        let changed = normalized != baseURLString
        UserDefaults.standard.set(normalized, forKey: Self.baseURLDefaultsKey)
        if changed {
            responseCache?.removeAll()
            cacheUserID = nil
            updateAccessToken(nil)
            clearRefreshCookie()
        }
        return true
    }

    // MARK: - Auth

    func login(email: String, password: String) async throws -> AuthResponse {
        let body = try encoder.encode(LoginRequest(email: email, password: password))
        let response: AuthResponse = try await request(
            method: "POST",
            path: "auth/login",
            body: body,
            authorized: false
        )
        updateAccessToken(response.accessToken)
        return response
    }

    func register(name: String, email: String, password: String, householdName: String?) async throws -> AuthResponse {
        let requestBody = RegisterRequest(
            name: name,
            email: email,
            password: password,
            householdName: householdName?.trimmedNilIfEmpty
        )
        let body = try encoder.encode(requestBody)
        let response: AuthResponse = try await request(
            method: "POST",
            path: "auth/register",
            body: body,
            authorized: false
        )
        updateAccessToken(response.accessToken)
        return response
    }

    func googleLogin(idToken: String) async throws -> AuthResponse {
        let body = try encoder.encode(GoogleLoginRequest(idToken: idToken))
        let response: AuthResponse = try await request(
            method: "POST",
            path: "auth/google",
            body: body,
            authorized: false
        )
        updateAccessToken(response.accessToken)
        return response
    }

    func me() async throws -> AuthUser {
        let response: MeResponse = try await request(method: "GET", path: "auth/me")
        return response.user
    }

    func restoreSession() async throws -> AuthUser? {
        if accessToken != nil {
            do {
                let user = try await me()
                setCachedUser(user)
                return user
            } catch APIError.unauthenticated {
                return nil
            } catch let error as APIError where error.isNetworkError {
                if let cachedUser = restoreCachedUser() {
                    return cachedUser
                }
                throw error
            }
        }

        do {
            let response = try await refreshSession()
            setCachedUser(response.user)
            return response.user
        } catch let error as APIError {
            if case .server(let code, _) = error, code == 401 || code == 403 {
                clearSessionAndNotify()
                return nil
            }
            if case .unauthenticated = error {
                clearSessionAndNotify()
                return nil
            }
            if error.isNetworkError, let cachedUser = restoreCachedUser() {
                return cachedUser
            }
            throw error
        }
    }

    private func restoreCachedUser() -> AuthUser? {
        guard let user = responseCache?.cachedUser(serverURL: baseURLString) else {
            return nil
        }
        setCacheUserID(user.id)
        return user
    }

    func logout() async {
        responseCache?.removeAll()
        cacheUserID = nil
        _ = try? await send(
            method: "POST",
            path: "auth/logout",
            authorized: false,
            canRefresh: false
        )
        updateAccessToken(nil)
        clearRefreshCookie()
    }

    // MARK: - Review

    func monthlyReview(month: String) async throws -> MonthlyReview {
        try await request(
            method: "GET",
            path: "review/monthly",
            query: [URLQueryItem(name: "month", value: month)]
        )
    }

    // MARK: - Transactions

    func transactions(type: TransactionType? = nil, limit: Int = 100) async throws -> TransactionsResponse {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let type {
            query.append(URLQueryItem(name: "type", value: type.rawValue))
        }
        return try await request(method: "GET", path: "transactions", query: query)
    }

    func createTransaction(
        accountId: String,
        toAccountId: String? = nil,
        date: Date,
        amountPaise: Int,
        type: TransactionType,
        categoryId: String?,
        subCategory: String?,
        description: String?
    ) async throws -> Transaction {
        let payload = CreateTransactionRequest(
            accountId: accountId,
            toAccountId: toAccountId?.trimmedNilIfEmpty,
            date: WealthDate.apiDateString(from: date),
            amount: amountPaise,
            type: type.rawValue,
            categoryId: categoryId,
            subCategory: subCategory?.trimmedNilIfEmpty,
            description: description?.trimmedNilIfEmpty
        )
        let body = try encoder.encode(payload)
        let response: CreateTransactionResponse = try await request(
            method: "POST",
            path: "transactions",
            body: body
        )
        return response.transaction
    }

    func updateTransaction(
        id: String,
        accountId: String,
        toAccountId: String?,
        date: Date,
        amountPaise: Int,
        type: TransactionType,
        categoryId: String?,
        subCategory: String?,
        description: String?
    ) async throws -> Transaction {
        let payload = UpdateTransactionRequest(
            accountId: accountId,
            toAccountId: toAccountId?.trimmedNilIfEmpty,
            date: WealthDate.apiDateString(from: date),
            amount: amountPaise,
            type: type.rawValue,
            categoryId: categoryId?.trimmedNilIfEmpty,
            subCategory: subCategory?.trimmedNilIfEmpty,
            description: description?.trimmedNilIfEmpty
        )
        let body = try encoder.encode(payload)
        let response: CreateTransactionResponse = try await request(
            method: "PATCH",
            path: "transactions/\(id)",
            body: body
        )
        return response.transaction
    }

    func deleteTransaction(id: String) async throws {
        let _: DeleteTransactionResponse = try await request(
            method: "DELETE",
            path: "transactions/\(id)"
        )
    }

    // MARK: - Accounts

    func accounts() async throws -> [Account] {
        let response: AccountsResponse = try await request(method: "GET", path: "accounts")
        return response.accounts
    }

    func createAccount(
        name: String,
        type: AccountType,
        bank: String?,
        mask: String?,
        role: String?,
        openingBalancePaise: Int
    ) async throws -> Account {
        let payload = CreateAccountRequest(
            name: name,
            type: type.rawValue,
            bank: bank?.trimmedNilIfEmpty,
            mask: mask?.trimmedNilIfEmpty,
            role: role?.trimmedNilIfEmpty,
            balance: openingBalancePaise
        )
        let body = try encoder.encode(payload)
        let response: AccountResponse = try await request(
            method: "POST",
            path: "accounts",
            body: body
        )
        return response.account
    }

    func updateAccount(
        id: String,
        name: String,
        type: AccountType,
        bank: String,
        mask: String,
        role: String
    ) async throws -> Account {
        let payload = UpdateAccountRequest(
            name: name,
            type: type.rawValue,
            bank: bank.trimmingCharacters(in: .whitespacesAndNewlines),
            mask: mask.trimmingCharacters(in: .whitespacesAndNewlines),
            role: role.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let body = try encoder.encode(payload)
        let response: AccountResponse = try await request(
            method: "PATCH",
            path: "accounts/\(id)",
            body: body
        )
        return response.account
    }

    func deleteAccount(id: String) async throws {
        let _: SuccessResponse = try await request(method: "DELETE", path: "accounts/\(id)")
    }

    // MARK: - Categories

    func categories() async throws -> [Category] {
        let response: CategoriesResponse = try await request(method: "GET", path: "categories")
        return response.categories
    }

    func categoryUsage() async throws -> [CategoryUsage] {
        let response: CategoryUsageResponse = try await request(method: "GET", path: "categories/usage")
        return response.usage
    }

    func createCategory(
        name: String,
        type: TransactionType,
        color: String,
        icon: String
    ) async throws -> Category {
        let payload = CategoryRequest(
            name: name,
            type: type.rawValue,
            color: color,
            icon: icon
        )
        let body = try encoder.encode(payload)
        let response: CategoryResponse = try await request(
            method: "POST",
            path: "categories",
            body: body
        )
        return response.category
    }

    func updateCategory(
        id: String,
        name: String,
        type: TransactionType,
        color: String,
        icon: String
    ) async throws -> Category {
        let payload = CategoryRequest(
            name: name,
            type: type.rawValue,
            color: color,
            icon: icon
        )
        let body = try encoder.encode(payload)
        let response: CategoryResponse = try await request(
            method: "PATCH",
            path: "categories/\(id)",
            body: body
        )
        return response.category
    }

    func deleteCategory(id: String) async throws {
        let _: SuccessResponse = try await request(method: "DELETE", path: "categories/\(id)")
    }

    // MARK: - Subcategories

    func subcategories(categoryId: String? = nil) async throws -> [Subcategory] {
        var query: [URLQueryItem] = []
        if let categoryId {
            query.append(URLQueryItem(name: "categoryId", value: categoryId))
        }
        let response: SubcategoriesResponse = try await request(
            method: "GET",
            path: "subcategories",
            query: query
        )
        return response.subcategories
    }

    func subcategoryUsage(categoryId: String? = nil) async throws -> [SubcategoryUsage] {
        var query: [URLQueryItem] = []
        if let categoryId {
            query.append(URLQueryItem(name: "categoryId", value: categoryId))
        }
        let response: SubcategoryUsageResponse = try await request(
            method: "GET",
            path: "subcategories/usage",
            query: query
        )
        return response.usage
    }

    func createSubcategory(
        categoryId: String,
        name: String,
        color: String,
        icon: String
    ) async throws -> Subcategory {
        let payload = CreateSubcategoryRequest(
            categoryId: categoryId,
            name: name,
            color: color,
            icon: icon
        )
        let body = try encoder.encode(payload)
        let response: SubcategoryResponse = try await request(
            method: "POST",
            path: "subcategories",
            body: body
        )
        return response.subcategory
    }

    func updateSubcategory(
        id: String,
        name: String,
        color: String,
        icon: String
    ) async throws -> Subcategory {
        let payload = UpdateSubcategoryRequest(
            name: name,
            color: color,
            icon: icon
        )
        let body = try encoder.encode(payload)
        let response: SubcategoryResponse = try await request(
            method: "PATCH",
            path: "subcategories/\(id)",
            body: body
        )
        return response.subcategory
    }

    func deleteSubcategory(id: String) async throws {
        let _: SuccessResponse = try await request(method: "DELETE", path: "subcategories/\(id)")
    }

    func syncSubcategories() async throws -> Int {
        let response: SyncSubcategoriesResponse = try await request(
            method: "POST",
            path: "subcategories/sync"
        )
        return response.created
    }

    // MARK: - Core request handling

    private func refreshSession() async throws -> AuthResponse {
        let data = try await send(
            method: "POST",
            path: "auth/refresh",
            authorized: false,
            canRefresh: false
        )
        let response = try decode(AuthResponse.self, from: data)
        updateAccessToken(response.accessToken)
        return response
    }

    private func request<T: Decodable>(
        method: String,
        path: String,
        query: [URLQueryItem] = [],
        body: Data? = nil,
        authorized: Bool = true
    ) async throws -> T {
        let isRead = method.uppercased() == "GET"
        let canCache = isRead &&
            authorized &&
            Self.cacheableReadPaths.contains(path) &&
            cacheUserID != nil
        let cacheKey = canCache ? responseCacheKey(path: path, query: query) : nil
        var cachedPayload = cacheKey.flatMap { responseCache?.payload(for: $0) }

        if let cacheKey,
           let freshPayload = cachedPayload,
           forcedRefreshDepth == 0,
           Date().timeIntervalSince(freshPayload.savedAt) <= Self.cacheFreshnessInterval {
            do {
                return try decode(T.self, from: freshPayload.data)
            } catch {
                responseCache?.remove(key: cacheKey)
                cachedPayload = nil
            }
        }

        do {
            let data = try await send(
                method: method,
                path: path,
                query: query,
                body: body,
                authorized: authorized,
                canRefresh: authorized
            )
            if let cacheKey, let cacheUserID {
                responseCache?.save(
                    data,
                    for: cacheKey,
                    userID: cacheUserID,
                    serverURL: baseURLString,
                    now: Date()
                )
            } else if !isRead {
                clearCurrentCachedResponses()
            }
            return try decode(T.self, from: data)
        } catch {
            let cacheAge = cachedPayload.map { Date().timeIntervalSince($0.savedAt) }
            guard let cachedPayload,
                  let apiError = error as? APIError,
                  apiError.isNetworkError,
                  let cacheAge,
                  cacheAge <= Self.cacheMaximumStaleInterval else {
                throw error
            }
            do {
                return try decode(T.self, from: cachedPayload.data)
            } catch {
                if let cacheKey {
                    responseCache?.remove(key: cacheKey)
                }
                throw error
            }
        }
    }

    private func responseCacheKey(path: String, query: [URLQueryItem]) -> String? {
        guard let userID = cacheUserID,
              let url = try? buildURL(path: path, query: query) else {
            return nil
        }
        let material = "\(baseURLString)\u{1F}\(userID)\u{1F}\(url.absoluteString)"
        let digest = SHA256.hash(data: Data(material.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func send(
        method: String,
        path: String,
        query: [URLQueryItem] = [],
        body: Data? = nil,
        authorized: Bool = true,
        canRefresh: Bool = true
    ) async throws -> Data {
        let url = try buildURL(path: path, query: query)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("wealthos", forHTTPHeaderField: "x-requested-with")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if authorized, let accessToken {
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw APIError.network
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.decoding
        }

        if http.statusCode == 401, authorized {
            if canRefresh {
                do {
                    _ = try await refreshSession()
                    return try await send(
                        method: method,
                        path: path,
                        query: query,
                        body: body,
                        authorized: true,
                        canRefresh: false
                    )
                } catch let refreshError as APIError {
                    if case .server(let code, _) = refreshError, code == 401 || code == 403 {
                        clearSessionAndNotify()
                        throw APIError.unauthenticated
                    }
                    if case .unauthenticated = refreshError {
                        clearSessionAndNotify()
                        throw APIError.unauthenticated
                    }
                    throw refreshError
                }
            }

            clearSessionAndNotify()
            throw APIError.unauthenticated
        }

        guard (200...299).contains(http.statusCode) else {
            throw APIError.server(
                statusCode: http.statusCode,
                message: errorMessage(from: data, statusCode: http.statusCode)
            )
        }

        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw APIError.decoding
        }
    }

    private func buildURL(path: String, query: [URLQueryItem]) throws -> URL {
        guard let base = Self.normalizedBaseURL(baseURLString),
              let baseURL = URL(string: base),
              var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }

        var basePath = components.path
        while basePath.hasSuffix("/") {
            basePath.removeLast()
        }
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = basePath + "/" + cleanPath
        components.queryItems = query.isEmpty ? nil : query

        guard let url = components.url else { throw APIError.invalidURL }
        return url
    }

    private static func normalizedBaseURL(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty,
              components.user == nil,
              components.password == nil,
              components.percentEncodedQuery == nil,
              components.percentEncodedFragment == nil,
              components.port.map({ (1...65_535).contains($0) }) ?? true else {
            return nil
        }

        switch scheme {
        case "https":
            break
        case "http":
            #if DEBUG
            guard isLocalDevelopmentHost(host) else { return nil }
            #else
            return nil
            #endif
        default:
            return nil
        }

        components.scheme = scheme
        components.host = host
        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path
        return components.string
    }

    private static func isLocalDevelopmentHost(_ host: String) -> Bool {
        if host == "localhost" ||
            host.hasSuffix(".localhost") ||
            host.hasSuffix(".local") ||
            host == "::1" {
            return true
        }

        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ (0...255).contains($0) }) else {
            return false
        }
        if octets[0] == 10 || octets[0] == 127 {
            return true
        }
        if octets[0] == 172, (16...31).contains(octets[1]) {
            return true
        }
        return octets[0] == 192 && octets[1] == 168
    }

    private func errorMessage(from data: Data, statusCode: Int) -> String {
        struct ErrorPayload: Decodable {
            let message: String?

            enum CodingKeys: String, CodingKey {
                case message
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                if let text = try? container.decode(String.self, forKey: .message) {
                    message = text
                } else if let list = try? container.decode([String].self, forKey: .message) {
                    message = list.joined(separator: "\n")
                } else {
                    message = nil
                }
            }
        }

        if let payload = try? JSONDecoder().decode(ErrorPayload.self, from: data),
           let message = payload.message,
           !message.isEmpty {
            return message
        }
        return "Request failed (HTTP \(statusCode))."
    }

    private func updateAccessToken(_ token: String?) {
        accessToken = token
        if let token {
            _ = keychain.save(token)
        } else {
            _ = keychain.delete()
        }
    }

    private func clearSessionAndNotify() {
        updateAccessToken(nil)
        clearRefreshCookie()
        responseCache?.removeAll()
        cacheUserID = nil
        onUnauthenticated?()
    }

    private func clearRefreshCookie() {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        for cookie in cookies where cookie.name == "wealthos_refresh" {
            HTTPCookieStorage.shared.deleteCookie(cookie)
        }
    }
}
