import Foundation
import Testing
@testable import WaniKaniCore

struct StrokeOrderProviderTests {
    private static let revision = "9b39713b8901dbd8ac7fc69d27935168e3e44553"
    private static let svg = """
        <!--
        Copyright (C) 2009/2010/2011 Ulrich Apel.
        Attribution-Share Alike 3.0
        http://creativecommons.org/licenses/by-sa/3.0/
        -->
        <svg><g id="kvg:StrokePaths_04e00"><path id="kvg:04e00-s1" d="M1,2L3,4"/></g></svg>
        """

    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test func upgradeIgnoresUnversionedSVGAndPreservesOriginalNoticesOffline() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let legacy = directory.appendingPathComponent("kanjivg_04e00.svg")
        try Data(Self.svg.replacingOccurrences(of: "M1,2", with: "M5,6").utf8).write(to: legacy)

        let path = "\(Self.revision)/kanji/04e00.svg"
        let expected = try #require(URL(string: "https://raw.githubusercontent.com/KanjiVG/kanjivg/\(path)"))
        #expect(
            StrokeOrderProvider.sourceURL(for: "一")?.absoluteString
                == "https://github.com/KanjiVG/kanjivg/blob/\(path)"
        )
        let online = StrokeOrderProvider(cacheDirectory: directory) { request in
            #expect(request.url == expected)
            let response = try #require(HTTPURLResponse(
                url: expected, statusCode: 200, httpVersion: nil, headerFields: nil
            ))
            return (Data(Self.svg.utf8), response)
        }
        let downloaded = try await online.strokeOrderSVG(for: "一")
        #expect(downloaded == Self.svg)

        let offline = StrokeOrderProvider(cacheDirectory: directory) { _ in
            Issue.record("A pinned cache hit should not need a request")
            throw URLError(.notConnectedToInternet)
        }
        let cached = try await offline.strokeOrderSVG(for: "一")
        #expect(cached == Self.svg)
    }

    @Test func failedPinnedRequestCannotFallBackToLegacyCacheOrAnotherHost() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data(Self.svg.utf8).write(to: directory.appendingPathComponent("kanjivg_04e00.svg"))
        try await confirmation(expectedCount: 1) { requested in
            let provider = StrokeOrderProvider(cacheDirectory: directory) { _ in
                requested()
                throw URLError(.notConnectedToInternet)
            }
            let result = try await provider.strokeOrderSVG(for: "一")
            #expect(result == nil)
        }
    }

    @Test func rejectsUnexpectedCreditsWrongCharacterAndRedirects() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = directory.appendingPathComponent("kanjivg_\(Self.revision)_04e00.svg")
        for invalid in [
            Self.svg.replacingOccurrences(of: "Ulrich Apel", with: "Another author"),
            Self.svg.replacingOccurrences(of: "Apel.", with: "Apel.\nCopyright (C) 2025 Another author."),
            Self.svg.replacingOccurrences(of: "3.0/", with: "4.0/"),
            Self.svg.replacingOccurrences(of: "04e00", with: "07cf8")
        ] {
            try Data(invalid.utf8).write(to: cache)
            let provider = StrokeOrderProvider(cacheDirectory: directory) { request in
                let url = try #require(request.url)
                let response = try #require(HTTPURLResponse(
                    url: url, statusCode: 200, httpVersion: nil, headerFields: nil
                ))
                return (Data(invalid.utf8), response)
            }
            let result = try await provider.strokeOrderSVG(for: "一")
            #expect(result == nil)
        }

        try FileManager.default.removeItem(at: cache)
        let redirected = StrokeOrderProvider(cacheDirectory: directory) { _ in
            let url = try #require(URL(string: "https://example.invalid/04e00.svg"))
            let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (Data(Self.svg.utf8), response)
        }
        let result = try await redirected.strokeOrderSVG(for: "一")
        #expect(result == nil)
        #expect(FileManager.default.fileExists(atPath: cache.path) == false)
    }
}
