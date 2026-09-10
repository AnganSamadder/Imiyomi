import Foundation


struct SettingsSyncAttemptRecord: Codable, Equatable, Sendable {
    enum Failure: String, Codable, Equatable, Sendable {
        case offline
        case server
        case rateLimited
        case unknown

        fileprivate var settingsFailure: SettingsSyncAttemptFailure {
            switch self {
            case .offline: .offline
            case .server: .server
            case .rateLimited: .rateLimited
            case .unknown: .unknown
            }
        }

        init(_ failure: RootBootstrapFailure) {
            switch failure.kind {
            case .offline: self = .offline
            case .server: self = .server
            case .rateLimited: self = .rateLimited
            case .other: self = .unknown
            }
        }
    }

    let accountScope: String
    let failure: Failure
    let attemptedAt: Date
}

@MainActor
final class UserDefaultsSettingsSyncAttemptStore {
    private let defaults: UserDefaults
    private let key: String

    init(defaults: UserDefaults, key: String) {
        self.defaults = defaults
        self.key = key
    }

    func load(accountScope: String) -> SettingsSyncAttemptRecord? {
        guard let data = defaults.data(forKey: key),
              let record = try? JSONDecoder().decode(SettingsSyncAttemptRecord.self, from: data),
              record.accountScope == accountScope else {
            return nil
        }
        return record
    }

    func save(_ record: SettingsSyncAttemptRecord) {
        guard !record.accountScope.isEmpty,
              let data = try? JSONEncoder().encode(record) else {
            return
        }
        defaults.set(data, forKey: key)
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }
}

enum SettingsSyncAttemptFailure: Equatable, Sendable {
    case offline
    case server
    case rateLimited
    case unknown

    var detail: String {
        switch self {
        case .offline:
            "The last sync could not connect."
        case .server:
            "WaniKani was unavailable during the last sync."
        case .rateLimited:
            "WaniKani asked the app to wait before syncing again."
        case .unknown:
            "The last sync could not be completed."
        }
    }
}
