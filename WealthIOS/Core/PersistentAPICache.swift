import Foundation
import SwiftData

@Model
final class APICacheRecord {
    @Attribute(.unique) var cacheKey: String
    var userID: String
    var serverURL: String
    var payload: Data
    var savedAt: Date

    init(cacheKey: String, userID: String, serverURL: String, payload: Data, savedAt: Date) {
        self.cacheKey = cacheKey
        self.userID = userID
        self.serverURL = serverURL
        self.payload = payload
        self.savedAt = savedAt
    }
}

@Model
final class APICacheUser {
    @Attribute(.unique) var serverURL: String
    var userID: String
    var payload: Data
    var savedAt: Date

    init(serverURL: String, userID: String, payload: Data, savedAt: Date) {
        self.serverURL = serverURL
        self.userID = userID
        self.payload = payload
        self.savedAt = savedAt
    }
}

struct CachedAPIPayload {
    let data: Data
    let savedAt: Date
}

@MainActor
final class PersistentAPICache {
    private let container: ModelContainer
    private let context: ModelContext

    private init(container: ModelContainer) {
        self.container = container
        context = ModelContext(container)
    }

    static func make() -> PersistentAPICache? {
        let fileManager = FileManager.default
        guard let appSupport = try? fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ) else {
            return nil
        }

        let cacheDirectory = appSupport.appendingPathComponent("WealthOSCache", isDirectory: true)
        do {
            try fileManager.createDirectory(
                at: cacheDirectory,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.complete]
            )
            try? fileManager.setAttributes(
                [.protectionKey: FileProtectionType.complete],
                ofItemAtPath: cacheDirectory.path
            )
            var directoryValues = URLResourceValues()
            directoryValues.isExcludedFromBackup = true
            var protectedDirectory = cacheDirectory
            try? protectedDirectory.setResourceValues(directoryValues)

            let schema = Schema([APICacheRecord.self, APICacheUser.self])
            let storeURL = cacheDirectory.appendingPathComponent("responses.store")
            let configuration = ModelConfiguration(
                "WealthOSResponseCache",
                schema: schema,
                url: storeURL,
                cloudKitDatabase: .none
            )
            let container = try ModelContainer(for: schema, configurations: [configuration])
            return PersistentAPICache(container: container)
        } catch {
            return nil
        }
    }

    func payload(for key: String) -> CachedAPIPayload? {
        let descriptor = FetchDescriptor<APICacheRecord>(
            predicate: #Predicate { $0.cacheKey == key }
        )
        guard let records = try? context.fetch(descriptor),
              let record = records.first else {
            return nil
        }
        return CachedAPIPayload(data: record.payload, savedAt: record.savedAt)
    }

    func save(_ payload: Data, for key: String, userID: String, serverURL: String, now: Date) {
        let descriptor = FetchDescriptor<APICacheRecord>(
            predicate: #Predicate { $0.cacheKey == key }
        )
        if let records = try? context.fetch(descriptor),
           let record = records.first {
            record.payload = payload
            record.savedAt = now
            record.userID = userID
            record.serverURL = serverURL
        } else {
            context.insert(
                APICacheRecord(
                    cacheKey: key,
                    userID: userID,
                    serverURL: serverURL,
                    payload: payload,
                    savedAt: now
                )
            )
        }
        try? context.save()
        removeExpired(before: now.addingTimeInterval(-30 * 24 * 60 * 60))
    }

    func cachedUser(serverURL: String, now: Date = Date()) -> AuthUser? {
        let descriptor = FetchDescriptor<APICacheUser>(
            predicate: #Predicate { $0.serverURL == serverURL }
        )
        guard let users = try? context.fetch(descriptor),
              let record = users.first,
              now.timeIntervalSince(record.savedAt) <= 30 * 24 * 60 * 60 else {
            return nil
        }
        return try? JSONDecoder().decode(AuthUser.self, from: record.payload)
    }

    func saveUser(_ user: AuthUser, serverURL: String, now: Date = Date()) {
        guard let payload = try? JSONEncoder().encode(user) else { return }
        let descriptor = FetchDescriptor<APICacheUser>(
            predicate: #Predicate { $0.serverURL == serverURL }
        )
        if let users = try? context.fetch(descriptor),
           let record = users.first {
            record.userID = user.id
            record.payload = payload
            record.savedAt = now
        } else {
            context.insert(
                APICacheUser(
                    serverURL: serverURL,
                    userID: user.id,
                    payload: payload,
                    savedAt: now
                )
            )
        }
        try? context.save()
    }

    func remove(key: String) {
        let descriptor = FetchDescriptor<APICacheRecord>(
            predicate: #Predicate { $0.cacheKey == key }
        )
        if let records = try? context.fetch(descriptor) {
            records.forEach(context.delete)
            try? context.save()
        }
    }

    func removeAll() {
        if let records = try? context.fetch(FetchDescriptor<APICacheRecord>()) {
            records.forEach(context.delete)
        }
        if let users = try? context.fetch(FetchDescriptor<APICacheUser>()) {
            users.forEach(context.delete)
        }
        try? context.save()
    }

    func removeAll(userID: String, serverURL: String) {
        let descriptor = FetchDescriptor<APICacheRecord>(
            predicate: #Predicate {
                $0.userID == userID && $0.serverURL == serverURL
            }
        )
        if let records = try? context.fetch(descriptor) {
            records.forEach(context.delete)
        }
        let userDescriptor = FetchDescriptor<APICacheUser>(
            predicate: #Predicate {
                $0.userID == userID && $0.serverURL == serverURL
            }
        )
        if let users = try? context.fetch(userDescriptor) {
            users.forEach(context.delete)
        }
        try? context.save()
    }

    func removeEntries(except userID: String, serverURL: String) {
        let descriptor = FetchDescriptor<APICacheRecord>(
            predicate: #Predicate {
                $0.userID != userID || $0.serverURL != serverURL
            }
        )
        if let records = try? context.fetch(descriptor) {
            records.forEach(context.delete)
        }
        let userDescriptor = FetchDescriptor<APICacheUser>(
            predicate: #Predicate {
                $0.userID != userID || $0.serverURL != serverURL
            }
        )
        if let users = try? context.fetch(userDescriptor) {
            users.forEach(context.delete)
        }
        try? context.save()
    }

    private func removeExpired(before cutoff: Date) {
        let descriptor = FetchDescriptor<APICacheRecord>(
            predicate: #Predicate { $0.savedAt < cutoff }
        )
        if let records = try? context.fetch(descriptor) {
            records.forEach(context.delete)
        }
        let userDescriptor = FetchDescriptor<APICacheUser>(
            predicate: #Predicate { $0.savedAt < cutoff }
        )
        if let users = try? context.fetch(userDescriptor) {
            users.forEach(context.delete)
        }
        try? context.save()
    }
}
