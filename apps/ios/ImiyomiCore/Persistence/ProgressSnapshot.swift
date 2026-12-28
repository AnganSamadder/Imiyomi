import Foundation

/// A named SRS category used by the official Item Spread presentation.
public enum ProgressSRSCategory: String, CaseIterable, Sendable, Hashable, Identifiable {
    case apprentice
    case guru
    case master
    case enlightened
    case burned

    public var id: String { rawValue }

    public var displayName: String { rawValue.capitalized }
}

/// Radical, kanji, and vocabulary counts for one progress grouping.
public struct ProgressTypeCounts: Sendable, Hashable {
    public let radicals: Int
    public let kanji: Int
    public let vocabulary: Int

    public init(radicals: Int, kanji: Int, vocabulary: Int) {
        self.radicals = radicals
        self.kanji = kanji
        self.vocabulary = vocabulary
    }

    public var total: Int { radicals + kanji + vocabulary }

    public static let empty = ProgressTypeCounts(radicals: 0, kanji: 0, vocabulary: 0)
}

/// Completed and total items for one level subject category.
public struct ProgressItemCount: Sendable, Hashable {
    public let completed: Int
    public let total: Int

    public init(completed: Int, total: Int) {
        self.completed = completed
        self.total = total
    }

    public var fraction: Double {
        guard total > 0 else { return 0 }
        return Double(completed) / Double(total)
    }

    public static let empty = ProgressItemCount(completed: 0, total: 0)
}

/// Permanent Guru-or-beyond progress for one level.
public struct ProgressLevelSummary: Sendable, Hashable, Identifiable {
    public let level: Int
    public let radicals: ProgressItemCount
    public let kanji: ProgressItemCount
    public let vocabulary: ProgressItemCount

    public var id: Int { level }

    public init(
        level: Int,
        radicals: ProgressItemCount,
        kanji: ProgressItemCount,
        vocabulary: ProgressItemCount
    ) {
        self.level = level
        self.radicals = radicals
        self.kanji = kanji
        self.vocabulary = vocabulary
    }
}

/// Display order for the independently collapsible level item groups.
public enum ProgressLevelItemCategory: String, CaseIterable, Sendable, Identifiable {
    case radicals
    case kanji
    case vocabulary

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .radicals: "Radicals"
        case .kanji: "Kanji"
        case .vocabulary: "Vocabulary"
        }
    }

    fileprivate func contains(_ subject: SubjectSnapshot) -> Bool {
        switch self {
        case .radicals: subject.object == SubjectType.radical.rawValue
        case .kanji: subject.object == SubjectType.kanji.rawValue
        case .vocabulary:
            subject.object == SubjectType.vocabulary.rawValue
                || subject.object == SubjectType.kanaVocabulary.rawValue
        }
    }
}

public struct ProgressLevelItemGroup: Sendable, Identifiable {
    public let category: ProgressLevelItemCategory
    public let subjects: [SubjectSnapshot]
    public var id: ProgressLevelItemCategory { category }
}

/// Website-equivalent status for one unlocked level.
public enum ProgressLevelState: Sendable, Hashable {
    case current
    case passedWithItemsRemaining
    case complete
}

/// Website-equivalent state shown in a level's item breakdown.
public enum ProgressSubjectLearningState: Sendable, Hashable {
    case locked
    case lessons
    case inReviews(stage: Int)
    case passed
}

/// Review and lesson totals for one calendar day.
public struct ProgressDailyActivity: Sendable, Hashable {
    public let reviews: Int
    public let lessons: Int

    public init(reviews: Int, lessons: Int) {
        self.reviews = reviews
        self.lessons = lessons
    }

    public var total: Int { reviews + lessons }
}

/// A selectable official Reviews Completed / Correct Percentage period.
public enum ProgressPeriod: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case today
    case pastSevenDays
    case thisMonth
    case pastTwentyEightDays
    case thisYear
    case pastThreeHundredSixtyFiveDays
    case allTime

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .today: "Today"
        case .pastSevenDays: "Past 7 Days"
        case .thisMonth: "This Month"
        case .pastTwentyEightDays: "Past 28 Days"
        case .thisYear: "This Year"
        case .pastThreeHundredSixtyFiveDays: "Past 365 Days"
        case .allTime: "All Time"
        }
    }
}

/// Official appearance choices for one persisted Correct Percentage configuration.
public enum ProgressReviewComparisonTheme: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case bloodAndMatcha
    case pastelProphecy
    case crabCandy
    case vintageCult

    // Decode-only legacy values. `allCases` intentionally excludes them so new UI
    // can only present the rendered official choices.
    case kanji
    case radical
    case vocabulary

    public static let allCases: [ProgressReviewComparisonTheme] = [
        .bloodAndMatcha,
        .pastelProphecy,
        .crabCandy,
        .vintageCult
    ]

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bloodAndMatcha: "Blood and Matcha"
        case .pastelProphecy: "Pastel Prophecy"
        case .crabCandy: "Crab Candy"
        case .vintageCult: "Vintage Cult"
        case .kanji: "Crab Candy"
        case .radical: "Pastel Prophecy"
        case .vocabulary: "Vintage Cult"
        }
    }

    /// The supported official theme corresponding to this value.
    public var officialTheme: ProgressReviewComparisonTheme {
        switch self {
        case .bloodAndMatcha, .pastelProphecy, .crabCandy, .vintageCult:
            self
        case .kanji:
            .crabCandy
        case .radical:
            .pastelProphecy
        case .vocabulary:
            .vintageCult
        }
    }
}

/// One user-configured native Review Activity period and its appearance.
public struct ProgressReviewComparison: Codable, Sendable, Hashable, Identifiable {
    public let period: ProgressPeriod
    public let theme: ProgressReviewComparisonTheme

    public var id: ProgressPeriod { period }

    public init(period: ProgressPeriod, theme: ProgressReviewComparisonTheme) {
        self.period = period
        self.theme = theme
    }
}

/// Current and previous-period review activity.
public struct ProgressPeriodSummary: Sendable, Hashable {
    public let completed: Int
    public let previousCompleted: Int
    public let correctPercentage: Int?
    public let previousCorrectPercentage: Int?

    public init(
        completed: Int,
        previousCompleted: Int,
        correctPercentage: Int?,
        previousCorrectPercentage: Int?
    ) {
        self.completed = completed
        self.previousCompleted = previousCompleted
        self.correctPercentage = correctPercentage
        self.previousCorrectPercentage = previousCorrectPercentage
    }

    public static let empty = ProgressPeriodSummary(
        completed: 0,
        previousCompleted: 0,
        correctPercentage: nil,
        previousCorrectPercentage: nil
    )
}

/// A subject displayed by one of the official Item Lists variants.
public struct ProgressSubjectItem: Sendable, Hashable, Identifiable {
    public let subject: SubjectSnapshot
    public let date: Date?
    public let percentageCorrect: Int?

    /// Lifetime answer counts are available for practice only on a matching, started assignment.
    public struct PracticeMisses: Sendable, Hashable {
        public let meaning: Int
        public let reading: Int

        fileprivate init?(statistic: ReviewStatisticData, subject: SubjectSnapshot, assignment: AssignmentSnapshot?) {
            guard let assignment, assignment.id > 0, assignment.startedAt != nil,
                  (1...9).contains(assignment.srsStage), assignment.subjectType == statistic.subjectType,
                  subject.object == statistic.subjectType.rawValue, subject.id > 0,
                  subject.catalogState != .locked, subject.catalogState != .inLessons,
                  statistic.percentageCorrect >= 0, statistic.meaningIncorrect >= 0,
                  statistic.readingIncorrect >= 0 else { return nil }
            meaning = statistic.meaningIncorrect
            reading = statistic.readingIncorrect
        }
    }

    public let practiceMisses: PracticeMisses?
    public var id: Int { subject.id }

    public init(subject: SubjectSnapshot, date: Date?, percentageCorrect: Int?) {
        self.subject = subject
        self.date = date
        self.percentageCorrect = percentageCorrect
        self.practiceMisses = nil
    }

    fileprivate init(subject: SubjectSnapshot, statistic: ReviewStatisticData, assignment: AssignmentSnapshot?) {
        self.subject = subject
        date = nil
        percentageCorrect = statistic.percentageCorrect
        practiceMisses = PracticeMisses(statistic: statistic, subject: subject, assignment: assignment)
    }
}

/// Read-only data needed by the native Progress route.
public struct ProgressSnapshot: Sendable, Hashable {
    public let referenceDate: Date
    public let accountStartedAt: Date?
    public let currentLevel: Int?
    public let levels: [ProgressLevelSummary]
    public let levelUpForecast: LevelUpForecast?
    private let hiddenKanjiIDs: Set<Int>
    public let subjects: [SubjectSnapshot]
    public let assignments: [AssignmentSnapshot]
    public let srsStages: [Int: ProgressTypeCounts]
    public let srsCategories: [ProgressSRSCategory: ProgressTypeCounts]
    public let activityByDay: [Date: ProgressDailyActivity]
    public let daysStudied: Int
    /// Coverage of review activity and available lesson-start dates, not sync time.
    public let activityCoverage: ProgressActivityCoverage
    public let periodSummaries: [ProgressPeriod: ProgressPeriodSummary]
    /// Whether the repository supplied any review-statistic history.
    ///
    /// This remains true when a statistic's corresponding subject is not loaded.
    public let hasReviewStatisticHistory: Bool
    public let criticalItems: [ProgressSubjectItem]
    public let recentlyUnlocked: [ProgressSubjectItem]
    public let recentlyBurned: [ProgressSubjectItem]
    public let lastSyncDate: Date?

    public var currentLevelProgress: ProgressLevelSummary {
        levels.first(where: { $0.level == currentLevel })
            ?? ProgressLevelSummary(level: currentLevel ?? 1, radicals: .empty, kanji: .empty, vocabulary: .empty)
    }

    public init(
        currentLevel: Int?,
        accountStartedAt: Date?,
        subjects: [SubjectSnapshot],
        assignments: [AssignmentSnapshot],
        reviews: [ReviewData],
        reviewStatistics: [ReviewStatisticData],
        lastSyncDate: Date?,
        now: Date,
        calendar: Calendar = .current,
        levelAccess: LevelUpForecast.Access? = nil
    ) {
        self.init(
            currentLevel: currentLevel,
            accountStartedAt: accountStartedAt,
            subjects: subjects,
            assignments: assignments,
            retainedReviewActivity: reviews.map {
                RetainedReviewActivity(
                    assignmentID: $0.assignmentID,
                    subjectID: $0.subjectID,
                    completedAt: $0.createdAt,
                    incorrectMeaningAnswers: $0.incorrectMeaningAnswers,
                    incorrectReadingAnswers: $0.incorrectReadingAnswers
                )
            },
            reviewStatistics: reviewStatistics,
            lastSyncDate: lastSyncDate,
            now: now,
            calendar: calendar,
            levelAccess: levelAccess
        )
    }

    /// Builds activity from retained facts without fabricating remote Review metadata.
    public init(
        currentLevel: Int?,
        accountStartedAt: Date?,
        subjects: [SubjectSnapshot],
        assignments: [AssignmentSnapshot],
        retainedReviewActivity: [RetainedReviewActivity],
        reviewStatistics: [ReviewStatisticData],
        lastSyncDate: Date?,
        now: Date,
        calendar: Calendar = .current,
        activityCoverage: ProgressActivityCoverage = .retainedLocalHistory,
        levelAccess: LevelUpForecast.Access? = nil,
        hiddenSubjectIDs: Set<Int> = [],
        expectedKanjiIDs: Set<Int>? = nil
    ) {
        var excludedIDs = hiddenSubjectIDs
        let visibleAssignments = assignments.filter {
            if $0.hidden { excludedIDs.insert($0.subjectID) }
            return !$0.hidden
        }
        let subjectsByID = Dictionary(uniqueKeysWithValues: subjects.map { ($0.id, $0) })
        let assignmentsBySubjectID = Dictionary(
            visibleAssignments.map { ($0.subjectID, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        self.referenceDate = now
        self.accountStartedAt = accountStartedAt
        self.currentLevel = currentLevel
        self.subjects = subjects
        self.assignments = visibleAssignments
        self.hasReviewStatisticHistory = !reviewStatistics.isEmpty
        self.lastSyncDate = lastSyncDate
        self.activityCoverage = activityCoverage

        let highestLevel = max(currentLevel ?? 1, subjects.map(\.level).max() ?? 1)
        var forecast: LevelUpForecast?
        var hiddenKanji = Set<Int>()
        levels = (1...highestLevel).map { level in
            let levelSubjects = subjects.filter { $0.level == level }
            func count(_ object: String) -> ProgressItemCount {
                let matching = levelSubjects.filter { $0.object == object }
                return ProgressItemCount(
                    completed: matching.count { assignmentsBySubjectID[$0.id]?.passedAt != nil },
                    total: matching.count
                )
            }
            let kanjiCount: ProgressItemCount
            if level == currentLevel, level <= 60 {
                let kanji = CurrentLevelKanji(
                    level: level, subjects: levelSubjects, assignments: assignmentsBySubjectID,
                    excludedIDs: excludedIDs, expectedIDs: expectedKanjiIDs, now: now
                )
                kanjiCount = kanji.progress
                hiddenKanji = kanji.hiddenIDs
                forecast = LevelUpForecast(
                    level: level, kanji: kanji, subjects: subjectsByID,
                    assignments: assignmentsBySubjectID, excludedIDs: excludedIDs,
                    access: levelAccess, lastSyncDate: lastSyncDate, now: now
                )
            } else {
                kanjiCount = count(SubjectType.kanji.rawValue)
            }
            return ProgressLevelSummary(
                level: level,
                radicals: count(SubjectType.radical.rawValue),
                kanji: kanjiCount,
                vocabulary: count(SubjectType.vocabulary.rawValue)
            )
        }
        levelUpForecast = forecast
        hiddenKanjiIDs = hiddenKanji

        var stages: [Int: ProgressTypeCounts] = [:]
        for stage in 1...9 {
            stages[stage] = Self.typeCounts(
                for: visibleAssignments.filter { $0.srsStage == stage },
                subjectsByID: subjectsByID
            )
        }
        srsStages = stages
        srsCategories = [
            .apprentice: Self.sum(stages: 1...4, from: stages),
            .guru: Self.sum(stages: 5...6, from: stages),
            .master: stages[7] ?? .empty,
            .enlightened: stages[8] ?? .empty,
            .burned: stages[9] ?? .empty
        ]

        var activity: [Date: ProgressDailyActivity] = [:]
        for review in retainedReviewActivity {
            let day = calendar.startOfDay(for: review.completedAt)
            let existing = activity[day] ?? ProgressDailyActivity(reviews: 0, lessons: 0)
            activity[day] = ProgressDailyActivity(reviews: existing.reviews + 1, lessons: existing.lessons)
        }
        for startedAt in visibleAssignments.compactMap(\.startedAt) {
            let day = calendar.startOfDay(for: startedAt)
            let existing = activity[day] ?? ProgressDailyActivity(reviews: 0, lessons: 0)
            activity[day] = ProgressDailyActivity(reviews: existing.reviews, lessons: existing.lessons + 1)
        }
        activityByDay = activity
        daysStudied = activity.values.count

        var summaries: [ProgressPeriod: ProgressPeriodSummary] = [:]
        for period in ProgressPeriod.allCases {
            let ranges = Self.dateRanges(for: period, now: now, accountStartedAt: accountStartedAt, calendar: calendar)
            summaries[period] = Self.periodSummary(
                reviews: retainedReviewActivity,
                subjectsByID: subjectsByID,
                current: ranges.current,
                previous: ranges.previous
            )
        }
        periodSummaries = summaries

        criticalItems = reviewStatistics
            .filter { !$0.hidden && $0.percentageCorrect < 75 }
            .compactMap { statistic in
                subjectsByID[statistic.subjectID].map {
                    ProgressSubjectItem(
                        subject: $0, statistic: statistic,
                        assignment: excludedIDs.contains($0.id) ? nil : assignmentsBySubjectID[$0.id]
                    )
                }
            }
            .sorted {
                if $0.percentageCorrect != $1.percentageCorrect {
                    return ($0.percentageCorrect ?? 100) < ($1.percentageCorrect ?? 100)
                }
                return $0.subject.id < $1.subject.id
            }

        let cutoff = calendar.date(byAdding: .day, value: -30, to: now) ?? now
        recentlyUnlocked = visibleAssignments
            .filter { ($0.unlockedAt ?? .distantPast) >= cutoff && ($0.unlockedAt ?? .distantFuture) <= now }
            .compactMap { assignment in
                subjectsByID[assignment.subjectID].map {
                    ProgressSubjectItem(
                        subject: $0,
                        date: assignment.unlockedAt,
                        percentageCorrect: nil
                    )
                }
            }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        recentlyBurned = visibleAssignments
            .filter { ($0.burnedAt ?? .distantPast) >= cutoff && ($0.burnedAt ?? .distantFuture) <= now }
            .compactMap { assignment in
                subjectsByID[assignment.subjectID].map {
                    ProgressSubjectItem(
                        subject: $0,
                        date: assignment.burnedAt,
                        percentageCorrect: nil
                    )
                }
            }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    public func summary(for period: ProgressPeriod) -> ProgressPeriodSummary {
        periodSummaries[period] ?? .empty
    }

    public func levelState(for level: Int) -> ProgressLevelState {
        guard level < (currentLevel ?? level) else { return .current }
        guard let summary = levels.first(where: { $0.level == level }) else {
            return .passedWithItemsRemaining
        }
        let counts = [summary.radicals, summary.kanji, summary.vocabulary]
        let isComplete = counts.contains(where: { $0.total > 0 })
            && counts.allSatisfy { $0.total == 0 || $0.completed == $0.total }
        return isComplete ? .complete : .passedWithItemsRemaining
    }

    /// Current mastery is separate from the permanent credit used by level completion.
    public func levelBreakdown(for level: Int) -> [ProgressLevelItemGroup] {
        let assignmentsBySubjectID = Dictionary(
            assignments.map { ($0.subjectID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        func masteryRank(_ subject: SubjectSnapshot) -> Int {
            guard let assignment = assignmentsBySubjectID[subject.id] else { return -1 }
            if assignment.srsStage > 0 { return assignment.srsStage }
            if assignment.startedAt != nil { return 1 }
            return assignment.unlockedAt == nil ? -1 : 0
        }
        let levelSubjects = subjects.filter {
            $0.level == level && (level != currentLevel || !hiddenKanjiIDs.contains($0.id))
        }.sorted { lhs, rhs in
            let left = masteryRank(lhs)
            let right = masteryRank(rhs)
            return left == right ? lhs.id < rhs.id : left > right
        }
        return ProgressLevelItemCategory.allCases.map { category in
            ProgressLevelItemGroup(category: category, subjects: levelSubjects.filter(category.contains))
        }
    }

    public func currentSRSStage(for subjectID: Int) -> Int? {
        assignments.first { $0.subjectID == subjectID }?.srsStage
    }

    public func learningState(for subjectID: Int) -> ProgressSubjectLearningState {
        guard let assignment = assignments.first(where: { $0.subjectID == subjectID }) else {
            return .locked
        }
        if assignment.passedAt != nil || assignment.srsStage >= 5 {
            return .passed
        }
        if assignment.startedAt != nil || assignment.srsStage > 0 {
            return .inReviews(stage: max(1, assignment.srsStage))
        }
        return assignment.unlockedAt == nil ? .locked : .lessons
    }

    public static let empty = ProgressSnapshot(
        currentLevel: nil,
        accountStartedAt: nil,
        subjects: [],
        assignments: [],
        reviews: [],
        reviewStatistics: [],
        lastSyncDate: nil,
        now: Date(timeIntervalSince1970: 0),
        calendar: Calendar(identifier: .gregorian)
    )

    private static func typeCounts(
        for assignments: [AssignmentSnapshot],
        subjectsByID: [Int: SubjectSnapshot]
    ) -> ProgressTypeCounts {
        ProgressTypeCounts(
            radicals: assignments.count { subjectsByID[$0.subjectID]?.object == SubjectType.radical.rawValue },
            kanji: assignments.count { subjectsByID[$0.subjectID]?.object == SubjectType.kanji.rawValue },
            vocabulary: assignments.count { subjectsByID[$0.subjectID]?.object == SubjectType.vocabulary.rawValue }
        )
    }

    private static func sum(
        stages requestedStages: ClosedRange<Int>,
        from stages: [Int: ProgressTypeCounts]
    ) -> ProgressTypeCounts {
        requestedStages.reduce(.empty) { result, stage in
            let value = stages[stage] ?? .empty
            return ProgressTypeCounts(
                radicals: result.radicals + value.radicals,
                kanji: result.kanji + value.kanji,
                vocabulary: result.vocabulary + value.vocabulary
            )
        }
    }

    private static func periodSummary(
        reviews: [RetainedReviewActivity],
        subjectsByID: [Int: SubjectSnapshot],
        current: DateInterval?,
        previous: DateInterval?
    ) -> ProgressPeriodSummary {
        func metrics(in interval: DateInterval?) -> (completed: Int, correct: Double?, total: Double?) {
            guard let interval else { return (0, nil, nil) }
            // Adjacent calendar periods share a boundary; attribute it only to the later period.
            let matching = reviews.filter {
                $0.completedAt >= interval.start && $0.completedAt < interval.end
            }
            var correct = 0.0
            var total = 0.0
            for review in matching {
                // A retained event proves its count and date, not question shape.
                // Missing catalog details must not invent a two-question review.
                let correctQuestions: Double
                switch subjectsByID[review.subjectID]?.object {
                case SubjectType.radical.rawValue, SubjectType.kanaVocabulary.rawValue:
                    correctQuestions = 1
                case SubjectType.kanji.rawValue, SubjectType.vocabulary.rawValue:
                    correctQuestions = 2
                default:
                    return (matching.count, nil, nil)
                }
                guard review.incorrectMeaningAnswers >= 0, review.incorrectReadingAnswers >= 0 else {
                    return (matching.count, nil, nil)
                }
                let incorrect = Double(review.incorrectMeaningAnswers) + Double(review.incorrectReadingAnswers)
                correct += correctQuestions
                total += correctQuestions + incorrect
            }
            return (matching.count, correct, total)
        }

        func percentage(correct: Double?, total: Double?) -> Int? {
            guard let correct, let total, total > 0 else { return nil }
            return Int((correct / total * 100).rounded())
        }

        let currentMetrics = metrics(in: current)
        let previousMetrics = metrics(in: previous)
        return ProgressPeriodSummary(
            completed: currentMetrics.completed,
            previousCompleted: previousMetrics.completed,
            correctPercentage: percentage(correct: currentMetrics.correct, total: currentMetrics.total),
            previousCorrectPercentage: percentage(correct: previousMetrics.correct, total: previousMetrics.total)
        )
    }

    private static func dateRanges(
        for period: ProgressPeriod,
        now: Date,
        accountStartedAt: Date?,
        calendar: Calendar
    ) -> (current: DateInterval?, previous: DateInterval?) {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86_400)

        func rolling(days: Int) -> (DateInterval?, DateInterval?) {
            let start = calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today
            let previousStart = calendar.date(byAdding: .day, value: -days, to: start) ?? start
            return (DateInterval(start: start, end: tomorrow), DateInterval(start: previousStart, end: start))
        }

        switch period {
        case .today:
            return rolling(days: 1)
        case .pastSevenDays:
            return rolling(days: 7)
        case .pastTwentyEightDays:
            return rolling(days: 28)
        case .pastThreeHundredSixtyFiveDays:
            return rolling(days: 365)
        case .thisMonth:
            let components = calendar.dateComponents([.year, .month], from: now)
            let start = calendar.date(from: components) ?? today
            let previousStart = calendar.date(byAdding: .month, value: -1, to: start) ?? start
            return (DateInterval(start: start, end: tomorrow), DateInterval(start: previousStart, end: start))
        case .thisYear:
            let start = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? today
            let previousStart = calendar.date(byAdding: .year, value: -1, to: start) ?? start
            return (DateInterval(start: start, end: tomorrow), DateInterval(start: previousStart, end: start))
        case .allTime:
            let start = accountStartedAt.map { calendar.startOfDay(for: $0) } ?? .distantPast
            // A device clock behind the account's creation date has no valid interval yet.
            guard start < tomorrow else { return (nil, nil) }
            return (DateInterval(start: start, end: tomorrow), nil)
        }
    }
}
