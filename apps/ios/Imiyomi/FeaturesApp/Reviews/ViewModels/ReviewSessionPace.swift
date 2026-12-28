enum ReviewSessionPace {
    // Attempt timestamps include idle and background time. Use a fixed estimate
    // and leave a minute for mistakes and checking answers.
    static let secondsPerQuestion = 15

    static func fiveMinuteCount(
        in eligibleSubjects: some Sequence<ReviewSessionSetup.Subject>
    ) -> Int {
        var secondsLeft = 5 * 60 - 60
        var count = 0
        for subject in eligibleSubjects {
            // The other side can be much later in the shuffled queue. Reserve
            // it now, and stop at the first subject that won't fit in order.
            let cost = (subject.hasReadings ? 2 : 1) * secondsPerQuestion
            guard cost <= secondsLeft else { break }
            secondsLeft -= cost
            count += 1
        }
        return count
    }
}
