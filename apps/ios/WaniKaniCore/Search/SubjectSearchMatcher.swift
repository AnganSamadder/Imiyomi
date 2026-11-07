import Foundation

public enum SubjectSearchMatcher {
    public static func results(in subjects: [SubjectSnapshot], query: String,
                               locale: Locale = .current,
                               filter: SubjectSearchFilter = .all) throws -> SubjectSearchResults {
        let matches = try rankedSubjects(in: subjects, query: query, locale: locale, filter: filter)
        return SubjectSearchResults(subjects: Array(matches.prefix(500)), totalCount: matches.count)
    }

    static func rankedSubjects(in subjects: [SubjectSnapshot], query: String, locale: Locale,
                               filter: SubjectSearchFilter) throws -> [SubjectSnapshot] {
        try filter.validate()
        let query = normalized(query, locale: locale)
        guard query.isEmpty == false else { return [] }
        var matches: [(subject: SubjectSnapshot, rank: Int)] = []
        for subject in subjects {
            try Task.checkCancellation()
            guard filter.type.map({ $0.rawValue == subject.object }) ?? true,
                  filter.level.map({ $0 == subject.level }) ?? true else { continue }
            let values = searchableValues(for: subject).map { normalized($0, locale: locale) }
            guard values.contains(where: { $0.contains(query) }) else { continue }
            let rank = values.contains(query) ? 0 : (values.contains(where: { $0.hasPrefix(query) }) ? 1 : 2)
            matches.append((subject, rank))
        }
        matches.sort {
            if $0.rank != $1.rank { return $0.rank < $1.rank }
            return searchSubjectSort($0.subject, $1.subject, locale: locale)
        }
        try Task.checkCancellation()
        return matches.map(\.subject)
    }

    private static func searchableValues(for subject: SubjectSnapshot) -> [String] {
        [subject.characters, subject.slug].compactMap { $0 }
            + subject.meanings.map(\.meaning)
            + subject.auxiliaryMeanings.map(\.meaning)
            + subject.readings.map(\.reading)
            + subject.partsOfSpeech
    }

    private static func normalized(_ value: String, locale: Locale) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func searchSubjectSort(_ lhs: SubjectSnapshot, _ rhs: SubjectSnapshot, locale: Locale) -> Bool {
        let lhsType = subjectTypeOrder(lhs.object)
        let rhsType = subjectTypeOrder(rhs.object)
        if lhsType != rhsType { return lhsType < rhsType }
        if lhs.level != rhs.level { return lhs.level < rhs.level }
        switch (lhs.lessonPosition, rhs.lessonPosition) {
        case let (lhsPosition?, rhsPosition?) where lhsPosition != rhsPosition:
            return lhsPosition < rhsPosition
        case (_?, nil): return true
        case (nil, _?): return false
        default: break
        }
        let order = lhs.slug.compare(rhs.slug, options: [.caseInsensitive], locale: locale)
        if order != .orderedSame { return order == .orderedAscending }
        return lhs.id < rhs.id
    }

    private static func subjectTypeOrder(_ object: String) -> Int {
        ["radical": 0, "kanji": 1, "vocabulary": 2, "kana_vocabulary": 3][object] ?? 4
    }
}
