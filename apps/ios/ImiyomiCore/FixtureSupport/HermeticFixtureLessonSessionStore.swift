import Foundation

struct HermeticFixtureLessonSessionBinding: Codable, Equatable, Sendable {
    let formatVersion: Int
    let contentVersion: Int
    let snapshotBytes: Data
}

enum HermeticFixtureLessonSessionCanonicalizer {
    static let formatVersion = 1

    static func binding(
        contentVersion: Int,
        session: LessonSessionSnapshot
    ) throws -> HermeticFixtureLessonSessionBinding {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .millisecondsSince1970
        return HermeticFixtureLessonSessionBinding(
            formatVersion: formatVersion,
            contentVersion: contentVersion,
            snapshotBytes: try encoder.encode(session)
        )
    }

    static func decodeSession(
        from binding: HermeticFixtureLessonSessionBinding
    ) throws -> LessonSessionSnapshot {
        guard binding.formatVersion == formatVersion else {
            throw HermeticFixtureScriptContractError.lessonFixtureSessionStoreCorrupt
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        guard let session = try? decoder.decode(
            LessonSessionSnapshot.self,
            from: binding.snapshotBytes
        ), try Self.binding(
            contentVersion: binding.contentVersion,
            session: session
        ) == binding else {
            throw HermeticFixtureScriptContractError.lessonFixtureSessionStoreCorrupt
        }
        return session
    }
}

/// Opaque evidence issued only after the fixture store reloads exact session bytes.
public struct HermeticFixtureLessonSessionDurableProof: Equatable, Sendable {
    let scope: FixtureAccountScope
    let binding: HermeticFixtureLessonSessionBinding
}

/// A fixture-owned session plus its non-forgeable reload proof.
public struct HermeticFixtureReloadedLessonSession: Equatable, Sendable {
    public let session: LessonSessionSnapshot
    public let proof: HermeticFixtureLessonSessionDurableProof

    init(
        session: LessonSessionSnapshot,
        proof: HermeticFixtureLessonSessionDurableProof
    ) {
        self.session = session
        self.proof = proof
    }
}

struct HermeticFixtureLessonSessionEnvelope: Codable, Equatable {
    let version: Int
    let scope: FixtureAccountScope
    let binding: HermeticFixtureLessonSessionBinding
}

/// Fixture-only Lesson session persistence with insert-and-reload proof issuance.
public actor HermeticFixtureLessonSessionStore {
    static let envelopeVersion = 1
    private static let coordination = HermeticFixtureStorageCriticalSection.shared

    private let defaults: UserDefaults
    private let scope: FixtureAccountScope
    public nonisolated let storageKey: String

    public init(capability: HermeticFixtureScriptStorageCapability) {
        defaults = capability.defaults
        scope = capability.scope
        storageKey = "WaniKani.Fixtures.LessonSession.v1.\(capability.scope.storagePartition)"
    }

    /// Inserts exact bytes if absent, then reloads and decodes them before issuing proof.
    public func insertAndReload(
        _ session: LessonSessionSnapshot,
        contentVersion: Int
    ) throws -> HermeticFixtureReloadedLessonSession {
        try Task.checkCancellation()
        let requestedBinding = try HermeticFixtureLessonSessionCanonicalizer.binding(
            contentVersion: contentVersion,
            session: session
        )
        return try Self.coordination.sync {
            try Task.checkCancellation()
            if let existing = try loadEnvelope() {
                guard existing.binding.contentVersion == contentVersion else {
                    throw HermeticFixtureScriptContractError
                        .lessonFixtureSessionStoreContentVersionMismatch
                }
                guard existing.binding == requestedBinding else {
                    throw HermeticFixtureScriptContractError
                        .lessonFixtureSessionStoreSnapshotMismatch
                }
            } else {
                let envelope = HermeticFixtureLessonSessionEnvelope(
                    version: Self.envelopeVersion,
                    scope: scope,
                    binding: requestedBinding
                )
                let data = try JSONEncoder().encode(envelope)
                try Task.checkCancellation()
                defaults.set(data, forKey: storageKey)
            }
            try Task.checkCancellation()
            guard let reloaded = try loadEnvelope() else {
                throw HermeticFixtureScriptContractError.lessonFixtureSessionStoreMissing
            }
            return try makeReloadedSession(
                from: reloaded,
                expectedContentVersion: contentVersion
            )
        }
    }

    /// Reloads current fixture bytes; only this path can issue a durable proof.
    public func reload(
        contentVersion: Int
    ) throws -> HermeticFixtureReloadedLessonSession? {
        try Task.checkCancellation()
        return try Self.coordination.sync {
            try Task.checkCancellation()
            guard let envelope = try loadEnvelope() else { return nil }
            return try makeReloadedSession(
                from: envelope,
                expectedContentVersion: contentVersion
            )
        }
    }

    /// Explicit fixture cleanup; deletion never fabricates a replacement proof.
    public func deleteSession(onCoordinationContention: (() -> Void)? = nil) {
        let removeSession = {
            self.defaults.removeObject(forKey: self.storageKey)
        }
        if let onCoordinationContention {
            Self.coordination.sync(
                onContention: onCoordinationContention,
                removeSession
            )
        } else {
            Self.coordination.sync(removeSession)
        }
    }

    private func loadEnvelope() throws -> HermeticFixtureLessonSessionEnvelope? {
        guard let stored = defaults.object(forKey: storageKey) else { return nil }
        guard let data = stored as? Data,
              let envelope = try? JSONDecoder().decode(
                HermeticFixtureLessonSessionEnvelope.self,
                from: data
              ),
              envelope.version == Self.envelopeVersion,
              envelope.scope == scope else {
            throw HermeticFixtureScriptContractError.lessonFixtureSessionStoreCorrupt
        }
        return envelope
    }

    private func makeReloadedSession(
        from envelope: HermeticFixtureLessonSessionEnvelope,
        expectedContentVersion: Int
    ) throws -> HermeticFixtureReloadedLessonSession {
        guard envelope.binding.contentVersion == expectedContentVersion else {
            throw HermeticFixtureScriptContractError
                .lessonFixtureSessionStoreContentVersionMismatch
        }
        let session = try HermeticFixtureLessonSessionCanonicalizer.decodeSession(
            from: envelope.binding
        )
        return HermeticFixtureReloadedLessonSession(
            session: session,
            proof: HermeticFixtureLessonSessionDurableProof(
                scope: scope,
                binding: envelope.binding
            )
        )
    }
}
