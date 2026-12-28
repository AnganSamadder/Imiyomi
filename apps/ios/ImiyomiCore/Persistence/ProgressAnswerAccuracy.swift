/// Answer counts from the supplied subject statistics, independent of dated review events.
public struct ProgressAnswerAccuracy: Hashable, Sendable {
    public struct Score: Hashable, Sendable {
        public private(set) var correct = 0
        public private(set) var total = 0

        public var percentage: Int? {
            guard total > 0 else { return nil }
            // Round half up once, without a floating-point tie error or overflowing correct * 100.
            let (whole, remainder) = total.dividingFullWidth(correct.multipliedFullWidth(by: 100))
            return whole + (remainder >= total - remainder ? 1 : 0)
        }

        // Accept or skip a question's counters together in both denominators.
        fileprivate mutating func add(correct: Int, incorrect: Int, group: inout Score) {
            guard correct >= 0, incorrect >= 0, correct <= Int.max - total - incorrect else { return }
            self.correct += correct
            total += correct + incorrect
            group.correct += correct
            group.total += correct + incorrect
        }
    }

    public struct Group: Hashable, Sendable, Identifiable {
        public let id: SubjectType
        public fileprivate(set) var meaning = Score()
        public fileprivate(set) var reading = Score()

        public var hasReadingQuestions: Bool {
            id == .kanji || id == .vocabulary
        }
    }

    public private(set) var meaning = Score()
    public private(set) var reading = Score()
    public let groups: [Group]
    /// Compare the percentages people see. Equal scores alone do not identify a weak spot.
    public let lowestPercentage: Int?

    init(statistics: [ReviewStatisticData]) {
        // Pages can overlap. These are cumulative counters with no update timestamp
        // here, so never choose between conflicting copies, even on visibility.
        var firstIndex: [Int: Int] = [:]
        var conflicts = Set<Int>()
        for (index, item) in statistics.enumerated() {
            if let first = firstIndex[item.subjectID] {
                if statistics[first] != item { conflicts.insert(item.subjectID) }
            } else {
                firstIndex[item.subjectID] = index
            }
        }

        var byType: [SubjectType: Group] = [:]
        for (index, item) in statistics.enumerated() where !item.hidden {
            guard firstIndex[item.subjectID] == index, !conflicts.contains(item.subjectID) else { continue }
            let type = item.subjectType
            var group = byType[type] ?? Group(id: type)
            meaning.add(correct: item.meaningCorrect, incorrect: item.meaningIncorrect, group: &group.meaning)
            if group.hasReadingQuestions {
                reading.add(correct: item.readingCorrect, incorrect: item.readingIncorrect, group: &group.reading)
            }
            if group.meaning.total > 0 || group.reading.total > 0 {
                byType[type] = group
            }
        }

        let order: [SubjectType] = [.radical, .kanji, .vocabulary, .kanaVocabulary]
        groups = order.compactMap { byType[$0] }
        let percentages = Set(groups.flatMap { [$0.meaning.percentage, $0.reading.percentage] }.compactMap { $0 })
        lowestPercentage = percentages.count > 1 ? percentages.min() : nil
    }
}
