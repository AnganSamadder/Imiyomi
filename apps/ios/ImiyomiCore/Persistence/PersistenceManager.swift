import SwiftData
import Foundation

public enum AccountPersistenceSchemaFamily: String, CaseIterable, Sendable {
    case user
    case subject
    case meaning
    case assignment
    case review
    case pendingReview
    case reviewMutation
    case reviewSession
    case studyMaterial
    case companionQueueItem
}

private struct AccountPersistenceSchemaDescriptor {
    let family: AccountPersistenceSchemaFamily
    let modelType: any PersistentModel.Type
    let count: @MainActor (ModelContext) throws -> Int

    init<Model: PersistentModel>(
        family: AccountPersistenceSchemaFamily,
        modelType: Model.Type
    ) {
        self.family = family
        self.modelType = modelType
        count = { context in
            try context.fetchCount(FetchDescriptor<Model>())
        }
    }
}

private enum AccountPersistenceSchemaRegistryError: Error {
    case duplicateFamily(AccountPersistenceSchemaFamily)
    case missingFamily(AccountPersistenceSchemaFamily)
}

/// The single source of truth for models configured in the account store.
/// Pairing every model with its readback family prevents schema expansion from
/// bypassing cleanup verification.
private enum AccountPersistenceSchemaRegistry {
    static let descriptors: [AccountPersistenceSchemaDescriptor] = [
        .init(family: .user, modelType: PersistentUser.self),
        .init(family: .subject, modelType: PersistentSubject.self),
        .init(family: .meaning, modelType: PersistentMeaning.self),
        .init(family: .assignment, modelType: PersistentAssignment.self),
        .init(family: .review, modelType: PersistentReview.self),
        .init(family: .pendingReview, modelType: PersistentPendingReview.self),
        .init(family: .reviewMutation, modelType: PersistentReviewMutation.self),
        .init(family: .reviewSession, modelType: PersistentReviewSession.self),
        .init(family: .studyMaterial, modelType: PersistentStudyMaterial.self),
        .init(family: .companionQueueItem, modelType: PersistentCompanionQueueItem.self)
    ]

    static var schema: Schema {
        Schema(descriptors.map(\.modelType))
    }
}

/// Counts-only readback for every account-owned SwiftData schema family.
public struct AccountPersistenceModelReadback: Equatable, Sendable {
    public let userCount: Int
    public let subjectCount: Int
    public let meaningCount: Int
    public let assignmentCount: Int
    public let reviewCount: Int
    public let pendingReviewCount: Int
    public let reviewMutationCount: Int
    public let reviewSessionCount: Int
    public let studyMaterialCount: Int
    public let companionQueueItemCount: Int

    public init(
        userCount: Int,
        subjectCount: Int,
        meaningCount: Int,
        assignmentCount: Int,
        reviewCount: Int,
        pendingReviewCount: Int,
        reviewMutationCount: Int,
        reviewSessionCount: Int,
        studyMaterialCount: Int,
        companionQueueItemCount: Int
    ) {
        self.userCount = userCount
        self.subjectCount = subjectCount
        self.meaningCount = meaningCount
        self.assignmentCount = assignmentCount
        self.reviewCount = reviewCount
        self.pendingReviewCount = pendingReviewCount
        self.reviewMutationCount = reviewMutationCount
        self.reviewSessionCount = reviewSessionCount
        self.studyMaterialCount = studyMaterialCount
        self.companionQueueItemCount = companionQueueItemCount
    }

    public subscript(family: AccountPersistenceSchemaFamily) -> Int {
        switch family {
        case .user: userCount
        case .subject: subjectCount
        case .meaning: meaningCount
        case .assignment: assignmentCount
        case .review: reviewCount
        case .pendingReview: pendingReviewCount
        case .reviewMutation: reviewMutationCount
        case .reviewSession: reviewSessionCount
        case .studyMaterial: studyMaterialCount
        case .companionQueueItem: companionQueueItemCount
        }
    }

    public var residualFamilies: [AccountPersistenceSchemaFamily: Int] {
        Dictionary(
            uniqueKeysWithValues: AccountPersistenceSchemaFamily.allCases.compactMap { family in
                let count = self[family]
                return count > 0 ? (family, count) : nil
            }
        )
    }

    public var isEmpty: Bool { residualFamilies.isEmpty }
}

public enum AccountPersistenceReadbackError: Error, Equatable, Sendable {
    case residualRows(AccountPersistenceModelReadback)
}

/// Injectable boundary used by account cleanup coordination without exposing a
/// ModelContext or constructing the production persistence singleton.
@MainActor
public protocol AccountPersistenceReadbackVerifying: AnyObject {
    func accountModelReadback() throws -> AccountPersistenceModelReadback
    @discardableResult
    func verifyAccountModelsAreEmpty() throws -> AccountPersistenceModelReadback
}

/// Account-store effects required by the crash-durable transition participant.
/// Implementations must make cleanup idempotent for retries and must propagate
/// storage failures rather than treating an unreadable store as empty.
@MainActor
public protocol AccountPersistenceTransitionCleaning:
    AccountPersistenceReadbackVerifying,
    Sendable
{
    func clearAccountData() throws
}

/// A synchronous, transport-free inspection used to validate cached-account readability.
public struct CachedAccountPersistenceInspection: Sendable {
    public let userIDs: [String]
    public let currentLevels: [Int]
    public let subjects: [SubjectSnapshot]
    /// Total catalog size, independent of the bounded display sample.
    public let subjectCount: Int
    public let assignmentCount: Int
    public let pendingReviewCount: Int
    public let reviewMutationCount: Int

    public init(
        userIDs: [String],
        currentLevels: [Int],
        subjects: [SubjectSnapshot],
        assignmentCount: Int,
        pendingReviewCount: Int,
        reviewMutationCount: Int,
        subjectCount: Int? = nil
    ) {
        self.userIDs = userIDs
        self.currentLevels = currentLevels
        self.subjects = subjects
        self.subjectCount = subjectCount ?? subjects.count
        self.assignmentCount = assignmentCount
        self.pendingReviewCount = pendingReviewCount
        self.reviewMutationCount = reviewMutationCount
    }
}

/// One locally derived rolling Recent Mistakes window and its next time-driven change.
public struct RecentMistakeWindow: Sendable, Hashable {
    public let subjectIDs: [Int]
    public let validUntil: Date?

    public init(subjectIDs: [Int], validUntil: Date?) {
        self.subjectIDs = subjectIDs
        self.validUntil = validUntil
    }
}

extension SubjectAccess {
    /// Restrict rows before decoding subject text or counting search matches.
    var visibleSubjects: FetchDescriptor<PersistentSubject> {
        let maximum = maximumLevel
        return FetchDescriptor(predicate: #Predicate<PersistentSubject> {
            $0.level > 0 && $0.level <= maximum
        })
    }
}

@MainActor
public final class PersistenceManager: AccountPersistenceReadbackVerifying {
    public let container: ModelContainer
    public let context: ModelContext
    private let saveChanges: @MainActor (ModelContext) throws -> Void
    private let assignmentFetcher: @MainActor (ModelContext, FetchDescriptor<PersistentAssignment>) throws -> [PersistentAssignment]
    private let recentMistakeReviewFetcher: @MainActor (ModelContext) throws -> [PersistentReview]
    private let retainedReviewActivityFetcher: @Sendable (ModelContext) throws -> [PersistentReview]

    /// Test-visible projection of the same registry used to construct the store.
    static var configuredAccountSchemaFamilies: [AccountPersistenceSchemaFamily] {
        AccountPersistenceSchemaRegistry.descriptors.map(\.family)
    }

    /// Test-visible identities from the same descriptors used by the store.
    static var configuredAccountSchemaModelIdentities: [ObjectIdentifier] {
        AccountPersistenceSchemaRegistry.descriptors.map {
            ObjectIdentifier($0.modelType)
        }
    }

    private static let sharedInstance: PersistenceManager = {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.persistenceManager)
        return PersistenceManager(
            inMemory: ProcessInfo.processInfo.arguments.contains("-UITesting")
        )
    }()

    public static var shared: PersistenceManager {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.persistenceManager)
        return sharedInstance
    }

    public convenience init(inMemory: Bool = false) {
        self.init(
            inMemory: inMemory,
            recentMistakeReviewFetcher: { context in
                try context.fetch(FetchDescriptor<PersistentReview>())
            }
        )
    }

    init(
        inMemory: Bool,
        recentMistakeReviewFetcher: @escaping @MainActor (ModelContext) throws -> [PersistentReview],
        saveChanges: @escaping @MainActor (ModelContext) throws -> Void = { try $0.save() },
        assignmentFetcher: @escaping @MainActor (ModelContext, FetchDescriptor<PersistentAssignment>) throws -> [PersistentAssignment] = { try $0.fetch($1) },
        retainedReviewActivityFetcher: @escaping @Sendable (ModelContext) throws -> [PersistentReview] = { try $0.fetch(FetchDescriptor<PersistentReview>()) }
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.persistenceManager)
        self.saveChanges = saveChanges
        self.assignmentFetcher = assignmentFetcher
        self.recentMistakeReviewFetcher = recentMistakeReviewFetcher
        self.retainedReviewActivityFetcher = retainedReviewActivityFetcher
        let schema = AccountPersistenceSchemaRegistry.schema

        // Ensure Application Support directory exists for SwiftData
        if !inMemory {
            let fileManager = FileManager.default
            if let appSupportURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                try? fileManager.createDirectory(at: appSupportURL, withIntermediateDirectories: true)
            }
        }

        let config = ModelConfiguration(isStoredInMemoryOnly: inMemory)

        do {
            container = try ModelContainer(for: schema, configurations: config)
            context = ModelContext(container)
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    public func save() throws {
        try saveChanges(context)
    }

    /// Removes all account-derived data before another API token can be used.
    public func clearAccountData() throws {
        try context.delete(model: PersistentReviewSession.self)
        try context.delete(model: PersistentReviewMutation.self)
        try context.delete(model: PersistentCompanionQueueItem.self)
        try context.delete(model: PersistentPendingReview.self)
        try context.delete(model: PersistentReview.self)
        try context.delete(model: PersistentStudyMaterial.self)
        try context.delete(model: PersistentAssignment.self)
        try context.delete(model: PersistentSubject.self)
        // Relationship cascade handles normal meanings; this explicit delete also
        // removes any orphan left by an interrupted or legacy store operation.
        try context.delete(model: PersistentMeaning.self)
        try context.delete(model: PersistentUser.self)
        try save()
    }

    /// Reads every account-owned schema family and propagates any SwiftData error.
    public func accountModelReadback() throws -> AccountPersistenceModelReadback {
        var counts: [AccountPersistenceSchemaFamily: Int] = [:]
        for descriptor in AccountPersistenceSchemaRegistry.descriptors {
            guard counts[descriptor.family] == nil else {
                throw AccountPersistenceSchemaRegistryError.duplicateFamily(descriptor.family)
            }
            counts[descriptor.family] = try descriptor.count(context)
        }

        func requiredCount(_ family: AccountPersistenceSchemaFamily) throws -> Int {
            guard let count = counts[family] else {
                throw AccountPersistenceSchemaRegistryError.missingFamily(family)
            }
            return count
        }

        return AccountPersistenceModelReadback(
            userCount: try requiredCount(.user),
            subjectCount: try requiredCount(.subject),
            meaningCount: try requiredCount(.meaning),
            assignmentCount: try requiredCount(.assignment),
            reviewCount: try requiredCount(.review),
            pendingReviewCount: try requiredCount(.pendingReview),
            reviewMutationCount: try requiredCount(.reviewMutation),
            reviewSessionCount: try requiredCount(.reviewSession),
            studyMaterialCount: try requiredCount(.studyMaterial),
            companionQueueItemCount: try requiredCount(.companionQueueItem)
        )
    }

    /// Fails closed until every account-owned schema family has zero rows.
    @discardableResult
    public func verifyAccountModelsAreEmpty() throws -> AccountPersistenceModelReadback {
        let readback = try accountModelReadback()
        guard readback.isEmpty else {
            throw AccountPersistenceReadbackError.residualRows(readback)
        }
        return readback
    }

    public func saveUser(_ user: User) {
        try? saveUserOrThrow(user)
    }

    /// Replaces the cached user and commits once in a clean context.
    ///
    /// - Throws: `ReviewAnswerPersistenceError.dirtyPersistenceContext` without
    ///   touching pending work, or the original fetch/save error after rollback.
    public func saveUserOrThrow(_ user: User) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            for existing in try context.fetch(FetchDescriptor<PersistentUser>()) {
                context.delete(existing)
            }
            context.insert(PersistentUser(from: user))
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    public func fetchUser() -> User? {
        let descriptor = FetchDescriptor<PersistentUser>()
        let users = try? context.fetch(descriptor)
        return users?.first?.toDomain()
    }

    var subjectAccess: SubjectAccess { SubjectAccess(fetchUser()) }

    /// For saved practice queues that embed subject data outside the catalog.
    public var maximumSubjectLevel: Int { subjectAccess.maximumLevel }

    func hasCachedSubjects() throws -> Bool {
        var descriptor = FetchDescriptor<PersistentSubject>()
        descriptor.fetchLimit = 1
        return try context.fetchCount(descriptor) > 0
    }

    /// Hold an already-started session rather than interpreting a downgrade as
    /// completed work. Never clear a draft, advance a journal or send a write here.
    func requireStudyAccess(subjectIDs: [Int]) throws {
        guard !subjectIDs.isEmpty else { return }
        let maximum = subjectAccess.maximumLevel
        guard maximum < 60 else { return }
        var restricted = FetchDescriptor(predicate: #Predicate<PersistentSubject> {
            subjectIDs.contains($0.id) && $0.level > maximum
        })
        restricted.fetchLimit = 1
        if try context.fetchCount(restricted) > 0 { throw StudyLevelUnavailable() }
    }

    func requireStudyAccess(assignmentIDs: [Int]) throws {
        guard !assignmentIDs.isEmpty, subjectAccess.maximumLevel < 60 else { return }
        var assignments = FetchDescriptor(predicate: #Predicate<PersistentAssignment> {
            assignmentIDs.contains($0.id)
        })
        assignments.propertiesToFetch = [\.subjectID]
        try requireStudyAccess(subjectIDs: context.fetch(assignments).map(\.subjectID))
    }

    /// Checks every required cache family, decoding only the manifest's first 20 subjects.
    /// Eligibility checks must not hydrate the entire study catalog on the UI actor.
    public func inspectCachedAccount(includeDisplaySubjects: Bool = true) throws -> CachedAccountPersistenceInspection {
        let users = try context.fetch(FetchDescriptor<PersistentUser>())
        let subjectCount = try context.fetchCount(FetchDescriptor<PersistentSubject>())
        var displaySubjects = SubjectAccess(users.first?.toDomain()).visibleSubjects
        displaySubjects.sortBy = [SortDescriptor(\.id)]
        displaySubjects.fetchLimit = 20
        let subjects = includeDisplaySubjects ? try context.fetch(displaySubjects) : []
        return CachedAccountPersistenceInspection(
            userIDs: users.map(\.id),
            currentLevels: users.map(\.level),
            subjects: subjects.map { SubjectSnapshot(from: $0) },
            assignmentCount: try context.fetchCount(FetchDescriptor<PersistentAssignment>()),
            pendingReviewCount: try context.fetchCount(FetchDescriptor<PersistentPendingReview>()),
            reviewMutationCount: try context.fetchCount(FetchDescriptor<PersistentReviewMutation>()),
            subjectCount: subjectCount
        )
    }

    // MARK: - Subjects

    public func saveSubjects(_ subjects: [SubjectData]) {
        try? saveSubjectsOrThrow(subjects)
    }

    /// Upserts subjects in a clean context, committing nonempty input once.
    ///
    /// - Throws: `ReviewAnswerPersistenceError.dirtyPersistenceContext`, including
    ///   for empty input, without touching pending work; otherwise propagates the
    ///   original fetch/save error after rolling back this operation.
    public func saveSubjectsOrThrow(_ subjects: [SubjectData]) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        guard !subjects.isEmpty else { return }
        do {
            // Fetch once rather than once per subject during large syncs.
            let existingSubjects = try context.fetch(FetchDescriptor<PersistentSubject>())
            var existingByID: [Int: PersistentSubject] = [:]
            existingByID.reserveCapacity(existingSubjects.count)
            for existing in existingSubjects {
                existingByID[existing.id] = existing
            }
            for subject in subjects {
                if let existing = existingByID[subject.id] {
                    deleteSubjectPreparingRollback(existing)
                }
                context.insert(PersistentSubject(from: subject))
            }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    public func insertSubjects(_ subjects: [SubjectData]) {
        try? insertSubjectsOrThrow(subjects)
    }

    /// Inserts a subject page in a clean context, committing nonempty input once.
    ///
    /// - Throws: `ReviewAnswerPersistenceError.dirtyPersistenceContext`, including
    ///   for empty input, without touching pending work; otherwise propagates the
    ///   original save error after rolling back this operation.
    public func insertSubjectsOrThrow(_ subjects: [SubjectData]) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        guard !subjects.isEmpty else { return }
        do {
            for subject in subjects {
                context.insert(PersistentSubject(from: subject))
            }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    public func replaceAllSubjects(with subjects: [SubjectData]) {
        try? replaceAllSubjectsOrThrow(with: subjects)
    }

    /// Replaces the catalog in a clean context and saves even for empty input.
    ///
    /// - Throws: `ReviewAnswerPersistenceError.dirtyPersistenceContext` without
    ///   touching pending work, or the original fetch/save error after rollback.
    public func replaceAllSubjectsOrThrow(with subjects: [SubjectData]) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            // Per-object deletions belong to this context's rollback scope.
            for existing in try context.fetch(FetchDescriptor<PersistentSubject>()) {
                deleteSubjectPreparingRollback(existing)
            }
            for subject in subjects {
                context.insert(PersistentSubject(from: subject))
            }
            // An empty replacement still commits the catalog deletion.
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func deleteSubjectPreparingRollback(_ subject: PersistentSubject) {
        // Load cascade children before deletion so rollback can snapshot them.
        for meaning in subject.meanings {
            _ = (meaning.meaning, meaning.primary, meaning.acceptedAnswer)
        }
        context.delete(subject)
    }

    public func fetchSubject(id: Int) -> PersistentSubject? {
        let descriptor = FetchDescriptor<PersistentSubject>(
            predicate: #Predicate<PersistentSubject> { $0.id == id }
        )
        let subjects = try? context.fetch(descriptor)
        return subjects?.first
    }

    // MARK: - Assignments

    public func saveAssignments(_ assignments: [Assignment]) {
        try? saveAssignmentsOrThrow(assignments)
    }

    /// Upserts Assignments and reports durable-store failures to mutation recovery callers.
    public func saveAssignmentsOrThrow(_ assignments: [Assignment]) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            for assignment in assignments {
                try upsertAssignment(assignment)
            }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func upsertAssignment(_ assignment: Assignment) throws {
        let assignmentID = assignment.id
        // Check if assignment already exists
        let descriptor = FetchDescriptor<PersistentAssignment>(
            predicate: #Predicate<PersistentAssignment> { $0.id == assignmentID }
        )
        if let existing = try assignmentFetcher(context, descriptor).first {
            if let current = existing.serverRevision {
                guard let incoming = assignment.dataUpdatedAt, current <= incoming else { return }
            }
            // Update existing properties
            existing.subjectID = assignment.data.subjectID
            existing.subjectType = assignment.data.subjectType.rawValue
            existing.srsStage = assignment.data.srsStage
            existing.availableAt = assignment.data.availableAt
            existing.unlockedAt = assignment.data.unlockedAt
            existing.startedAt = assignment.data.startedAt
            existing.passedAt = assignment.data.passedAt
            existing.burnedAt = assignment.data.burnedAt
            existing.hidden = assignment.data.hidden
            existing.serverRevision = assignment.dataUpdatedAt
        } else {
            // Insert new
            let persistentAssignment = PersistentAssignment(from: assignment)
            context.insert(persistentAssignment)
        }
    }

    public func fetchAssignment(id: Int) -> PersistentAssignment? {
        try? fetchAssignmentChecked(id: id)
    }

    func fetchAssignmentChecked(id: Int) throws -> PersistentAssignment? {
        let descriptor = FetchDescriptor<PersistentAssignment>(
            predicate: #Predicate<PersistentAssignment> { $0.id == id }
        )
        return try assignmentFetcher(context, descriptor).first
    }

    /// Reads due assignments without disguising a storage failure as an empty queue.
    public func fetchAvailableAssignments(before date: Date) throws -> [PersistentAssignment] {
        let descriptor = FetchDescriptor<PersistentAssignment>(
            predicate: #Predicate<PersistentAssignment> {
                if let availableAt = $0.availableAt {
                    return availableAt <= date
                } else {
                    return false
                }
            },
            sortBy: [SortDescriptor(\.availableAt)]
        )
        return try assignmentFetcher(context, descriptor)
    }

    // MARK: - Snapshot Conversions

    public func fetchSubjectSnapshot(id: Int) -> SubjectSnapshot? {
        guard let persistent = fetchSubject(id: id) else { return nil }
        return SubjectSnapshot(from: persistent)
    }

    public func fetchSubjectSnapshots(ids: [Int]) -> [SubjectSnapshot] {
        (try? fetchCachedSubjectSnapshots(ids: ids)) ?? []
    }

    /// Fetches only requested cached rows, preserving storage errors for the caller.
    public func fetchCachedSubjectSnapshots(ids: [Int]) throws -> [SubjectSnapshot] {
        guard !ids.isEmpty else { return [] }
        let descriptor = FetchDescriptor<PersistentSubject>(
            predicate: #Predicate<PersistentSubject> { ids.contains($0.id) }
        )
        return try context.fetch(descriptor).map { SubjectSnapshot(from: $0) }
    }

    public func fetchSubjectSnapshots(level: Int? = nil) -> [SubjectSnapshot] {
        let access = subjectAccess
        let descriptor: FetchDescriptor<PersistentSubject>
        if let level {
            guard access.allows(level) else { return [] }
            descriptor = FetchDescriptor(predicate: #Predicate<PersistentSubject> { $0.level == level })
        } else {
            descriptor = access.visibleSubjects
        }
        return ((try? context.fetch(descriptor)) ?? []).map { SubjectSnapshot(from: $0) }
    }

    /// Navigation needs identities, not mnemonics, audio, or example payloads.
    public func fetchSubjectIdentities() -> [(id: Int, object: String, slug: String)] {
        var descriptor = subjectAccess.visibleSubjects
        descriptor.propertiesToFetch = [\.id, \.object, \.slug]
        return ((try? context.fetch(descriptor)) ?? []).map {
            (id: $0.id, object: $0.object, slug: $0.slug)
        }
    }

    public func fetchProgressSnapshot(
        reviewStatistics: [ReviewStatisticData], lastSyncDate: Date?, now: Date
    ) async throws -> ProgressSnapshot {
        let reader = ProgressStoreReader(container: container, historyFetcher: retainedReviewActivityFetcher)
        let access = subjectAccess
        let snapshot = try await reader.fetch(reviewStatistics: reviewStatistics, lastSyncDate: lastSyncDate, now: now)
        guard access == subjectAccess else { throw SubjectRepositoryError.accountChanged }
        return snapshot
    }

    public func fetchAssignmentSnapshot(id: Int) -> AssignmentSnapshot? {
        guard let persistent = fetchAssignment(id: id) else { return nil }
        return AssignmentSnapshot(from: persistent)
    }

    /// Preserves read failures so queue owners cannot prune recovery from a false empty result.
    public func fetchAvailableAssignmentSnapshots(before date: Date) throws -> [AssignmentSnapshot] {
        let persistents = try fetchAvailableAssignments(before: date)
        return persistents.map { AssignmentSnapshot(from: $0) }
    }

    public func fetchLessonAssignmentSnapshots(now: Date) -> [AssignmentSnapshot] {
        let descriptor = FetchDescriptor<PersistentAssignment>(
            predicate: #Predicate<PersistentAssignment> {
                $0.srsStage == 0 &&
                $0.startedAt == nil &&
                $0.unlockedAt != nil &&
                $0.hidden == false
            },
            sortBy: [SortDescriptor(\.unlockedAt)]
        )
        let persistents = (try? context.fetch(descriptor)) ?? []
        return persistents.map { AssignmentSnapshot(from: $0) }
    }

    public func fetchAssignmentSnapshots() -> [AssignmentSnapshot] {
        let descriptor = FetchDescriptor<PersistentAssignment>()
        let persistents = (try? context.fetch(descriptor)) ?? []
        return persistents.map { AssignmentSnapshot(from: $0) }
    }

    // MARK: - Reviews

    public func saveReviews(_ reviews: [Review]) throws {
        for review in reviews {
            upsertReview(review)
        }
        try save()
    }

    /// Journals a review created by this app. WaniKani returns review ID `0`
    /// for every submission, so local negative IDs preserve each activity.
    public func saveSubmittedReview(_ review: Review) throws {
        try insertSubmittedReview(review)
        try save()
    }

    private func insertSubmittedReview(_ review: Review) throws {
        var descriptor = FetchDescriptor<PersistentReview>(
            predicate: #Predicate { $0.id < 0 }, sortBy: [SortDescriptor(\.id)]
        )
        descriptor.fetchLimit = 1
        let nextLocalID = (try context.fetch(descriptor).first?.id ?? 0) - 1
        context.insert(PersistentReview(id: nextLocalID, from: review))
    }

    private func insertSubmittedReviewIfNeeded(_ review: Review) throws {
        let assignmentID = review.data.assignmentID
        let createdAt: Date? = review.data.createdAt
        let meaning = review.data.incorrectMeaningAnswers
        let reading = review.data.incorrectReadingAnswers
        var descriptor = FetchDescriptor<PersistentReview>(predicate: #Predicate {
            $0.assignmentID == assignmentID && $0.createdAt == createdAt &&
                $0.incorrectMeaningAnswers == meaning && $0.incorrectReadingAnswers == reading
        })
        descriptor.fetchLimit = 1
        guard try context.fetch(descriptor).isEmpty else { return }
        try insertSubmittedReview(review)
    }

    private func upsertReview(_ review: Review) {
        let reviewID = review.id
        let descriptor = FetchDescriptor<PersistentReview>(
            predicate: #Predicate<PersistentReview> { $0.id == reviewID }
        )
        if let existing = try? context.fetch(descriptor).first {
            existing.createdAt = review.data.createdAt
            existing.incorrectMeaningAnswers = review.data.incorrectMeaningAnswers
            existing.incorrectReadingAnswers = review.data.incorrectReadingAnswers
        } else {
            let persistentReview = PersistentReview(from: review)
            context.insert(persistentReview)
        }
    }

    /// Reads only committed history, never pending or uncertain mutation journals.
    ///
    /// Includes older positive-ID history as well as locally submitted rows.
    /// Storage failures and malformed rows remain errors rather than false zeroes.
    /// Pending inserts or edits in the account write context are not history.
    public func fetchRetainedReviewActivityChecked() throws -> [RetainedReviewActivity] {
        // A descriptor on the write context can return unsaved inserts and its
        // identity-mapped objects can expose pending edits after a failed save.
        // Read committed facts in a separate context without saving or rolling
        // back unrelated account work in the original context.
        let committedReadContext = ModelContext(container)
        committedReadContext.autosaveEnabled = false
        return try retainedReviewActivityFetcher(committedReadContext).map { try RetainedReviewActivity(persistent: $0) }
    }

    public func fetchDailyReviewCounts(from startDate: Date, to endDate: Date) -> [Date: Int] {
        let descriptor = FetchDescriptor<PersistentReview>()
        let reviews = (try? context.fetch(descriptor)) ?? []
        var counts: [Date: Int] = [:]
        let calendar = Calendar.current
        for review in reviews {
            guard let date = review.createdAt, date >= startDate, date <= endDate else { continue }
            let dayStart = calendar.startOfDay(for: date)
            counts[dayStart, default: 0] += 1
        }
        return counts
    }

    /// Subjects whose most recent Review in the requested window was incorrect.
    ///
    /// `validUntil` is the earliest included Review's 24-hour expiry, allowing a
    /// caller to stop presenting the rolling count before local time passage
    /// can make it stale.
    /// Reads the rolling Recent Mistakes window without hiding storage failures.
    public func fetchRecentMistakeWindowChecked(since startDate: Date) throws -> RecentMistakeWindow {
        let reviews = try recentMistakeReviewFetcher(context)
            .filter { ($0.createdAt ?? .distantPast) >= startDate }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }

        var visited = Set<Int>()
        var subjectIDs: [Int] = []
        var validUntil: Date?
        for review in reviews where visited.insert(review.subjectID).inserted {
            if review.incorrectMeaningAnswers + review.incorrectReadingAnswers > 0 {
                subjectIDs.append(review.subjectID)
                if let createdAt = review.createdAt {
                    let expiration = createdAt.addingTimeInterval(24 * 60 * 60)
                    validUntil = min(validUntil ?? expiration, expiration)
                }
            }
        }
        return RecentMistakeWindow(subjectIDs: subjectIDs, validUntil: validUntil)
    }

    /// Legacy fail-open read retained for source compatibility.
    @available(
        *,
        deprecated,
        message: "Use fetchRecentMistakeWindowChecked(since:) so storage failures remain visible."
    )
    public func fetchRecentMistakeWindow(since startDate: Date) -> RecentMistakeWindow {
        (try? fetchRecentMistakeWindowChecked(since: startDate))
            ?? RecentMistakeWindow(subjectIDs: [], validUntil: nil)
    }

    /// Legacy fail-open subject-ID projection retained for source compatibility.
    @available(
        *,
        deprecated,
        message: "Use fetchRecentMistakeWindowChecked(since:) so storage failures remain visible."
    )
    public func fetchRecentMistakeSubjectIDs(since startDate: Date) -> [Int] {
        (try? fetchRecentMistakeWindowChecked(since: startDate).subjectIDs) ?? []
    }

    // MARK: - Pending Reviews

    public func upsertPendingReview(_ snapshot: PendingReviewSnapshot) throws {
        try applyPendingReview(snapshot)
        try save()
    }

    private func applyPendingReview(_ snapshot: PendingReviewSnapshot) throws {
        let assignmentID = snapshot.assignmentID
        let descriptor = FetchDescriptor<PersistentPendingReview>(
            predicate: #Predicate<PersistentPendingReview> { $0.assignmentID == assignmentID }
        )
        if let existing = try context.fetch(descriptor).first {
            existing.subjectID = snapshot.subjectID
            existing.subjectType = snapshot.subjectType
            existing.hasReadings = snapshot.hasReadings
            existing.meaningCompleted = snapshot.meaningCompleted
            existing.readingCompleted = snapshot.readingCompleted
            existing.incorrectMeaningAnswers = snapshot.incorrectMeaningAnswers
            existing.incorrectReadingAnswers = snapshot.incorrectReadingAnswers
            existing.updatedAt = snapshot.updatedAt
            existing.originalAvailableAt = snapshot.originalAvailableAt
            existing.originalSRSStage = snapshot.originalSRSStage
        } else {
            context.insert(PersistentPendingReview(
                assignmentID: snapshot.assignmentID,
                subjectID: snapshot.subjectID,
                subjectType: snapshot.subjectType,
                hasReadings: snapshot.hasReadings,
                meaningCompleted: snapshot.meaningCompleted,
                readingCompleted: snapshot.readingCompleted,
                incorrectMeaningAnswers: snapshot.incorrectMeaningAnswers,
                incorrectReadingAnswers: snapshot.incorrectReadingAnswers,
                updatedAt: snapshot.updatedAt,
                originalAvailableAt: snapshot.originalAvailableAt,
                originalSRSStage: snapshot.originalSRSStage
            ))
        }
    }

    /// Legacy fail-open read retained for test compatibility.
    @available(*, deprecated, message: "Use fetchPendingReviewsChecked() so storage failures remain visible.")
    public func fetchPendingReviews() -> [PendingReviewSnapshot] {
        let descriptor = FetchDescriptor<PersistentPendingReview>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        let persistents = (try? context.fetch(descriptor)) ?? []
        return persistents.map { PendingReviewSnapshot(from: $0) }
    }

    /// Reads pending Review progress without collapsing storage failures into an empty queue.
    public func fetchPendingReviewsChecked() throws -> [PendingReviewSnapshot] {
        let descriptor = FetchDescriptor<PersistentPendingReview>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        return try context.fetch(descriptor).map { PendingReviewSnapshot(from: $0) }
    }

    public func fetchPendingReview(assignmentID: Int) -> PendingReviewSnapshot? {
        try? fetchPendingReviewChecked(assignmentID: assignmentID)
    }

    func fetchPendingReviewChecked(assignmentID: Int) throws -> PendingReviewSnapshot? {
        var descriptor = FetchDescriptor<PersistentPendingReview>(
            predicate: #Predicate<PersistentPendingReview> { $0.assignmentID == assignmentID }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first.map(PendingReviewSnapshot.init(from:))
    }

    public func deletePendingReview(assignmentID: Int) throws {
        if try applyPendingReviewDelete(assignmentID: assignmentID) {
            try save()
        }
    }

    private func applyPendingReviewDelete(assignmentID: Int) throws -> Bool {
        let descriptor = FetchDescriptor<PersistentPendingReview>(
            predicate: #Predicate<PersistentPendingReview> { $0.assignmentID == assignmentID }
        )
        if let existing = try context.fetch(descriptor).first {
            context.delete(existing)
            return true
        }
        return false
    }

    /// Legacy fail-open count retained for test compatibility.
    @available(*, deprecated, message: "Use countHalfCompletionsChecked() so storage failures remain visible.")
    public func countHalfCompletions() -> Int {
        fetchPendingReviews().filter(\.isHalfComplete).count
    }

    /// Counts half-complete Review items while preserving any SwiftData read failure.
    public func countHalfCompletionsChecked() throws -> Int {
        try fetchPendingReviewsChecked().filter(\.isHalfComplete).count
    }

    public func prunePendingReviews(validAssignmentIDs: Set<Int>) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            let descriptor = FetchDescriptor<PersistentPendingReview>()
            let persistents = try context.fetch(descriptor)
            var mutated = false
            for pending in persistents where !validAssignmentIDs.contains(pending.assignmentID) {
                context.delete(pending)
                mutated = true
            }
            if mutated {
                try save()
            }
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: - Review Mutation Journal

    public func saveReviewMutation(_ snapshot: ReviewMutationSnapshot) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            try applyReviewMutation(snapshot)
            try save()
        } catch {
            // A masked accepted-marker failure must leave the previously saved
            // reconciliation boundary visible in this same live context.
            context.rollback()
            throw error
        }
    }

    private func applyReviewMutation(_ snapshot: ReviewMutationSnapshot) throws {
        guard snapshot.version == ReviewMutationSnapshot.currentVersion else {
            throw ReviewMutationError.unsupportedVersion(snapshot.version)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let payloadData = try encoder.encode(snapshot.payload)
        let acceptedResultData = try snapshot.acceptedResult.map { try encoder.encode($0) }
        let assignmentID = snapshot.payload.assignmentID
        let descriptor = FetchDescriptor<PersistentReviewMutation>(
            predicate: #Predicate<PersistentReviewMutation> { $0.assignmentID == assignmentID }
        )
        if let existing = try context.fetch(descriptor).first {
            existing.version = snapshot.version
            existing.payloadData = payloadData
            existing.phase = snapshot.phase.rawValue
            existing.acceptedResultData = acceptedResultData
            existing.statusMessage = snapshot.statusMessage
            existing.retryAvailableAt = snapshot.retryAvailableAt
            existing.updatedAt = snapshot.updatedAt
        } else {
            context.insert(PersistentReviewMutation(
                assignmentID: assignmentID,
                version: snapshot.version,
                payloadData: payloadData,
                phase: snapshot.phase.rawValue,
                acceptedResultData: acceptedResultData,
                statusMessage: snapshot.statusMessage,
                retryAvailableAt: snapshot.retryAvailableAt,
                updatedAt: snapshot.updatedAt
            ))
        }
    }

    public func fetchReviewMutation(assignmentID: Int) throws -> ReviewMutationSnapshot? {
        let descriptor = FetchDescriptor<PersistentReviewMutation>(
            predicate: #Predicate<PersistentReviewMutation> { $0.assignmentID == assignmentID }
        )
        guard let persistent = try context.fetch(descriptor).first else { return nil }
        return try decodeReviewMutation(persistent)
    }

    public func fetchReviewMutations() throws -> [ReviewMutationSnapshot] {
        let descriptor = FetchDescriptor<PersistentReviewMutation>(
            sortBy: [SortDescriptor(\.updatedAt)]
        )
        return try context.fetch(descriptor).map(decodeReviewMutation)
    }

    private func decodeReviewMutation(
        _ persistent: PersistentReviewMutation
    ) throws -> ReviewMutationSnapshot {
        guard persistent.version == ReviewMutationSnapshot.currentVersion else {
            throw ReviewMutationError.unsupportedVersion(persistent.version)
        }
        let decoder = JSONDecoder()
        let payload = try decoder.decode(ReviewMutationPayload.self, from: persistent.payloadData)
        let acceptedResult = try persistent.acceptedResultData.map {
            try decoder.decode(ReviewMutationAcceptedResult.self, from: $0)
        }
        guard let phase = ReviewMutationPhase(rawValue: persistent.phase) else {
            throw ReviewMutationError.unsupportedVersion(persistent.version)
        }
        return ReviewMutationSnapshot(
            version: persistent.version,
            payload: payload,
            phase: phase,
            acceptedResult: acceptedResult,
            statusMessage: persistent.statusMessage,
            retryAvailableAt: persistent.retryAvailableAt,
            updatedAt: persistent.updatedAt
        )
    }

    public func deleteReviewMutation(assignmentID: Int) throws {
        if try applyReviewMutationDelete(assignmentID: assignmentID) {
            try save()
        }
    }

    private func applyReviewMutationDelete(assignmentID: Int) throws -> Bool {
        let descriptor = FetchDescriptor<PersistentReviewMutation>(
            predicate: #Predicate<PersistentReviewMutation> { $0.assignmentID == assignmentID }
        )
        if let existing = try context.fetch(descriptor).first {
            context.delete(existing)
            return true
        }
        return false
    }

    /// Applies accepted remote resources, activity, pending cleanup, and mutation
    /// cleanup in one local transaction. This method never performs transport.
    public func finalizeAcceptedReviewMutation(_ snapshot: ReviewMutationSnapshot) throws {
        try finalizeAcceptedReviewMutation(snapshot, sessionSnapshot: nil)
    }

    /// Applies accepted resources and a non-Undo recovery session atomically.
    public func finalizeAcceptedReviewMutation(
        _ snapshot: ReviewMutationSnapshot,
        sessionSnapshot: ReviewSessionSnapshot
    ) throws {
        try finalizeAcceptedReviewMutation(snapshot, sessionSnapshot: Optional(sessionSnapshot))
    }

    private func finalizeAcceptedReviewMutation(
        _ snapshot: ReviewMutationSnapshot,
        sessionSnapshot: ReviewSessionSnapshot?
    ) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        guard snapshot.phase == .accepted else {
            throw ReviewMutationError.postForbidden(snapshot.phase)
        }
        guard let accepted = snapshot.acceptedResult else {
            throw ReviewMutationError.missingAcceptedResult
        }
        guard let durable = try fetchReviewMutation(
            assignmentID: snapshot.payload.assignmentID
        ) else {
            throw ReviewMutationError.journalMissing(snapshot.payload.assignmentID)
        }
        guard durable == snapshot else {
            throw ReviewMutationError.journalMismatch
        }
        do {
            if let updatedAssignment = accepted.updatedAssignment {
                try upsertAssignment(updatedAssignment)
            }
            try insertSubmittedReviewIfNeeded(accepted.review)

            let assignmentID = snapshot.payload.assignmentID
            let pendingDescriptor = FetchDescriptor<PersistentPendingReview>(
                predicate: #Predicate<PersistentPendingReview> { $0.assignmentID == assignmentID }
            )
            if let pending = try context.fetch(pendingDescriptor).first {
                context.delete(pending)
            }
            _ = try applyReviewMutationDelete(assignmentID: assignmentID)
            if let sessionSnapshot {
                try applyReviewSession(sessionSnapshot)
            }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: - Review Session Journal

    public func saveReviewSession(_ snapshot: ReviewSessionSnapshot) throws {
        try applyReviewSession(snapshot)
        try save()
    }

    func saveEncodedReviewSession(_ encoded: EncodedReviewSession) throws {
        guard encoded.version == ReviewSessionSnapshot.currentVersion else {
            throw ReviewMutationError.unsupportedVersion(encoded.version)
        }
        try applyEncodedReviewSession(encoded)
        try save()
    }

    private func applyReviewSession(
        _ snapshot: ReviewSessionSnapshot, permitsKnownLegacy: Bool = false
    ) throws {
        try applyEncodedReviewSession(EncodedReviewSession(snapshot, permitsKnownLegacy: permitsKnownLegacy))
    }

    private func applyEncodedReviewSession(_ encoded: EncodedReviewSession) throws {
        let descriptor = FetchDescriptor<PersistentReviewSession>(
            predicate: #Predicate<PersistentReviewSession> { $0.id == "active" }
        )
        if let existing = try context.fetch(descriptor).first {
            existing.version = encoded.version
            existing.snapshotData = encoded.data
            existing.updatedAt = encoded.savedAt
        } else {
            context.insert(PersistentReviewSession(
                version: encoded.version,
                snapshotData: encoded.data,
                updatedAt: encoded.savedAt
            ))
        }
    }

    public func fetchReviewSession() throws -> ReviewSessionSnapshot? {
        let descriptor = FetchDescriptor<PersistentReviewSession>(
            predicate: #Predicate<PersistentReviewSession> { $0.id == "active" }
        )
        guard let persistent = try context.fetch(descriptor).first else { return nil }
        return try decodeReviewSession(persistent)
    }

    private func decodeReviewSession(_ persistent: PersistentReviewSession) throws -> ReviewSessionSnapshot {
        guard ReviewSessionSnapshot.isKnownVersion(persistent.version) else {
            throw ReviewMutationError.unsupportedVersion(persistent.version)
        }
        let snapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self,
            from: persistent.snapshotData
        )
        guard snapshot.version == persistent.version else {
            throw ReviewMutationError.journalMismatch
        }
        return snapshot
    }

    public func clearReviewSession() throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            try applyActiveReviewSessionDelete()
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func applyActiveReviewSessionDelete() throws {
        let descriptor = FetchDescriptor<PersistentReviewSession>(
            predicate: #Predicate<PersistentReviewSession> { $0.id == "active" }
        )
        for row in try context.fetch(descriptor) { context.delete(row) }
    }

    /// One local transaction; no transport, suspension, or re-interpretation of old intervals.
    public func quarantineStaleReviewWork(_ request: ReviewRecoveryQuarantineRequest) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        let pending = try fetchPendingReviewsChecked()
        try request.validateDurableEvidence(
            session: fetchReviewSession(), pendingReviews: pending,
            mutations: fetchReviewMutations(), activeQueue: fetchActiveQueueItemsChecked()
        )
        let active = try context.fetch(FetchDescriptor<PersistentReviewSession>(
            predicate: #Predicate<PersistentReviewSession> { $0.id == "active" }
        )).first
        let mutationRows = try context.fetch(FetchDescriptor<PersistentReviewMutation>())
        let companionRows = try context.fetch(FetchDescriptor<PersistentCompanionQueueItem>())
        guard zip(mutationRows, try mutationRows.map(decodeReviewMutation)).allSatisfy({
            $0.0.assignmentID == $0.1.payload.assignmentID
        }) else {
            throw ReviewRecoveryQuarantineError.evidenceChanged
        }
        let archive = makeReviewQuarantine(
            request: request, active: active, pending: pending,
            mutationRows: mutationRows, companionRows: companionRows
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let selected = request.selectedAssignmentIDs
        do {
            context.insert(PersistentReviewSession(
                id: reviewArchiveStorageID(archive), version: archive.version,
                snapshotData: try encoder.encode(archive), updatedAt: archive.quarantinedAt
            ))
            for pending in pending where selected.contains(pending.assignmentID) {
                _ = try applyPendingReviewDelete(assignmentID: pending.assignmentID)
            }
            for mutation in mutationRows where selected.contains(mutation.assignmentID) {
                context.delete(mutation)
            }
            for companion in companionRows where selected.contains(companion.assignmentID) {
                context.delete(companion)
            }
            if let retained = request.retainedPretransportMutation { try applyReviewMutation(retained) }
            if let successor = request.successorSession {
                try applyReviewSession(successor, permitsKnownLegacy: true)
            } else {
                try applyActiveReviewSessionDelete()
            }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func makeReviewQuarantine(
        request: ReviewRecoveryQuarantineRequest,
        active: PersistentReviewSession?,
        pending: [PendingReviewSnapshot],
        mutationRows: [PersistentReviewMutation],
        companionRows: [PersistentCompanionQueueItem]
    ) -> ReviewRecoveryQuarantine {
        ReviewRecoveryQuarantine(
            request: request,
            originalSession: active.map {
                ReviewRecoverySessionEvidence(
                    version: $0.version, snapshotData: $0.snapshotData, updatedAt: $0.updatedAt
                )
            },
            pendingReviews: pending.map(ReviewRecoveryPendingEvidence.init),
            mutations: mutationRows.map {
                ReviewRecoveryMutationEvidence(
                    assignmentID: $0.assignmentID, version: $0.version, payloadData: $0.payloadData,
                    phase: $0.phase, acceptedResultData: $0.acceptedResultData,
                    statusMessage: $0.statusMessage, retryAvailableAt: $0.retryAvailableAt, updatedAt: $0.updatedAt
                )
            },
            companionQueue: companionRows.map {
                ReviewRecoveryCompanionEvidence(
                    id: $0.id, assignmentID: $0.assignmentID, subjectID: $0.subjectID,
                    subjectType: $0.subjectType, questionType: $0.questionType, addedAt: $0.addedAt
                )
            }
        )
    }

    public func fetchReviewQuarantines() throws -> [ReviewRecoveryQuarantine] {
        let descriptor = FetchDescriptor<PersistentReviewSession>(sortBy: [SortDescriptor(\.updatedAt)])
        return try context.fetch(descriptor).filter {
            $0.id.hasPrefix("quarantine.") || $0.id.hasPrefix("deferred-review.")
        }.map(decodeReviewArchive)
    }

    public func fetchDeferredReviewCutoffs() throws -> [Int: Date] {
        let descriptor = FetchDescriptor<PersistentReviewSession>(
            predicate: #Predicate<PersistentReviewSession> { $0.id.starts(with: "deferred-review.") }
        )
        return try ReviewRecoveryQuarantine.deferredCutoffs(in: context.fetch(descriptor).map(decodeReviewArchive))
    }

    private func decodeReviewArchive(_ row: PersistentReviewSession) throws -> ReviewRecoveryQuarantine {
        guard row.version == ReviewRecoveryQuarantine.currentVersion else {
            throw ReviewRecoveryQuarantineError.unsupportedArchiveVersion(row.version)
        }
        let archive = try JSONDecoder().decode(ReviewRecoveryQuarantine.self, from: row.snapshotData)
        guard archive.version == row.version, row.id == reviewArchiveStorageID(archive),
              archive.quarantinedAt == row.updatedAt else {
            throw ReviewRecoveryQuarantineError.evidenceChanged
        }
        return archive
    }

    private func reviewArchiveStorageID(_ archive: ReviewRecoveryQuarantine) -> String {
        let prefix = archive.deferredThrough == nil ? "quarantine." : "deferred-review."
        return prefix + archive.id.uuidString
    }

    /// This table holds both recovery evidence and a derived dictionary cache.
    /// Final Wrap Up leaves accepted history in the active slot for the completion screen.
    func hasUnfinishedReviewWork() throws -> Bool {
        let descriptor = FetchDescriptor<PersistentReviewSession>(
            predicate: #Predicate { $0.id != "offline-review-synonyms" }
        )
        for row in try context.fetch(descriptor) {
            if row.id == "active", isCompletedReviewSession(row) { continue }
            guard row.id.hasPrefix("offline-review."),
                  try decodeOfflineReviewCompletion(row).syncStatus == .synced else { return true }
        }
        return false
    }

    private func isCompletedReviewSession(_ row: PersistentReviewSession) -> Bool {
        guard row.version == ReviewSessionSnapshot.currentVersion,
              let snapshot = try? decodeReviewSession(row), snapshot.savedAt == row.updatedAt,
              snapshot.state == "complete", snapshot.stateMessage == nil, snapshot.phase == "answering",
              ["normal", "finishPendingOnly"].contains(snapshot.queuePolicy),
              snapshot.currentItem == nil, snapshot.currentPromptSource == nil,
              snapshot.unseenQueue.isEmpty, snapshot.activeQueue.isEmpty,
              snapshot.readyOrder.isEmpty, snapshot.delayedOrder == [], snapshot.sessionItems.isEmpty,
              snapshot.stepCount >= 0, snapshot.pronunciationRandomOffset >= 0, snapshot.queueRandomState != nil,
              snapshot.userAnswer.isEmpty, snapshot.lastAnswerCorrect == nil, snapshot.answerFeedbackHint == nil,
              snapshot.submissionError == nil, snapshot.retryAvailableAt == nil,
              snapshot.pendingCommitAssignmentID == nil, snapshot.pendingHalfCompletionCount == 0,
              snapshot.undo == nil, !snapshot.canUndo, !snapshot.isRetryingUndoPersistence,
              !snapshot.isWrapUpEnabled, snapshot.wrapUpRemainingCount == 0, snapshot.wrapUpAssignmentIDs == nil,
              snapshot.needsQueueRebuildAfterQuarantine != true, (snapshot.quarantinedAttemptIDs ?? []).isEmpty,
              snapshot.attemptHistory.last?.wasCorrect == true,
              Set(snapshot.attemptHistory.map(\.id)).count == snapshot.attemptHistory.count,
              (try? snapshot.validatedLocalSubjects()) != nil else { return false }

        // Acceptance stamps every attempt for the interval, including earlier mistakes.
        return snapshot.attemptHistory.allSatisfy {
            $0.assignmentID > 0 && (1...8).contains($0.startingSRSStage ?? 0) &&
                (1...9).contains($0.endingSRSStage ?? 0)
        }
    }

    // Different review screens can construct repositories over the same main-actor store.
    var isSyncingOfflineBacklog = false
    var sendingOfflineAssignmentID: Int?

    func offlineReviewOwnerID() throws -> String? {
        let users = try context.fetch(FetchDescriptor<PersistentUser>())
        guard users.count == 1, let id = users.first?.id, !id.isEmpty else { return nil }
        return id
    }

    public func fetchOfflineReviewCompletions() throws -> [OfflineReviewCompletion] {
        let descriptor = FetchDescriptor<PersistentReviewSession>(
            predicate: #Predicate<PersistentReviewSession> { $0.id.starts(with: "offline-review.") }
        )
        return try context.fetch(descriptor).map(decodeOfflineReviewCompletion)
    }

    func fetchOfflineReviewCompletion(id: UUID) throws -> OfflineReviewCompletion? {
        try offlineReviewRow(id: id).map(decodeOfflineReviewCompletion)
    }

    private func offlineReviewRow(id: UUID) throws -> PersistentReviewSession? {
        let storageID = "offline-review.\(id.uuidString)"
        let descriptor = FetchDescriptor<PersistentReviewSession>(predicate: #Predicate { $0.id == storageID })
        return try context.fetch(descriptor).first
    }

    private func decodeOfflineReviewCompletion(_ row: PersistentReviewSession) throws -> OfflineReviewCompletion {
        guard row.version == 1 else { throw ReviewMutationError.unsupportedVersion(row.version) }
        let completion = try JSONDecoder().decode(OfflineReviewCompletion.self, from: row.snapshotData)
        guard row.id == "offline-review.\(completion.id.uuidString)" else {
            throw ReviewMutationError.journalMismatch
        }
        return completion
    }

    public func finalizeOfflineReview(
        pending: PendingReviewSnapshot, expected: ReviewSessionSnapshot, successor: ReviewSessionSnapshot
    ) throws -> OfflineReviewCompletion {
        guard !context.hasChanges else { throw ReviewAnswerPersistenceError.dirtyPersistenceContext }
        guard try fetchReviewSession() == expected,
              try fetchPendingReviewChecked(assignmentID: pending.assignmentID) == pending,
              try fetchReviewMutation(assignmentID: pending.assignmentID) == nil,
              successor.pendingCommitAssignmentID == nil, successor.undo == nil, !successor.canUndo,
              successor.currentItem == expected.currentItem, successor.attemptHistory == expected.attemptHistory else {
            throw ReviewMutationError.journalMismatch
        }
        try expected.validateLocalFeedbackRecovery(pending: pending, mutations: [])
        let answer = try expected.offlineCompletion(for: pending, ownerID: offlineReviewOwnerID())
        let completion = answer.assignmentRevision == nil ? answer.transitioning(to: .needsReview) : answer
        // SwiftData's unique-key upsert must never replace a prior answer or its receipt.
        guard try offlineReviewRow(id: completion.id) == nil else { throw ReviewMutationError.journalMismatch }
        do {
            context.insert(PersistentReviewSession(
                id: "offline-review.\(completion.id.uuidString)", version: 1,
                snapshotData: try JSONEncoder().encode(completion), updatedAt: pending.updatedAt
            ))
            _ = try applyPendingReviewDelete(assignmentID: pending.assignmentID)
            try applyReviewSession(successor)
            try save()
            return completion
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Assignment lookup suspends. Recheck the interval against the durable rows at the point of claim.
    func claimOfflineReview(_ record: OfflineReviewCompletion) throws -> OfflineReviewCompletion? {
        guard record.syncStatus == .waiting, record.belongsTo(try offlineReviewOwnerID()),
              try !fetchOfflineReviewCompletions().contains(where: {
                  $0.interval == record.interval && $0.id != record.id
              }) else { return nil }
        let outbound = record.transitioning(to: .unconfirmed)
        try updateOfflineReview(record, to: outbound)
        return outbound
    }

    /// Commits transitions before transport and records a matching receipt with local activity in one save.
    func updateOfflineReview(
        _ expected: OfflineReviewCompletion,
        to updated: OfflineReviewCompletion,
        receipt: ReviewSubmission? = nil,
        observedAssignment: Assignment? = nil
    ) throws {
        guard !context.hasChanges else { throw ReviewAnswerPersistenceError.dirtyPersistenceContext }
        guard let row = try offlineReviewRow(id: expected.id), try decodeOfflineReviewCompletion(row) == expected else {
            throw ReviewMutationError.journalMismatch
        }
        do {
            row.snapshotData = try JSONEncoder().encode(updated)
            if let receipt { try insertSubmittedReviewIfNeeded(receipt.review) }
            if let assignment = receipt?.updatedAssignment ?? observedAssignment, assignment.dataUpdatedAt != nil {
                try upsertAssignment(assignment)
            }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: - Active Queue

    public func upsertActiveQueueItem(assignmentID: Int, subjectID: Int,
                                       subjectType: String, questionType: String) throws {
        try applyActiveQueueUpsert(
            assignmentID: assignmentID,
            subjectID: subjectID,
            subjectType: subjectType,
            questionType: questionType
        )
        try save()
    }

    private func applyActiveQueueUpsert(
        assignmentID: Int,
        subjectID: Int,
        subjectType: String,
        questionType: String
    ) throws {
        let itemID = "\(assignmentID)-\(questionType)"
        let descriptor = FetchDescriptor<PersistentCompanionQueueItem>(
            predicate: #Predicate<PersistentCompanionQueueItem> { $0.id == itemID }
        )
        if try context.fetch(descriptor).first != nil {
            // Already exists; nothing to update (addedAt stays from original insert)
        } else {
            context.insert(PersistentCompanionQueueItem(
                assignmentID: assignmentID,
                subjectID: subjectID,
                subjectType: subjectType,
                questionType: questionType
            ))
        }
    }

    /// Legacy fail-open read retained for test compatibility.
    @available(*, deprecated, message: "Use fetchActiveQueueItemsChecked() so storage failures remain visible.")
    public func fetchActiveQueueItems() -> [ActiveQueueItemSnapshot] {
        let descriptor = FetchDescriptor<PersistentCompanionQueueItem>(
            sortBy: [SortDescriptor(\.addedAt)]
        )
        let persistents = (try? context.fetch(descriptor)) ?? []
        return persistents.map { ActiveQueueItemSnapshot(from: $0) }
    }

    /// Reads the interrupted Review companion queue without hiding storage failures.
    public func fetchActiveQueueItemsChecked() throws -> [ActiveQueueItemSnapshot] {
        let descriptor = FetchDescriptor<PersistentCompanionQueueItem>(
            sortBy: [SortDescriptor(\.addedAt)]
        )
        return try context.fetch(descriptor).map { ActiveQueueItemSnapshot(from: $0) }
    }

    public func deleteActiveQueueItem(assignmentID: Int, questionType: String) throws {
        if try applyActiveQueueDelete(assignmentID: assignmentID, questionType: questionType) {
            try save()
        }
    }

    private func applyActiveQueueDelete(assignmentID: Int, questionType: String) throws -> Bool {
        let itemID = "\(assignmentID)-\(questionType)"
        let descriptor = FetchDescriptor<PersistentCompanionQueueItem>(
            predicate: #Predicate<PersistentCompanionQueueItem> { $0.id == itemID }
        )
        if let existing = try context.fetch(descriptor).first {
            context.delete(existing)
            return true
        }
        return false
    }

    /// Saves the graded result and all active-queue changes as one SwiftData transaction.
    public func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot]
    ) throws {
        try persistReviewAnswer(
            pendingReview: pendingReview,
            activeQueueUpserts: activeQueueUpserts,
            activeQueueDeletes: activeQueueDeletes,
            sessionSnapshot: nil
        )
    }

    /// Restores pending progress, companion queue rows, and the visible session
    /// in one SwiftData transaction so interruption cannot expose a split Undo.
    public func persistReviewUndo(
        pendingProgress: ReviewPendingProgressMutation,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        preparedMutationToDelete: ReviewMutationSnapshot?,
        sessionSnapshot: ReviewSessionSnapshot
    ) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            switch pendingProgress {
            case .upsert(let pendingReview):
                try applyPendingReview(pendingReview)
            case .delete(let assignmentID):
                _ = try applyPendingReviewDelete(assignmentID: assignmentID)
            }
            for item in activeQueueUpserts {
                try applyActiveQueueUpsert(
                    assignmentID: item.assignmentID,
                    subjectID: item.subjectID,
                    subjectType: item.subjectType,
                    questionType: item.questionType
                )
            }
            for item in activeQueueDeletes {
                _ = try applyActiveQueueDelete(
                    assignmentID: item.assignmentID,
                    questionType: item.questionType
                )
            }
            if let preparedMutationToDelete {
                guard preparedMutationToDelete.phase == .prepared else {
                    throw ReviewMutationError.postForbidden(preparedMutationToDelete.phase)
                }
                guard let durable = try fetchReviewMutation(
                    assignmentID: preparedMutationToDelete.payload.assignmentID
                ) else {
                    throw ReviewMutationError.journalMissing(
                        preparedMutationToDelete.payload.assignmentID
                    )
                }
                guard durable == preparedMutationToDelete else {
                    throw ReviewMutationError.journalMismatch
                }
                _ = try applyReviewMutationDelete(
                    assignmentID: preparedMutationToDelete.payload.assignmentID
                )
            }
            try applyReviewSession(sessionSnapshot)
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func recordingOfflineEvidence(
        _ snapshot: ReviewSessionSnapshot, pending: PendingReviewSnapshot
    ) throws -> ReviewSessionSnapshot {
        guard let owner = try offlineReviewOwnerID() else { return snapshot }
        let revision: Date?
        if let cached = try fetchAssignmentChecked(id: pending.assignmentID),
           cached.subjectID == pending.subjectID, cached.subjectType == pending.subjectType,
           cached.availableAt == pending.originalAvailableAt, cached.srsStage == pending.originalSRSStage,
           !cached.hidden, cached.startedAt != nil,
           let updated = cached.serverRevision, updated <= pending.updatedAt {
            revision = updated
        } else {
            revision = nil
        }
        return try snapshot.recordingOfflineEvidence(for: pending, ownerID: owner, revision: revision)
    }

    /// Saves the final graded answer and its frozen mutation preflight in the
    /// same SwiftData transaction.
    public func persistReviewAnswer(
        pendingReview: PendingReviewSnapshot,
        activeQueueUpserts: [ActiveQueueItemSnapshot],
        activeQueueDeletes: [ActiveQueueItemSnapshot],
        sessionSnapshot: ReviewSessionSnapshot?,
        offlineStudyAvailability: OfflineStudyAvailability = .production
    ) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            try applyPendingReview(pendingReview)
            for item in activeQueueUpserts {
                try applyActiveQueueUpsert(
                    assignmentID: item.assignmentID,
                    subjectID: item.subjectID,
                    subjectType: item.subjectType,
                    questionType: item.questionType
                )
            }
            for item in activeQueueDeletes {
                _ = try applyActiveQueueDelete(
                    assignmentID: item.assignmentID,
                    questionType: item.questionType
                )
            }
            if var sessionSnapshot {
                if offlineStudyAvailability == .enabled, pendingReview.isComplete {
                    sessionSnapshot = try recordingOfflineEvidence(sessionSnapshot, pending: pendingReview)
                }
                try applyReviewSession(sessionSnapshot)
            }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    public func clearActiveQueue() throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            let descriptor = FetchDescriptor<PersistentCompanionQueueItem>()
            let all = try context.fetch(descriptor)
            for item in all {
                context.delete(item)
            }
            if !all.isEmpty {
                try save()
            }
        } catch {
            context.rollback()
            throw error
        }
    }

    public func pruneActiveQueue(validAssignmentIDs: Set<Int>) throws {
        guard context.hasChanges == false else {
            throw ReviewAnswerPersistenceError.dirtyPersistenceContext
        }
        do {
            let descriptor = FetchDescriptor<PersistentCompanionQueueItem>()
            let persistents = try context.fetch(descriptor)
            var mutated = false
            for item in persistents where !validAssignmentIDs.contains(item.assignmentID) {
                context.delete(item)
                mutated = true
            }
            if mutated {
                try save()
            }
        } catch {
            context.rollback()
            throw error
        }
    }

    // MARK: - Study Materials

    public func saveStudyMaterials(_ materials: [StudyMaterial]) throws {
        for material in materials {
            upsertStudyMaterial(material)
        }
        try save()
    }

    /// Replaces the cached Study Material slice covered by a filtered API request.
    ///
    /// A requested subject omitted from a successful response has no Study Material,
    /// so its cached row must not survive as an apparently current synonym source.
    public func replaceStudyMaterials(
        _ materials: [StudyMaterial],
        forRequestedSubjectIDs requestedSubjectIDs: [Int]
    ) throws {
        let requestedSubjectIDSet = Set(requestedSubjectIDs)
        let returnedSubjectIDSet = Set(materials.map(\.data.subjectID))

        do {
            let cachedMaterials = try context.fetch(FetchDescriptor<PersistentStudyMaterial>())
            for cachedMaterial in cachedMaterials
                where requestedSubjectIDSet.contains(cachedMaterial.subjectID)
                    && !returnedSubjectIDSet.contains(cachedMaterial.subjectID)
            {
                context.delete(cachedMaterial)
            }
            for material in materials {
                upsertStudyMaterial(material)
            }
            if returnedSubjectIDSet.isSubset(of: requestedSubjectIDSet),
               returnedSubjectIDSet.count == materials.count, !requestedSubjectIDSet.isEmpty {
                var known = try fetchOfflineReviewSynonyms()
                for id in requestedSubjectIDSet { known[id] = [] }
                for material in materials { known[material.data.subjectID] = material.data.meaningSynonyms }
                try saveOfflineReviewSynonyms(known)
            }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    public func fetchOfflineReviewSynonyms() throws -> [Int: [String]] {
        guard let row = try offlineReviewSynonymRow() else { return [:] }
        guard row.version == 1 else { throw ReviewMutationError.unsupportedVersion(row.version) }
        return try JSONDecoder().decode([Int: [String]].self, from: row.snapshotData)
    }

    private func offlineReviewSynonymRow() throws -> PersistentReviewSession? {
        try context.fetch(FetchDescriptor<PersistentReviewSession>(
            predicate: #Predicate<PersistentReviewSession> { $0.id == "offline-review-synonyms" }
        )).first
    }

    private func saveOfflineReviewSynonyms(_ values: [Int: [String]]) throws {
        let bytes = try JSONEncoder().encode(values)
        if let existing = try offlineReviewSynonymRow() {
            existing.snapshotData = bytes
            existing.updatedAt = Date()
        } else {
            context.insert(PersistentReviewSession(
                id: "offline-review-synonyms", version: 1, snapshotData: bytes, updatedAt: Date()
            ))
        }
    }

    public func saveStudyMaterialSnapshot(_ snapshot: StudyMaterialSnapshot) throws {
        let subjectID = snapshot.subjectID
        let descriptor = FetchDescriptor<PersistentStudyMaterial>(
            predicate: #Predicate<PersistentStudyMaterial> { $0.subjectID == subjectID }
        )
        if let existing = try context.fetch(descriptor).first {
            existing.meaningNote = snapshot.meaningNote
            existing.readingNote = snapshot.readingNote
            existing.meaningSynonyms = snapshot.meaningSynonyms
            existing.updatedAt = snapshot.updatedAt
        } else {
            context.insert(PersistentStudyMaterial(
                subjectID: snapshot.subjectID,
                meaningNote: snapshot.meaningNote,
                readingNote: snapshot.readingNote,
                meaningSynonyms: snapshot.meaningSynonyms,
                updatedAt: snapshot.updatedAt
            ))
        }
        do {
            var known = try fetchOfflineReviewSynonyms()
            known[subjectID] = snapshot.meaningSynonyms
            try saveOfflineReviewSynonyms(known)
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private func upsertStudyMaterial(_ studyMaterial: StudyMaterial) {
        let subjectID = studyMaterial.data.subjectID
        let descriptor = FetchDescriptor<PersistentStudyMaterial>(
            predicate: #Predicate<PersistentStudyMaterial> { $0.subjectID == subjectID }
        )
        if let existing = try? context.fetch(descriptor).first {
            existing.meaningNote = studyMaterial.data.meaningNote
            existing.readingNote = studyMaterial.data.readingNote
            existing.meaningSynonyms = studyMaterial.data.meaningSynonyms
            existing.updatedAt = studyMaterial.dataUpdatedAt ?? Date()
        } else {
            context.insert(PersistentStudyMaterial(from: studyMaterial))
        }
    }

    public func fetchStudyMaterial(subjectID: Int) -> StudyMaterialSnapshot? {
        let descriptor = FetchDescriptor<PersistentStudyMaterial>(
            predicate: #Predicate<PersistentStudyMaterial> { $0.subjectID == subjectID }
        )
        guard let persistent = try? context.fetch(descriptor).first else { return nil }
        return StudyMaterialSnapshot(from: persistent)
    }

    public func fetchStudyMaterials(subjectIDs: [Int]? = nil) -> [StudyMaterialSnapshot] {
        let descriptor = FetchDescriptor<PersistentStudyMaterial>()
        let persistents = (try? context.fetch(descriptor)) ?? []
        guard let subjectIDs, !subjectIDs.isEmpty else {
            return persistents.map { StudyMaterialSnapshot(from: $0) }
        }
        let set = Set(subjectIDs)
        return persistents
            .filter { set.contains($0.subjectID) }
            .map { StudyMaterialSnapshot(from: $0) }
    }
}

extension PersistenceManager: AccountPersistenceTransitionCleaning {}
