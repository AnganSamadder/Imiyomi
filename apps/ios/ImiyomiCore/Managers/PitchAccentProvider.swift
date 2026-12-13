import Foundation

public struct PitchPattern: Sendable, Hashable {
    public let pattern: String
    public let moraCount: Int

    public init(pattern: String, moraCount: Int) {
        self.pattern = pattern
        self.moraCount = moraCount
    }
}

/// Study only reads prepared patterns. Preparation is a separate, explicit action.
public actor PitchAccentProvider {
    // No approved dictionary revision for the beta. Build 1's unversioned source
    // caches cannot establish provenance and must not be used as a fallback.
    private static let approvedJPDictRevision: String? = nil

    private var cache: [String: [PitchPattern]] = [:]
    private let sourceLoader: (@Sendable () async throws -> [String: [PitchPattern]])?
    private let warmupTimeout: Duration
    private var loadTask: Task<Void, Never>?
    private var deadlineTask: Task<Void, Never>?
    private var loadAttemptID: UUID?
    private var loadDeadline: ContinuousClock.Instant?
    private var waiters: [UUID: CheckedContinuation<Void, Never>] = [:]

    public init(
        session: URLSession? = nil,
        requestPolicy: NetworkRequestPolicy = .currentProcess
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.pitchAccentProvider)
        warmupTimeout = .seconds(30)
        guard let revision = Self.approvedJPDictRevision else {
            sourceLoader = nil
            return
        }
        let loader = PolicyEnforcedURLLoader(session: session, requestPolicy: requestPolicy)
        sourceLoader = {
            let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
                .first?.appendingPathComponent("WaniKaniCore", isDirectory: true)
            return try await Self.loadDictionary(revision: revision, directory: directory) { request in
                let (bytes, response) = try await loader.loadBytes(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { return [:] }
                var entries: [String: Set<Int>] = [:]
                for try await line in bytes.lines {
                    try Task.checkCancellation()
                    Self.extractJPDictPitchEntries(from: line, into: &entries)
                }
                return entries.mapValues { $0.sorted() }
            }
        }
    }

    /// Synthetic tests supply the entire source without constructing production dependencies.
    init(
        sourceLoader: @escaping @Sendable () async throws -> [String: [PitchPattern]],
        warmupTimeout: Duration = .seconds(30)
    ) {
        self.sourceLoader = sourceLoader
        self.warmupTimeout = warmupTimeout
    }

    /// Only an explicit download or retry may start a load. Study never calls this.
    func prepare() async -> Bool {
        guard !Task.isCancelled, let sourceLoader else { return false }
        if !cache.isEmpty { return true }
        // Keep a timed-out source owned until it really exits. New attempts do
        // not spawn more tasks behind a dependency that ignores cancellation.
        if loadTask != nil, let loadDeadline, ContinuousClock.now >= loadDeadline { return false }
        let waiterID = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume()
                    return
                }
                waiters[waiterID] = continuation
                guard loadTask == nil else { return }
                // Dictionary data is public and account-independent. One cancelled
                // view must not cancel the bounded warmup needed by another view.
                startBoundedWarmup(sourceLoader)
            }
        } onCancel: {
            Task { await self.cancelWaiter(waiterID) }
        }
        return !Task.isCancelled && !cache.isEmpty
    }

    private func cancelWaiter(_ id: UUID) {
        waiters.removeValue(forKey: id)?.resume()
    }

    private func startBoundedWarmup(
        _ sourceLoader: @escaping @Sendable () async throws -> [String: [PitchPattern]]
    ) {
        let attemptID = UUID()
        loadAttemptID = attemptID
        let deadline = ContinuousClock.now.advanced(by: warmupTimeout)
        loadDeadline = deadline
        loadTask = Task(priority: .utility) {
            if let patterns = try? await sourceLoader(), !Task.isCancelled, ContinuousClock.now < deadline {
                cache = patterns
            }
            finishSource(attemptID: attemptID)
        }
        deadlineTask = Task {
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard !Task.isCancelled else { return }
            expireWarmup(attemptID: attemptID)
        }
    }

    /// Waits for source cleanup, including a cancelled source still being drained.
    /// Lookup callers use `patterns` so a noncooperative source cannot hold them.
    func waitForCurrentWarmup() async {
        await loadTask?.value
    }

    private func expireWarmup(attemptID: UUID) {
        guard loadAttemptID == attemptID else { return }
        loadTask?.cancel()
        deadlineTask = nil
        finishWaiters()
    }

    private func finishSource(attemptID: UUID) {
        guard loadAttemptID == attemptID else { return }
        deadlineTask?.cancel()
        deadlineTask = nil
        loadTask = nil
        loadAttemptID = nil
        loadDeadline = nil
        finishWaiters()
    }

    private func finishWaiters() {
        for continuation in waiters.values { continuation.resume() }
        waiters.removeAll()
    }

    // Keep disk I/O and decoding off the actor that serves study lookups.
    nonisolated static func loadDictionary(
        revision: String,
        directory: URL?,
        download: @Sendable (URLRequest) async throws -> [String: [Int]]
    ) async throws -> [String: [PitchPattern]] {
        guard revision.utf8.count == 40, revision.allSatisfy({ $0.isASCII && $0.isHexDigit }),
              let url = URL(
                  string: "https://raw.githubusercontent.com/birchill/%31%30%74%65%6E-ja-reader/"
                      + "\(revision)/data/words.ljson"
              )
        else { return [:] }
        let cacheURL = directory?.appendingPathComponent("jpdict_pitch_cache_v3_\(revision).plist")
        if let cacheURL, let data = try? Data(contentsOf: cacheURL),
           let compact = try? PropertyListDecoder().decode([String: [Int]].self, from: data) {
            let patterns = buildPatterns(from: compact)
            if !patterns.isEmpty { return patterns }
        }

        try Task.checkCancellation()
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.allowsCellularAccess = false
        request.allowsExpensiveNetworkAccess = false
        request.allowsConstrainedNetworkAccess = false
        let compact = try await download(request)
        try Task.checkCancellation()
        let patterns = buildPatterns(from: compact)
        guard !patterns.isEmpty else { return [:] }
        try Task.checkCancellation()
        if let directory, let cacheURL, let data = try? PropertyListEncoder().encode(compact) {
            try Task.checkCancellation()
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: cacheURL, options: .atomic)
        }
        return patterns
    }

    nonisolated static func extractJPDictPitchEntries(from line: String, into compact: inout [String: Set<Int>]) {
        guard let record = decodeJPDictRecord(from: line) else { return }
        guard !record.r.isEmpty else { return }

        let surfaceForms = record.k ?? []
        for (index, readingRaw) in record.r.enumerated() {
            let reading = normalizeReading(readingRaw)
            guard !reading.isEmpty else { continue }
            let accents = accentsForJPDictReading(at: index, in: record)
            guard !accents.isEmpty else { continue }

            let applicability = record.rm?[index]?.app
            // A kana-only entry is explicit evidence for that written form.
            // Never borrow a different word's accents merely because it sounds alike.
            if surfaceForms.isEmpty || applicability == 0 {
                compact["\(reading):\(reading)", default: []].formUnion(accents)
            }
            for (surfaceIndex, surface) in surfaceForms.enumerated() {
                if let applicability {
                    guard surfaceIndex < Int.bitWidth - 1,
                          applicability & (1 << surfaceIndex) != 0 else { continue }
                }
                let key = "\(surface):\(reading)"
                compact[key, default: []].formUnion(accents)
            }
        }
    }

    nonisolated static func extractKanjiumPitchEntries(from line: String, into compact: inout [String: Set<Int>]) {
        let parts = line.split(separator: "\t", omittingEmptySubsequences: false)
        guard parts.count >= 3 else { return }

        let surface = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        let reading = normalizeReading(String(parts[1]))
        let accents = parseAccents(String(parts[2]))

        guard !reading.isEmpty, !accents.isEmpty else { return }

        if !surface.isEmpty {
            let key = "\(surface):\(reading)"
            compact[key, default: []].formUnion(accents)
            if normalizeReading(surface) == reading {
                compact["\(reading):\(reading)", default: []].formUnion(accents)
            }
        }
    }

    nonisolated private static func decodeJPDictRecord(from line: String) -> JPDictWordRecord? {
        guard let data = line.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(JPDictWordRecord.self, from: data)
    }

    nonisolated private static func accentsForJPDictReading(at index: Int, in record: JPDictWordRecord) -> [Int] {
        guard let rm = record.rm,
              rm.indices.contains(index),
              let meta = rm[index],
              let accentValue = meta.a else {
            return []
        }
        switch accentValue {
        case .int(let accent):
            return [accent]
        case .array(let values):
            return values.map(\.i)
        }
    }

    nonisolated private static func parseAccents(_ value: String) -> [Int] {
        value
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    nonisolated static func buildPatterns(from compact: [String: [Int]]) -> [String: [PitchPattern]] {
        var rebuilt: [String: [PitchPattern]] = [:]
        rebuilt.reserveCapacity(compact.count)

        for (key, accents) in compact {
            let components = key.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard components.count == 2, !components[0].isEmpty, !components[1].isEmpty else { continue }
            let reading = String(components[1])
            let count = moraCount(for: reading)
            let uniqueSorted = Array(Set(accents.filter { (0...count).contains($0) })).sorted()
            guard !uniqueSorted.isEmpty else { continue }
            rebuilt[key] = [
                PitchPattern(
                    pattern: uniqueSorted.map(String.init).joined(separator: ","),
                    moraCount: count
                )
            ]
        }

        return rebuilt
    }

    nonisolated private static func normalizeReading(_ reading: String) -> String {
        let converted = reading.applyingTransform(.hiraganaToKatakana, reverse: true) ?? reading
        return converted.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
    }

    nonisolated private static func moraCount(for reading: String) -> Int {
        let smallKana = Set("ゃゅょぁぃぅぇぉャュョァィゥェォゎヮ")
        var count = 0
        for scalar in reading {
            if smallKana.contains(scalar) {
                continue
            }
            count += 1
        }
        return max(count, 1)
    }

    public func patterns(for characters: String, reading: String) async -> [PitchPattern] {
        guard !Task.isCancelled, !cache.isEmpty, !reading.isEmpty else { return [] }
        return Self.cachedPatterns(for: characters, reading: reading, in: cache)
    }

    nonisolated static func cachedPatterns(
        for characters: String,
        reading: String,
        in cache: [String: [PitchPattern]]
    ) -> [PitchPattern] {
        let normalizedReading = Self.normalizeReading(reading)
        let exactKey = "\(characters):\(normalizedReading)"
        if let exact = cache[exactKey] { return exact }
        guard Self.normalizeReading(characters) == normalizedReading else { return [] }
        return cache["\(normalizedReading):\(normalizedReading)"] ?? []
    }
}

private struct JPDictWordRecord: Decodable {
    let k: [String]?
    let r: [String]
    let rm: [JPDictReadingMeta?]?
}

private struct JPDictReadingMeta: Decodable {
    let a: JPDictAccentField?
    let app: Int?

    private enum CodingKeys: String, CodingKey { case a, app }

    init(from decoder: Decoder) throws {
        // JPDict compresses an empty reading-metadata object to the integer 0.
        // It means no metadata, not an accent of zero (heiban).
        let value = try decoder.singleValueContainer()
        if let marker = try? value.decode(Int.self), marker == 0 {
            a = nil
            app = nil
            return
        }
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        a = try fields.decodeIfPresent(JPDictAccentField.self, forKey: .a)
        app = try fields.decodeIfPresent(Int.self, forKey: .app)
        if let app, app < 0 {
            throw DecodingError.dataCorruptedError(
                forKey: .app, in: fields, debugDescription: "Reading applicability must be nonnegative."
            )
        }
    }
}

private struct JPDictAccentObject: Decodable {
    let i: Int
}

private enum JPDictAccentField: Decodable {
    case int(Int)
    case array([JPDictAccentObject])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else {
            self = .array(try container.decode([JPDictAccentObject].self))
        }
    }
}
