/// Controls access to offline study while retaining existing account data.
public enum OfflineStudyAvailability: Equatable, Sendable {
    case onlineOnly
    case enabled

    public static let production: Self = .onlineOnly
}
