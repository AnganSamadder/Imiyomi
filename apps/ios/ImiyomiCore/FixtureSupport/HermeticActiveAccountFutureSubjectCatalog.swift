/// Local subject identities for the ordinary active account's future-review cohort.
///
/// These numeric radicals exercise future queue presentation and account projection,
/// not official subject content. Root composition must explicitly pair them with
/// radical assignments; this catalog supplies no assignment stages or schedules.
public enum HermeticActiveAccountFutureSubjectCatalog {
    /// The fourteen existing future subject identities, excluding the due queue.
    public static let subjectIDs = 22...35

    /// All future subjects in stable identity order.
    public static let subjects: [SubjectSnapshot] = subjectIDs.map(makeSubject)

    /// Returns only a subject belonging to this declared future fixture cohort.
    public static func subject(forID id: Int) -> SubjectSnapshot? {
        guard subjectIDs.contains(id) else { return nil }
        return makeSubject(id)
    }

    private static func makeSubject(_ id: Int) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: SubjectType.radical.rawValue,
            characters: String(id),
            slug: "local-future-fixture-\(id)",
            level: 4,
            meanings: [MeaningSnapshot(
                meaning: "Future Fixture \(id)",
                primary: true,
                acceptedAnswer: true
            )],
            readings: [],
            meaningMnemonic: "Local future-queue fixture only; not an official WaniKani subject.",
            catalogState: .inReviews
        )
    }
}
