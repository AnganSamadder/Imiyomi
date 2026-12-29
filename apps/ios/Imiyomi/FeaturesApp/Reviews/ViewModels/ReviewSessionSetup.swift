import Foundation

/// A sheet can only change the fresh queue it was opened for.
struct ReviewSessionSetup: Identifiable {
    let id = UUID()
    let available: Int

    static func restoring<Prompt>(_ excluded: [Int: Prompt], into live: [Prompt]) -> [Prompt] {
        guard !excluded.isEmpty else { return live }
        var remaining = live.makeIterator()
        return (0..<(live.count + excluded.count)).compactMap { excluded[$0] ?? remaining.next() }
    }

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
