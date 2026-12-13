// Stroke diagrams use KanjiVG © 2009–2026 Ulrich Apel, https://kanjivg.tagaini.net/
// Original and adapted diagrams licensed under https://creativecommons.org/licenses/by-sa/3.0/
import Foundation

/// Fetches and caches KanjiVG stroke order SVGs for individual characters.
/// Returns nil gracefully for characters without a KanjiVG entry.
public actor StrokeOrderProvider {
    public static let sourceRevision = "9b39713b8901dbd8ac7fc69d27935168e3e44553"

    private let cacheDirectory: URL
    private let loadData: @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public init(
        session: URLSession? = nil,
        requestPolicy: NetworkRequestPolicy = .currentProcess
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.strokeOrderProvider)
        cacheDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        let loader = PolicyEnforcedURLLoader(session: session, requestPolicy: requestPolicy)
        loadData = { try await loader.loadData(for: $0) }
    }

    init(
        cacheDirectory: URL,
        loadData: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(.strokeOrderProvider)
        self.cacheDirectory = cacheDirectory
        self.loadData = loadData
    }

    public static func sourceURL(for character: Character) -> URL? {
        guard let hex = kanjiVGHex(for: character) else { return nil }
        return URL(string: "https://github.com/KanjiVG/kanjivg/blob/\(sourceRevision)/kanji/\(hex).svg")
    }

    public func strokeOrderSVG(for character: Character) async throws -> String? {
        guard let hex = Self.kanjiVGHex(for: character),
              let url = URL(
                  string: "https://raw.githubusercontent.com/KanjiVG/kanjivg/\(Self.sourceRevision)/kanji/\(hex).svg"
              )
        else { return nil }

        // Older unversioned entries could come from any of three different sources.
        let cacheURL = cacheDirectory.appendingPathComponent("kanjivg_\(Self.sourceRevision)_\(hex).svg")
        if let data = try? Data(contentsOf: cacheURL), let svg = validatedSVG(data, hex: hex) {
            return svg
        }

        let request = URLRequest(url: url, timeoutInterval: 10)
        guard let (data, response) = try? await loadData(request),
              response.url == url,
              (response as? HTTPURLResponse)?.statusCode == 200,
              let svg = validatedSVG(data, hex: hex) else { return nil }

        // Keep the entire source, including this diagram's copyright and license notice.
        try? data.write(to: cacheURL, options: .atomic)
        return svg
    }

    private static func kanjiVGHex(for character: Character) -> String? {
        guard let scalar = character.unicodeScalars.first else { return nil }
        return String(format: "%05x", scalar.value)
    }

    private func validatedSVG(_ data: Data, hex: String) -> String? {
        guard let svg = String(data: data, encoding: .utf8),
              let start = svg.range(of: "<!--"),
              let end = svg[start.upperBound...].range(of: "-->"),
              svg.contains("id=\"kvg:StrokePaths_\(hex)\""),
              svg.contains("id=\"kvg:\(hex)-s1\""),
              svg.contains("</svg>") else { return nil }

        // Only show diagrams covered by the in-app credit. Years vary by file.
        let header = svg[start.upperBound..<end.lowerBound]
        let copyrights = header.split(separator: "\n").filter { $0.hasPrefix("Copyright") }
        let author = #"^Copyright \(C\) [0-9]{4}([/–-][0-9]{4})* Ulrich Apel\.$"#
        guard copyrights.count == 1,
              copyrights[0].range(of: author, options: .regularExpression) != nil,
              header.contains("Attribution-Share Alike 3.0"),
              header.contains("://creativecommons.org/licenses/by-sa/3.0/") else { return nil }
        return svg
    }
}
