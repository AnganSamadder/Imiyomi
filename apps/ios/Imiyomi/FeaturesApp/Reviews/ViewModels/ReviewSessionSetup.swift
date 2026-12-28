import Foundation

/// A sheet can only change the fresh queue it was opened for.
struct ReviewSessionSetup: Identifiable {
    let id = UUID()
    let available: Int

    /// Apply a subject budget after eligibility and ordering. Keep both prompts
    /// wherever they already occur, without drawing another random number.
    static func selectedAssignmentIDs(
        in orderedIDs: some Sequence<Int>, count: Int
    ) -> Set<Int> {
        var selected: Set<Int> = []
        guard count > 0 else { return selected }
        for id in orderedIDs {
            selected.insert(id)
            if selected.count == count { break }
        }
        return selected
    }
}
