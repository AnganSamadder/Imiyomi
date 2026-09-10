enum ProgressDestination: String, Hashable, Sendable {
    case levelProgress = "progress-destination-level"
    case itemSpread = "progress-destination-item-spread"
    case reviewActivity = "progress-destination-review-activity"
    case criticalItems = "progress-destination-critical-items"
    case recentlyUnlocked = "progress-destination-recently-unlocked"
    case recentlyBurned = "progress-destination-recently-burned"
}
