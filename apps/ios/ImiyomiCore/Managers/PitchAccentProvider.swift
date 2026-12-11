import Foundation

public struct PitchPattern: Sendable, Hashable {
    public let pattern: String
    public let moraCount: Int

    public init(pattern: String, moraCount: Int) {
        self.pattern = pattern
        self.moraCount = moraCount
    }
}

/// Provides pitch accent patterns with a JPDict-first strategy and Kanjium fallback.
///
/// Loading order:
/// 1. In-memory dictionary
/// 2. Local app-support JPDict compact cache (binary plist)
/// 3. Local app-support Kanjium compact cache (binary plist)
/// 4. Remote JPDict word data
/// 5. Remote Kanjium accents fallback
public actor PitchAccentProvider {
    private var cache: [String: [PitchPattern]] = [:] // key format: "\(surface):\(readingHiragana)"
    private var isLoaded = false
    private var lastJPDictLoadAttempt: Date?
    private var lastKanjiumLoadAttempt: Date?

    private let remoteJPDictURL = URL(
        string: "https://raw.githubusercontent.com/birchill/%31%30%74%65%6E-ja-reader/main/data/words.ljson"
    )
    private let remoteKanjiumURL = URL(
        string: "https://raw.githubusercontent.com/mifunetoshiro/kanjium/master/data/source_files/raw/accents.txt"
    )
    // Rebuild caches produced before the JPDict zero-metadata decoding fix.
    private let jpdictCacheFileName = "jpdict_pitch_cache_v2.plist"
    private let kanjiumCacheFileName = "kanjium_pitch_cache_v2.plist"
    private let remoteLoadRetryInterval: TimeInterval = 30 * 60
    private let loader: PolicyEnforcedURLLoader?
    private let sourceLoader: (@Sendable () async throws -> [String: [PitchPattern]])?
    private let warmupTimeout: Duration
    private var loadTask: Task<Void, Never>?
    private var deadlineTask: Task<Void, Never>?
    private var loadAttemptID: UUID?
    private var loadDeadline: ContinuousClock.Instant?
    private var waitingLookups: [UUID: CheckedContinuation<Void, Never>] = [:]

    public init(
        session: URLSession? = nil,
        requestPolicy: NetworkRequestPolicy = .currentProcess
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.pitchAccentProvider)
        loader = PolicyEnforcedURLLoader(session: session, requestPolicy: requestPolicy)
        sourceLoader = nil
        warmupTimeout = .seconds(30)
    }

    /// Network-free source injection for deterministic cache lifecycle tests.
    /// This initializer cannot construct transport or access the on-disk cache.
    init(
        sourceLoader: @escaping @Sendable () async throws -> [String: [PitchPattern]],
        warmupTimeout: Duration = .seconds(30)
    ) {
        loader = nil
        self.sourceLoader = sourceLoader
        self.warmupTimeout = warmupTimeout
    }

    private func loadIfNeeded() async {
        guard !isLoaded, !Task.isCancelled else { return }
        // Keep a timed-out source owned until it really exits. New lookups do
        // not spawn more tasks behind a dependency that ignores cancellation.
        if loadTask != nil, let loadDeadline, ContinuousClock.now >= loadDeadline { return }
        let lookupID = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume()
                    return
                }
                waitingLookups[lookupID] = continuation
                guard loadTask == nil else { return }
                // Dictionary data is public and account-independent. One cancelled
                // view must not cancel the bounded warmup needed by another view.
                startBoundedWarmup()
            }
        } onCancel: {
            Task { await self.cancelLookup(lookupID) }
        }
    }

    private func cancelLookup(_ id: UUID) {
        waitingLookups.removeValue(forKey: id)?.resume()
    }

    private func startBoundedWarmup() {
        let attemptID = UUID()
        loadAttemptID = attemptID
        loadDeadline = ContinuousClock.now.advanced(by: warmupTimeout)
        loadTask = Task {
            await loadSources(attemptID: attemptID)
            finishSource(attemptID: attemptID)
        }
        deadlineTask = Task { [warmupTimeout] in
            try? await Task.sleep(for: warmupTimeout)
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
        finishWaitingLookups()
    }

    private func finishSource(attemptID: UUID) {
        guard loadAttemptID == attemptID else { return }
        deadlineTask?.cancel()
        deadlineTask = nil
        loadTask = nil
        loadAttemptID = nil
        loadDeadline = nil
        finishWaitingLookups()
    }

    private func finishWaitingLookups() {
        let completedLookups = Array(waitingLookups.values)
        waitingLookups.removeAll()
        for continuation in completedLookups { continuation.resume() }
    }

    private func mayPublishLoad(attemptID: UUID) -> Bool {
        guard loadAttemptID == attemptID, !Task.isCancelled,
              let loadDeadline else { return false }
        return ContinuousClock.now < loadDeadline
    }

    private func loadSources(attemptID: UUID) async {
        if let sourceLoader {
            guard let patterns = try? await sourceLoader(),
                  mayPublishLoad(attemptID: attemptID), !patterns.isEmpty else { return }
            cache = patterns
            isLoaded = true
            return
        }
        guard mayPublishLoad(attemptID: attemptID) else { return }
        if loadFromCompactCache(fileName: jpdictCacheFileName, attemptID: attemptID) ||
            loadFromCompactCache(fileName: kanjiumCacheFileName, attemptID: attemptID) {
            isLoaded = true
            return
        }

        if mayPublishLoad(attemptID: attemptID), !shouldBackOffJPDictLoad() {
            lastJPDictLoadAttempt = Date()
            if await buildFromJPDictSource(attemptID: attemptID) {
                isLoaded = true
                return
            }
        }

        if mayPublishLoad(attemptID: attemptID), !shouldBackOffKanjiumLoad() {
            lastKanjiumLoadAttempt = Date()
            if await buildFromKanjiumSource(attemptID: attemptID) {
                isLoaded = true
                return
            }
        }

        if mayPublishLoad(attemptID: attemptID),
           loadFromCompactCache(fileName: kanjiumCacheFileName, attemptID: attemptID) {
            isLoaded = true
        }
    }

    private func shouldBackOffJPDictLoad(now: Date = Date()) -> Bool {
        guard let lastJPDictLoadAttempt else {
            return false
        }
        return now.timeIntervalSince(lastJPDictLoadAttempt) < remoteLoadRetryInterval
    }

    private func shouldBackOffKanjiumLoad(now: Date = Date()) -> Bool {
        guard let lastKanjiumLoadAttempt else {
            return false
        }
        return now.timeIntervalSince(lastKanjiumLoadAttempt) < remoteLoadRetryInterval
    }

    private func loadFromCompactCache(fileName: String, attemptID: UUID) -> Bool {
        guard let cacheURL = localCacheURL(fileName: fileName),
              let data = try? Data(contentsOf: cacheURL),
              let propertyList = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let compact = propertyList as? [String: [Int]] else {
            return false
        }

        let patterns = Self.buildPatterns(from: compact)
        guard mayPublishLoad(attemptID: attemptID), !patterns.isEmpty else { return false }
        cache = patterns
        return true
    }

    private func buildFromJPDictSource(attemptID: UUID) async -> Bool {
        guard let remoteJPDictURL, let loader else { return false }
        var request = URLRequest(url: remoteJPDictURL)
        request.timeoutInterval = 30

        guard let (bytes, response) = try? await loader.loadBytes(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return false
        }

        var compact: [String: Set<Int>] = [:]
        do {
            // Stream line-by-line to avoid loading the full dataset into memory.
            for try await line in bytes.lines {
                guard mayPublishLoad(attemptID: attemptID) else { return false }
                Self.extractJPDictPitchEntries(from: line, into: &compact)
            }
        } catch {
            return false
        }

        let finalCompact: [String: [Int]] = compact.mapValues { Array($0).sorted() }
        let patterns = Self.buildPatterns(from: finalCompact)
        guard mayPublishLoad(attemptID: attemptID), !patterns.isEmpty else { return false }

        if let cacheURL = localCacheURL(fileName: jpdictCacheFileName),
           let plistData = try? PropertyListSerialization.data(fromPropertyList: finalCompact, format: .binary, options: 0) {
            guard mayPublishLoad(attemptID: attemptID) else { return false }
            try? ensureCacheDirectoryExists()
            guard mayPublishLoad(attemptID: attemptID) else { return false }
            try? plistData.write(to: cacheURL, options: .atomic)
        }
        guard mayPublishLoad(attemptID: attemptID) else { return false }
        cache = patterns
        return true
    }

    private func buildFromKanjiumSource(attemptID: UUID) async -> Bool {
        guard let remoteKanjiumURL, let loader else { return false }
        var request = URLRequest(url: remoteKanjiumURL)
        request.timeoutInterval = 30

        guard let (bytes, response) = try? await loader.loadBytes(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return false
        }

        var compact: [String: Set<Int>] = [:]
        do {
            for try await line in bytes.lines {
                guard mayPublishLoad(attemptID: attemptID) else { return false }
                Self.extractKanjiumPitchEntries(from: line, into: &compact)
            }
        } catch {
            return false
        }

        let finalCompact: [String: [Int]] = compact.mapValues { Array($0).sorted() }
        let patterns = Self.buildPatterns(from: finalCompact)
        guard mayPublishLoad(attemptID: attemptID), !patterns.isEmpty else { return false }

        if let cacheURL = localCacheURL(fileName: kanjiumCacheFileName),
           let plistData = try? PropertyListSerialization.data(fromPropertyList: finalCompact, format: .binary, options: 0) {
            guard mayPublishLoad(attemptID: attemptID) else { return false }
            try? ensureCacheDirectoryExists()
            guard mayPublishLoad(attemptID: attemptID) else { return false }
            try? plistData.write(to: cacheURL, options: .atomic)
        }
        guard mayPublishLoad(attemptID: attemptID) else { return false }
        cache = patterns
        return true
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

    private func ensureCacheDirectoryExists() throws {
        guard let appSupportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return
        }
        let dir = appSupportDir.appendingPathComponent("WaniKaniCore", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func localCacheURL(fileName: String) -> URL? {
        guard let appSupportDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupportDir
            .appendingPathComponent("WaniKaniCore", isDirectory: true)
            .appendingPathComponent(fileName, isDirectory: false)
    }

    public func patterns(for characters: String, reading: String) async -> [PitchPattern] {
        await loadIfNeeded()
        guard !Task.isCancelled else { return [] }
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
