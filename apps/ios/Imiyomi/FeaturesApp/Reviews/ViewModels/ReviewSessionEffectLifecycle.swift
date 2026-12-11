import Combine
import Foundation
import WaniKaniCore

enum ReviewSessionEffectKind: String, CaseIterable, Sendable {
    case load
    case visiblePersistence
    case answerPersistence
    case submission
    case offlineSync
    case reconciliation
    case undo
    case staleRecovery
    case navigationCleanup
    case settings
    case subjectRead
    case studyMaterialRead
    case studyMaterialWrite
}

struct ReviewSessionEffectGeneration: Equatable, Sendable {
    let rawValue: UInt64
}

struct ReviewSessionEffectDrainSnapshot: Equatable, Sendable {
    let closedGeneration: ReviewSessionEffectGeneration
    let activeEffects: [ReviewSessionEffectKind: Int]

    var isDrained: Bool { activeEffects.values.allSatisfy { $0 == 0 } }
}

/// Opaque evidence that one specific Review lifecycle closed acquisition and drained.
///
/// Raw generation equality is deliberately insufficient: only the lifecycle in this
/// file can construct a proof carrying its immutable, process-local identity. Root remains
/// responsible for binding this proof to the retained scope and a single durable account
/// transition. The identity is not serialized or recreated after process death.
struct ReviewSessionEffectDrainProof: Equatable, Sendable {
    fileprivate final class Identity: Sendable {}

    let snapshot: ReviewSessionEffectDrainSnapshot
    private let identity: Identity

    fileprivate init(snapshot: ReviewSessionEffectDrainSnapshot, identity: Identity) {
        self.snapshot = snapshot
        self.identity = identity
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.identity === rhs.identity && lhs.snapshot == rhs.snapshot
    }

    fileprivate func wasIssued(by identity: Identity) -> Bool {
        self.identity === identity
    }
}

enum ReviewPendingPostIdentityReadback: Equatable, Sendable {
    case absent
    case present(ReviewMutationPayload)
    case ambiguous
}

@MainActor
final class ReviewSessionEffectLifecycle {
    final class Lease {
        fileprivate let id: UUID
        let generation: ReviewSessionEffectGeneration
        let kind: ReviewSessionEffectKind

        fileprivate init(
            id: UUID,
            generation: ReviewSessionEffectGeneration,
            kind: ReviewSessionEffectKind
        ) {
            self.id = id
            self.generation = generation
            self.kind = kind
        }
    }

    private let generation: ReviewSessionEffectGeneration
    private let drainProofIdentity = ReviewSessionEffectDrainProof.Identity()
    private var acceptsAcquisition = true
    private let closureNotifications = PassthroughSubject<Void, Never>()
    private var active: [UUID: ReviewSessionEffectKind] = [:]
    private var drainWaiters: [CheckedContinuation<ReviewSessionEffectDrainSnapshot, Never>] = []

    init(
        generation: ReviewSessionEffectGeneration = .init(rawValue: 0)
    ) {
        self.generation = generation
    }

    var isAcceptingEffects: Bool { acceptsAcquisition }

    /// Main-actor, one-shot notification at the acquisition boundary. Combine
    /// owns removable subscriptions and safely handles cancellation/registration
    /// from inside a callback. Already-closed registrations run immediately.
    func observeClosure(_ onClosed: @escaping @MainActor () -> Void) -> AnyCancellable {
        guard acceptsAcquisition else {
            onClosed()
            return AnyCancellable {}
        }
        return closureNotifications.sink { onClosed() }
    }

    func acquire(_ kind: ReviewSessionEffectKind) -> Lease? {
        guard acceptsAcquisition else { return nil }
        let lease = Lease(id: UUID(), generation: generation, kind: kind)
        active[lease.id] = kind
        return lease
    }

    func release(_ lease: Lease) {
        guard lease.generation == generation,
              active.removeValue(forKey: lease.id) != nil else { return }
        resumeDrainWaitersIfNeeded()
    }

    func closeAcquisitionAndDrain(
        cancelOwnedTasks: () -> Void
    ) async -> ReviewSessionEffectDrainSnapshot {
        if acceptsAcquisition {
            acceptsAcquisition = false
            closureNotifications.send()
            closureNotifications.send(completion: .finished)
            cancelOwnedTasks()
        }
        if active.isEmpty { return snapshot() }
        return await withCheckedContinuation { drainWaiters.append($0) }
    }

    func closeAcquisitionAndDrainWithProof(
        cancelOwnedTasks: () -> Void
    ) async -> ReviewSessionEffectDrainProof {
        let drained = await closeAcquisitionAndDrain(cancelOwnedTasks: cancelOwnedTasks)
        precondition(drained.isDrained, "A Review drain proof requires zero active effects.")
        return ReviewSessionEffectDrainProof(
            snapshot: drained,
            identity: drainProofIdentity
        )
    }

    func snapshot() -> ReviewSessionEffectDrainSnapshot {
        let counts = Dictionary(grouping: active.values, by: { $0 }).mapValues(\.count)
        return ReviewSessionEffectDrainSnapshot(
            closedGeneration: generation,
            activeEffects: counts
        )
    }

    func owns(_ proof: ReviewSessionEffectDrainProof) -> Bool {
        proof.wasIssued(by: drainProofIdentity)
    }

    private func resumeDrainWaitersIfNeeded() {
        guard !acceptsAcquisition, active.isEmpty else { return }
        let result = snapshot()
        let waiters = drainWaiters
        drainWaiters.removeAll()
        waiters.forEach { $0.resume(returning: result) }
    }
}
