import Foundation

/// The current level's roster from the independently checked full sync.
/// Kept only for that account and sync, never inferred from mutable store rows.
struct LevelKanjiCatalog: Sendable, Equatable {
    let accountID: String
    let level: Int
    let ids: Set<Int>

    func ids(for userID: String?, level currentLevel: Int?) -> Set<Int>? {
        accountID == userID && level == currentLevel ? ids : nil
    }
}

/// Both Today and Progress use the same visible subjects and permanent Guru credit.
struct CurrentLevelKanji {
    let eligible: [SubjectSnapshot]
    let hiddenIDs: Set<Int>
    let pending: [SubjectSnapshot]
    let progress: ProgressItemCount
    let required: Int?

    init(level: Int?, subjects: [SubjectSnapshot], assignments: [Int: AssignmentSnapshot],
         excludedIDs: Set<Int>, expectedIDs: Set<Int>?, now: Date) {
        var hidden = Set<Int>()
        eligible = subjects.filter {
            guard $0.level == level, $0.object == SubjectType.kanji.rawValue else { return false }
            if excludedIDs.contains($0.id) {
                hidden.insert($0.id)
                return false
            }
            return true
        }
        hiddenIDs = hidden
        pending = eligible.filter { !Self.hasPassed(assignments[$0.id], type: .kanji, now: now) }
        progress = ProgressItemCount(completed: eligible.count - pending.count, total: eligible.count)
        // Round up to 90% only when the local IDs match the independent roster exactly.
        if let level, (1..<60).contains(level), let expectedIDs, !expectedIDs.isEmpty,
           expectedIDs.count == eligible.count, expectedIDs == Set(eligible.map(\.id)) {
            required = expectedIDs.count - expectedIDs.count / 10
        } else {
            required = nil
        }
    }

    static func hasPassed(_ assignment: AssignmentSnapshot?, type: SubjectType, now: Date) -> Bool {
        guard let assignment, assignment.subjectType == type, let passed = assignment.passedAt else { return false }
        return passed.timeIntervalSince1970.isFinite && passed <= now
    }
}

/// A best case for the current level, calculated once with the Progress read's clock and indexes.
public struct LevelUpForecast: Sendable, Hashable {
    public struct Access: Sendable {
        let maximumLevel: Int
        let isOnVacation: Bool
        let paidThrough: Date?

        public init(maximumLevel: Int, isOnVacation: Bool = false, paidThrough: Date? = nil) {
            self.maximumLevel = maximumLevel
            self.isOnVacation = isOnVacation
            self.paidThrough = paidThrough
        }
    }

    public enum Timing: Sendable, Hashable {
        case earliest(Date)
        case finalLevel
        case accessLimit(Int)
        case renewalNeeded
        case vacation
        case needsSync
        case incompleteCatalog
        case stale
        case missingSchedule
        case targetReached
    }

    public let level: Int
    public let kanjiProgress: ProgressItemCount
    public let required: Int?
    public let remaining: Int?
    public let timing: Timing
    public private(set) var inReviews: [String] = []
    public private(set) var lessons: [String] = []
    public private(set) var locked: [String] = []
    public private(set) var radicals: [String] = []
    public private(set) var unknown: [String] = []

    init(
        level: Int, kanji: CurrentLevelKanji, subjects: [Int: SubjectSnapshot],
        assignments: [Int: AssignmentSnapshot], excludedIDs: Set<Int>,
        access: Access?, lastSyncDate: Date?, now: Date
    ) {
        self.level = level
        kanjiProgress = kanji.progress
        required = kanji.required
        remaining = kanji.required.map { max(0, $0 - kanji.progress.completed) }

        guard level < 60 else { timing = .finalLevel; return }
        guard let access, access.maximumLevel > 0 else { timing = .needsSync; return }
        guard level < access.maximumLevel else { timing = .accessLimit(access.maximumLevel); return }
        guard !kanji.eligible.isEmpty, let lastSyncDate, lastSyncDate <= now,
              lastSyncDate.timeIntervalSince1970.isFinite,
              now.timeIntervalSince1970.isFinite else { timing = .needsSync; return }
        // Match the app's 24-hour cached-account freshness window.
        guard now.timeIntervalSince(lastSyncDate) <= 86_400 else { timing = .stale; return }
        if remaining == 0 { timing = .targetReached; return }
        guard !access.isOnVacation else { timing = .vacation; return }

        var dates: [Date] = []
        var blockerIDs: Set<Int> = []
        for item in kanji.pending.sorted(by: { $0.id < $1.id }) {
            let name = item.characters ?? item.slug
            if let assignment = assignments[item.id], !Self.isLockedKanji(assignment) {
                guard let date = Self.firstPass(item, assignment, now: now) else {
                    unknown.append(name)
                    continue
                }
                if assignment.isAvailableForLesson {
                    lessons.append(name)
                } else {
                    inReviews.append(name)
                }
                dates.append(date)
                continue
            }

            guard let unlock = Self.projectedUnlock(
                item, subjects: subjects, assignments: assignments, excludedIDs: excludedIDs, now: now
            ) else {
                unknown.append(name)
                continue
            }
            locked.append(name)
            blockerIDs.formUnion(unlock.blockers)
            dates.append(Self.guruDate(level: level, after: unlock.date, stage: 0))
        }
        radicals = blockerIDs.sorted().compactMap { subjects[$0]?.characters ?? subjects[$0]?.slug }

        // A late level can have enough immediately available kanji to skip a radical wave.
        guard let remaining else { timing = .incompleteCatalog; return }
        guard dates.count >= remaining else { timing = .missingSchedule; return }
        let date = dates.sorted()[remaining - 1]
        if level >= 3, let end = access.paidThrough, date >= end {
            let beforeExpiry = dates.count { $0 < end }
            timing = beforeExpiry + unknown.count >= remaining ? .missingSchedule : .renewalNeeded
        } else {
            timing = .earliest(date)
        }
    }

    private static func isLockedKanji(_ assignment: AssignmentSnapshot) -> Bool {
        assignment.subjectType == .kanji && assignment.srsStage == 0 && assignment.unlockedAt == nil
            && assignment.startedAt == nil && assignment.availableAt == nil
            && assignment.passedAt == nil && assignment.burnedAt == nil
    }

    // An absent assignment alone doesn't prove a lesson is available. Require
    // evidence for every prerequisite and at least one outstanding radical.
    private static func projectedUnlock(
        _ item: SubjectSnapshot, subjects: [Int: SubjectSnapshot],
        assignments: [Int: AssignmentSnapshot], excludedIDs: Set<Int>, now: Date
    ) -> (date: Date, blockers: [Int])? {
        var blockers: [Int] = []
        var unlock = now
        for id in item.componentSubjectIDs {
            guard let radical = subjects[id], radical.object == SubjectType.radical.rawValue,
                  (1...item.level).contains(radical.level), !excludedIDs.contains(id),
                  let prerequisite = assignments[id] else { return nil }
            if CurrentLevelKanji.hasPassed(prerequisite, type: .radical, now: now) { continue }
            guard let date = firstPass(radical, prerequisite, now: now) else { return nil }
            blockers.append(id)
            unlock = max(unlock, date)
        }
        return blockers.isEmpty ? nil : (unlock, blockers)
    }

    private static func firstPass(_ item: SubjectSnapshot, _ assignment: AssignmentSnapshot, now: Date) -> Date? {
        guard assignment.subjectType.rawValue == item.object, assignment.burnedAt == nil, assignment.passedAt == nil,
              let unlocked = assignment.unlockedAt, unlocked <= now else { return nil }
        if assignment.isAvailableForLesson, assignment.availableAt == nil {
            return guruDate(level: item.level, after: now, stage: 0)
        }
        guard (1...4).contains(assignment.srsStage),
              let started = assignment.startedAt, unlocked <= started, started <= now,
              let due = assignment.availableAt, due >= started, due.timeIntervalSince1970.isFinite
        else { return nil }
        return guruDate(level: item.level, after: max(due, now), stage: assignment.srsStage)
    }

    private static func guruDate(level: Int, after action: Date, stage: Int) -> Date {
        // The next review already has a server date. Round only subsequent waits to
        // the hour. API default/accelerated intervals, not the rounded day labels:
        // https://docs.api.wanikani.com/20170710/#spaced-repetition-systems
        guard stage < 4 else { return action }
        let hours = level <= 2 ? [2, 4, 8, 23] : [4, 8, 23, 47]
        let startHour = floor(action.timeIntervalSince1970 / 3_600)
        return Date(timeIntervalSince1970: (startHour + Double(hours.dropFirst(stage).reduce(0, +))) * 3_600)
    }
}
