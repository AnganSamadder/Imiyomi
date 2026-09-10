import Foundation

/// The four review queue policies exposed by WaniKani's App Settings.
public enum ReviewPresentationOrder: String, CaseIterable, Sendable, Hashable, Identifiable {
    case shuffled
    case apprenticeFirst
    case lowerSRSStagesFirst
    case lowerLevelsFirst

    /// Stable identity used by persisted settings and SwiftUI controls.
    public var id: String { rawValue }

    /// The label used by WaniKani's review-order setting.
    public var displayName: String {
        switch self {
        case .shuffled: "Shuffled"
        case .apprenticeFirst: "Apprentice First"
        case .lowerSRSStagesFirst: "Lower SRS Stages First"
        case .lowerLevelsFirst: "Lower Levels First"
        }
    }

    /// A compact explanation of the selected queue priority.
    public var explanation: String {
        switch self {
        case .shuffled:
            "Randomizes the full queue."
        case .apprenticeFirst:
            "Serves Apprentice items first, then shuffles the rest."
        case .lowerSRSStagesFirst:
            "Serves Apprentice, Guru, Master, then Enlightened."
        case .lowerLevelsFirst:
            "Prioritizes items from lower WaniKani levels."
        }
    }

    /// Lower values are served first; equal-priority items retain their randomized bucket order.
    public func priority(srsStage: Int, subjectLevel: Int) -> Int {
        switch self {
        case .shuffled:
            0
        case .apprenticeFirst:
            (1...4).contains(srsStage) ? 0 : 1
        case .lowerSRSStagesFirst:
            srsStage
        case .lowerLevelsFirst:
            subjectLevel
        }
    }
}
