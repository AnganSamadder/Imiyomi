import Foundation
import Testing
@testable import WaniKaniCore
@testable import WaniKani

@MainActor
struct SubjectReadingPitchPresentationTests {
    @Test func relatedVocabularyAccessibilityIncludesVisibleReading() {
        let subject = SubjectSnapshot(
            id: 151, object: "vocabulary", characters: "所", slug: "place", level: 3,
            meanings: [MeaningSnapshot(meaning: "Place", primary: true, acceptedAnswer: true)],
            readings: [ReadingSnapshot(reading: "ところ", primary: true, acceptedAnswer: true)]
        )
        #expect(SubjectRelatedCardPresentation.accessibilityLabel(for: subject) == "所, ところ, Place")
    }

    @Test func contour_twoMoraReading_centersDotsOverBothLabels() {
        let layout = PitchAccentContourLayout(moras: ["か", "じ"], cellWidth: 24)
        #expect(layout.width == 48)
        #expect(layout.centerX(at: 0) == 12)
        #expect(layout.centerX(at: 1) == 36)
    }

    @Test func contour_smallKanaSharesOneCellAndLongSoundsKeepTheirOwnCell() {
        #expect(PitchAccentContourLayout.moras(from: "きゃっと") == ["きゃ", "っ", "と"])
        #expect(PitchAccentContourLayout.moras(from: "コーヒー") == ["コ", "ー", "ヒ", "ー"])
    }

    @Test func contour_combinedMoraReservesItsWholeMeasuredLabel() {
        let moras = PitchAccentContourLayout.moras(from: "ちちゅうかい")
        let layout = PitchAccentContourLayout.fitting(
            moras: moras, minimumCellWidth: 24, labelWidths: [12, 31, 12, 12, 12], labelPadding: 6
        )
        #expect(moras == ["ち", "ちゅ", "う", "か", "い"])
        #expect(layout.cellWidth == 37)
        #expect(layout.width == 185)
        #expect(layout.centerX(at: 1) == 55.5)
        #expect(layout.centerX(at: 1) - 15.5 > layout.centerX(at: 0) + 6)
        #expect(layout.centerX(at: 1) + 15.5 < layout.centerX(at: 2) - 6)
    }

    @Test(arguments: [CGFloat(1), CGFloat(2), CGFloat(3)])
    func contour_scaledLabelsKeepTheirNaturalWidthAndCenteredDots(scale: CGFloat) {
        let layout = PitchAccentContourLayout.fitting(
            moras: ["きゃ", "く"], minimumCellWidth: 24 * scale,
            labelWidths: [32 * scale, 16 * scale], labelPadding: 6 * scale
        )
        #expect(layout.cellWidth == 38 * scale)
        #expect(layout.width == 76 * scale)
        #expect(layout.centerX(at: 0) == 19 * scale)
        #expect(layout.centerX(at: 1) == 57 * scale)
    }

    @Test func contour_longReadingRetainsIntrinsicWidthForScrollableFallback() {
        let moras = PitchAccentContourLayout.moras(from: "きゃきゅきょしゃしゅしょちゃちゅちょ")
        let layout = PitchAccentContourLayout.fitting(
            moras: moras, minimumCellWidth: 24,
            labelWidths: Array(repeating: 32, count: moras.count), labelPadding: 6
        )
        #expect(layout.width == 342)
        #expect(layout.cellWidth == 38, "Long readings must not compress the measured label width.")
        #expect(layout.centerX(at: moras.count - 1) + layout.cellWidth / 2 == layout.width)
    }

    @Test func contour_dictionaryAccentPositionPreservesInitialRiseAndDownstep() {
        // CJKI's isolated-word patterns: https://cjki.org/reference/japphonj.htm
        let layout = PitchAccentContourLayout(moras: ["か", "た", "ち"], cellWidth: 24)
        #expect((0..<3).map { layout.isHigh(at: $0, accent: 0) } == [false, true, true])
        #expect((0..<3).map { layout.isHigh(at: $0, accent: 1) } == [true, false, false])
        #expect((0..<3).map { layout.isHigh(at: $0, accent: 2) } == [false, true, false])
        #expect((0..<3).map { layout.isHigh(at: $0, accent: 3) } == [false, true, true])
    }

    @Test func relatedVocabulary_usesAcceptedReadingAboveTheWord() {
        let subject = SubjectSnapshot(
            id: 1, object: "vocabulary", characters: "身振り", slug: "body-language", level: 1,
            meanings: [], readings: [
                ReadingSnapshot(reading: "rejected", primary: true, acceptedAnswer: false),
                ReadingSnapshot(reading: "みぶり", primary: false, acceptedAnswer: true)
            ]
        )
        #expect(SubjectRelatedCardPresentation.vocabularyReading(for: subject) == "みぶり")
    }

    @Test(arguments: ["radical", "kanji", "kana_vocabulary"])
    func relatedNonVocabulary_doesNotAddAReadingAnnotation(object: String) {
        let subject = SubjectSnapshot(
            id: 1, object: object, characters: "身", slug: "body", level: 1,
            meanings: [], readings: [ReadingSnapshot(reading: "み", primary: true, acceptedAnswer: true)]
        )
        #expect(SubjectRelatedCardPresentation.vocabularyReading(for: subject) == nil)
    }

    @Test func relatedVocabulary_missingOrDuplicateReadingIsNotInvented() {
        for readings in [[], [ReadingSnapshot(reading: "", primary: true, acceptedAnswer: true)],
                         [ReadingSnapshot(reading: "かな", primary: true, acceptedAnswer: true)]] {
            let subject = SubjectSnapshot(
                id: 1, object: "vocabulary", characters: "かな", slug: "kana", level: 1,
                meanings: [], readings: readings
            )
            #expect(SubjectRelatedCardPresentation.vocabularyReading(for: subject) == nil)
        }
    }

    @Test func accents_missingEnrichment_doesNotInventPitch() {
        for reading in ["ぶ", "おく", "None"] {
            #expect(
                SubjectReadingPitchPresentation.accents(
                    for: reading, primaryReading: reading, patterns: []
                ) == [],
                "Reading: \(reading)"
            )
        }
    }

    @Test func accents_secondaryReading_doesNotReusePrimaryReadingPitch() {
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "や", primaryReading: "ぶ",
                patterns: [PitchPattern(pattern: "0", moraCount: 1)]
            ) == []
        )
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "ぶ", primaryReading: nil,
                patterns: [PitchPattern(pattern: "0", moraCount: 1)]
            ) == []
        )
    }

    @Test func accents_kanaEquivalentReading_preservesSuppliedPattern() {
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "キャット", primaryReading: "きゃっと",
                patterns: [PitchPattern(pattern: "1, 0, 3, 1", moraCount: 3)]
            ) == [1, 0, 3]
        )
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "ブ", primaryReading: "ぶ",
                patterns: [PitchPattern(pattern: "0", moraCount: 1)]
            ) == [0]
        )
    }

    @Test func accents_placeholderOrNonKanaReading_neverShowsContour() {
        for reading in ["None", "", "   ", "ぶA", "部", "ぶ・ぶ"] {
            #expect(
                SubjectReadingPitchPresentation.accents(
                    for: reading, primaryReading: reading,
                    patterns: [PitchPattern(pattern: "0", moraCount: max(reading.count, 1))]
                ) == [],
                "Reading: \(reading)"
            )
        }
    }

    @Test func accents_invalidPatternData_filtersWithoutSubstitution() {
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "おく", primaryReading: "おく",
                patterns: [
                    PitchPattern(pattern: "1", moraCount: 3),
                    PitchPattern(pattern: "-1, 3, invalid", moraCount: 2)
                ]
            ) == []
        )
        #expect(
            SubjectReadingPitchPresentation.accents(
                for: "おく", primaryReading: "おく",
                patterns: [PitchPattern(pattern: "-1, 2, invalid, 0, 3, 2", moraCount: 2)]
            ) == [2, 0]
        )
    }
    @Test func jpdict_zeroMetadataPlaceholderPreservesOtherReadings() {
        // Upstream words.ljson uses 0 for empty reading metadata, alongside objects.
        let line = #"{"k":["馬酔木"],"r":["あせび","あしび","あせぼ","あせぶ","アセビ"],"rm":[{"a":0},{"a":0},{"a":0},0,{"app":0,"a":0}]}"#
        var compact: [String: Set<Int>] = [:]
        PitchAccentProvider.extractJPDictPitchEntries(from: line, into: &compact)
        #expect(compact["馬酔木:あせび"] == [0])
        #expect(compact["馬酔木:あしび"] == [0])
        #expect(compact["馬酔木:あせぶ"] == nil)
    }

    @Test func jpdict_arrayAccentValuesRetainOnlySuppliedPositions() {
        let line = #"{"k":["明白"],"r":["あからさま"],"rm":[{"a":[{"i":0},{"i":3}]}]}"#
        var compact: [String: Set<Int>] = [:]
        PitchAccentProvider.extractJPDictPitchEntries(from: line, into: &compact)
        #expect(compact["明白:あからさま"] == [0, 3])
    }

    @Test func jpdict_readingApplicabilityDoesNotCrossWordForms() {
        let line = #"{"k":["表記一","表記二"],"r":["かな","かに","かぬ"],"rm":[{"app":1,"a":0},{"app":2,"a":1},{"app":0,"a":2}]}"#
        var compact: [String: Set<Int>] = [:]
        PitchAccentProvider.extractJPDictPitchEntries(from: line, into: &compact)
        #expect(compact["表記一:かな"] == [0])
        #expect(compact["表記二:かな"] == nil)
        #expect(compact["表記二:かに"] == [1])
        #expect(compact["表記一:かに"] == nil)
        #expect(compact["かぬ:かぬ"] == [2])
        #expect(compact["表記一:かぬ"] == nil)
        #expect(compact["表記二:かぬ"] == nil)
    }

    @Test func jpdict_kanaOnlyEntryKeepsExplicitWrittenForm() {
        var compact: [String: Set<Int>] = [:]
        PitchAccentProvider.extractJPDictPitchEntries(
            from: #"{"r":["かな"],"rm":[{"a":0}]}"#, into: &compact
        )
        let cache = PitchAccentProvider.buildPatterns(from: compact.mapValues(Array.init))
        #expect(PitchAccentProvider.cachedPatterns(for: "かな", reading: "カナ", in: cache)
            == [PitchPattern(pattern: "0", moraCount: 2)])
        #expect(PitchAccentProvider.cachedPatterns(for: "カナ", reading: "かな", in: cache)
            == [PitchPattern(pattern: "0", moraCount: 2)])
    }

    @Test func lookup_missingWrittenFormNeverBorrowsHomophonePitch() {
        let cache = [
            "橋:はし": [PitchPattern(pattern: "2", moraCount: 2)],
            "*:はし": [PitchPattern(pattern: "0,1,2", moraCount: 2)]
        ]
        #expect(PitchAccentProvider.cachedPatterns(for: "箸", reading: "はし", in: cache).isEmpty)
        #expect(PitchAccentProvider.cachedPatterns(for: "橋", reading: "ハシ", in: cache)
            == [PitchPattern(pattern: "2", moraCount: 2)])
    }

    @Test func kanjium_tabSeparatedSourceParsesNormalizedReading() {
        var compact: [String: Set<Int>] = [:]
        PitchAccentProvider.extractKanjiumPitchEntries(from: "Ａ\tエー\t1", into: &compact)
        let cache = PitchAccentProvider.buildPatterns(from: compact.mapValues(Array.init))
        // Foundation also expands long-vowel marks during this transform. Test
        // the lookup contract, not the normalizer's private dictionary key.
        for reading in ["エー", "ええ"] {
            #expect(PitchAccentProvider.cachedPatterns(for: "Ａ", reading: reading, in: cache)
                == [PitchPattern(pattern: "1", moraCount: 2)])
        }
    }

    @Test func malformedSourcesCannotProduceAUsableCache() {
        var compact: [String: Set<Int>] = [:]
        for line in ["", "not json", #"{"r":["かな"],"rm":[{"a":"new-format"}]}"#,
                     #"{"r":["かな"],"rm":[1]}"#] {
            PitchAccentProvider.extractJPDictPitchEntries(from: line, into: &compact)
        }
        PitchAccentProvider.extractKanjiumPitchEntries(from: "404: Not Found", into: &compact)
        #expect(compact.isEmpty)
        #expect(PitchAccentProvider.buildPatterns(from: [:]).isEmpty)
        #expect(PitchAccentProvider.buildPatterns(from: ["word:": [0], "bad-key": [0], "かな:かな": [-1, 3]]).isEmpty)
    }

    @Test func preparation_usesOnlyThePinnedCacheAndRestrictsTheDownload() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let legacy = try PropertyListEncoder().encode(["橋:はし": [0]])
        for name in ["jpdict_pitch_cache_v2.plist", "kanjium_pitch_cache_v2.plist"] {
            try legacy.write(to: directory.appendingPathComponent(name))
        }
        let revision = String(repeating: "a", count: 40)
        let probe = PitchLoadProbe()
        let source: @Sendable () async throws -> [String: [PitchPattern]] = {
            try await PitchAccentProvider.loadDictionary(revision: revision, directory: directory) { request in
                await probe.didStart()
                #expect(request.url?.path.contains("/\(revision)/") == true)
                #expect(request.allowsCellularAccess == false)
                #expect(request.allowsExpensiveNetworkAccess == false)
                #expect(request.allowsConstrainedNetworkAccess == false)
                return ["橋:はし": [2]]
            }
        }
        let cold = PitchAccentProvider(sourceLoader: source)
        for _ in 0..<50 {
            #expect(await cold.patterns(for: "橋", reading: "はし").isEmpty)
        }
        #expect(await probe.callCount == 0)
        #expect(await cold.prepare())
        #expect(await cold.prepare())
        #expect(await probe.callCount == 1)
        let cached = PitchAccentProvider(sourceLoader: source)
        #expect(await cached.prepare())
        #expect(await cached.patterns(for: "橋", reading: "はし") == [PitchPattern(pattern: "2", moraCount: 2)])
        #expect(await probe.callCount == 1)
        let unpinned = try await PitchAccentProvider.loadDictionary(revision: "main", directory: directory) { _ in
            Issue.record("A moving revision must never reach transport.")
            return [:]
        }
        #expect(unpinned.isEmpty)
    }

    @Test func preparation_failedDownloadWaitsForExplicitRetry() async {
        let probe = PitchLoadProbe()
        let provider = PitchAccentProvider(sourceLoader: {
            await probe.didStart()
            if await probe.callCount == 1 { throw URLError(.notConnectedToInternet) }
            return ["橋:はし": [PitchPattern(pattern: "2", moraCount: 2)]]
        })
        #expect(await provider.prepare() == false)
        for _ in 0..<50 {
            #expect(await provider.patterns(for: "橋", reading: "はし").isEmpty)
        }
        #expect(await probe.callCount == 1)
        #expect(await provider.prepare())
        #expect(await provider.patterns(for: "橋", reading: "はし") == [PitchPattern(pattern: "2", moraCount: 2)])
        #expect(await probe.callCount == 2)
    }

    @Test func warmup_cancelledReaderDoesNotCancelSharedLoadForCurrentReader() async {
        let source = HeldPitchSource()
        let provider = PitchAccentProvider(sourceLoader: { await source.load() })
        let previousReader = Task { await provider.prepare() }
        await source.waitUntilStarted()
        previousReader.cancel()
        #expect(await previousReader.value == false)

        let currentReader = Task { await provider.prepare() }
        await source.release()
        #expect(await currentReader.value)
        #expect(await provider.patterns(for: "箸", reading: "はし") == [PitchPattern(pattern: "1", moraCount: 2)])
        #expect(await provider.patterns(for: "橋", reading: "はし")
            == [PitchPattern(pattern: "2", moraCount: 2)])
        #expect(await source.callCount == 1)
    }

    @Test func warmup_deadlineCancelsSourceAndRejectsItsLateResult() async {
        let probe = PitchLoadProbe()
        let provider = PitchAccentProvider(sourceLoader: {
            await probe.didStart()
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                await probe.didCancel()
            }
            // Simulate a dependency that returns data even after cancellation.
            return ["橋:はし": [PitchPattern(pattern: "2", moraCount: 2)]]
        }, warmupTimeout: .milliseconds(10))
        #expect(await provider.prepare() == false)
        await provider.waitForCurrentWarmup()
        #expect(await probe.cancellationCount == 1)
        #expect(await provider.patterns(for: "橋", reading: "はし").isEmpty)
        #expect(await probe.callCount == 1, "A lookup must never retry an expired download.")
    }

    @Test func warmup_deadlineReleasesReadersEvenWhenSourceIgnoresCancellation() async {
        let source = NonCooperativePitchSource()
        let provider = PitchAccentProvider(
            sourceLoader: { await source.load() }, warmupTimeout: .milliseconds(10)
        )
        let reader = Task { await provider.prepare() }
        await source.waitUntilStarted()
        #expect(await reader.value == false)
        // A retry cannot start a second download while the expired one drains.
        #expect(await provider.prepare() == false)
        #expect(await provider.patterns(for: "橋", reading: "はし").isEmpty)
        #expect(await source.callCount == 1)
        await source.release()
        await provider.waitForCurrentWarmup()
        #expect(await provider.patterns(for: "橋", reading: "はし").isEmpty)
        #expect(await source.callCount == 1)
        #expect(await provider.prepare() == false)
        #expect(await source.callCount == 2, "An explicit retry may start after cleanup.")
    }
}

private actor NonCooperativePitchSource {
    private(set) var callCount = 0
    private var continuation: CheckedContinuation<Void, Never>?
    private var startContinuation: CheckedContinuation<Void, Never>?

    func load() async -> [String: [PitchPattern]] {
        callCount += 1
        guard callCount == 1 else { return [:] }
        await withCheckedContinuation {
            continuation = $0
            startContinuation?.resume()
            startContinuation = nil
        }
        return ["橋:はし": [PitchPattern(pattern: "2", moraCount: 2)]]
    }

    func release() {
        continuation?.resume()
        continuation = nil
    }

    func waitUntilStarted() async {
        if callCount > 0 { return }
        await withCheckedContinuation { startContinuation = $0 }
    }
}

actor HeldPitchSource {
    private(set) var callCount = 0
    private var releaseContinuation: CheckedContinuation<Void, Never>?
    private var startContinuation: CheckedContinuation<Void, Never>?

    func load() async -> [String: [PitchPattern]] {
        callCount += 1
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume()
                } else {
                    releaseContinuation = continuation
                }
                startContinuation?.resume()
                startContinuation = nil
            }
        } onCancel: {
            Task { await self.release() }
        }
        return [
            "橋:はし": [PitchPattern(pattern: "2", moraCount: 2)],
            "箸:はし": [PitchPattern(pattern: "1", moraCount: 2)]
        ]
    }

    func waitUntilStarted() async {
        if callCount > 0 { return }
        await withCheckedContinuation { startContinuation = $0 }
    }

    func release() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }
}

actor PitchLoadProbe {
    private(set) var callCount = 0
    private(set) var cancellationCount = 0
    func didStart() { callCount += 1 }
    func didCancel() { cancellationCount += 1 }
}
