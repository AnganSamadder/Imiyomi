enum ReviewSessionPace {
    // Attempt timestamps include idle and background time. Use a fixed estimate
    // and leave a minute for mistakes and checking answers.
    static let secondsPerQuestion = 15

    static func fiveMinuteCount(
        in eligiblePrompts: some Sequence<(assignmentID: Int, hasReadings: Bool)>
    ) -> Int {
        var secondsLeft = 5 * 60 - 60
        var included = Set<Int>()
        for prompt in eligiblePrompts where !included.contains(prompt.assignmentID) {
            // The other side can be much later in the shuffled queue. Reserve
            // it now, and stop at the first subject that won't fit in order.
            let cost = (prompt.hasReadings ? 2 : 1) * secondsPerQuestion
            guard cost <= secondsLeft else { break }
            secondsLeft -= cost
            included.insert(prompt.assignmentID)
        }
        return included.count
    }
}
