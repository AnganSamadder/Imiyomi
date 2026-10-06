/// Distinct synthetic subjects for workload and account-coherence checks only.
///
/// These numeric radicals are not official WaniKani subjects and cannot establish
/// study-content parity. IDs are local fixture identities, not official subject IDs.
/// Root composition owns assignments, availability times, and queue membership.
public enum HermeticHighWorkloadSubjectCatalog {
    /// The 200 identities available in the initial high-workload review queue.
    public static let dueSubjectIDs = 1_000...1_199

    /// The 40 identities in the initial future-review forecast, not the due queue.
    public static let futureSubjectIDs = 1_200...1_239

    /// All 240 synthetic subjects in stable identity order.
    public static let subjects: [SubjectSnapshot] = (1_000...1_239).map(makeSubject)

    /// Returns a synthetic subject only for an identity in this workload catalog.
    public static func subject(forID id: Int) -> SubjectSnapshot? {
        guard dueSubjectIDs.contains(id) || futureSubjectIDs.contains(id) else { return nil }
        return makeSubject(id)
    }

    private static func makeSubject(_ id: Int) -> SubjectSnapshot {
        SubjectSnapshot(
            id: id,
            object: SubjectType.radical.rawValue,
            characters: String(id),
            slug: "synthetic-workload-fixture-\(id)",
            level: 1,
            meanings: [
                MeaningSnapshot(
                    meaning: "Fixture \(id)",
                    primary: true,
                    acceptedAnswer: true
                )
            ],
            readings: [],
            meaningMnemonic: "Synthetic workload fixture only; not an official WaniKani subject.",
            catalogState: .inReviews
        )
    }
}
