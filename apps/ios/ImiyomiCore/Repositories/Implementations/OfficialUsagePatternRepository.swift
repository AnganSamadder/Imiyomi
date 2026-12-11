import Foundation

/// Loads the Patterns of Use content omitted by API v2 from WaniKani's public,
/// credential-free subject page. It never attaches API tokens or browser state.
public actor OfficialUsagePatternRepository: UsagePatternRepositoryProtocol {
    private let loader: PolicyEnforcedURLLoader
    private var cache: [Int: [UsagePattern]] = [:]

    public init(requestPolicy: NetworkRequestPolicy = .currentProcess) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .officialUsagePatternRepository
        )
        loader = PolicyEnforcedURLLoader(
            session: Self.anonymousSession(),
            requestPolicy: requestPolicy
        )
    }

    public init(session: URLSession, requestPolicy: NetworkRequestPolicy = .currentProcess) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .officialUsagePatternRepository
        )
        loader = PolicyEnforcedURLLoader(session: session, requestPolicy: requestPolicy)
    }

    public func fetchUsagePatterns(for subject: SubjectSnapshot) async throws -> [UsagePattern] {
        guard subject.object == "vocabulary" || subject.object == "kana_vocabulary" else {
            return []
        }
        guard let characters = subject.characters, !characters.isEmpty else {
            return []
        }
        if let cached = cache[subject.id] {
            return cached
        }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.wanikani.com"
        components.path = "/vocabulary/\(characters)"
        guard let url = components.url else { throw NetworkError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadRevalidatingCacheData
        request.setValue("text/html", forHTTPHeaderField: "Accept")

        let (data, response) = try await loader.loadData(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw NetworkError.unknown(URLError(.badServerResponse))
        }
        guard httpResponse.statusCode == 200 else {
            throw NetworkError.serverError(statusCode: httpResponse.statusCode)
        }
        guard let html = String(data: data, encoding: .utf8) else {
            throw NetworkError.decodingFailed(URLError(.cannotDecodeContentData))
        }

        let patterns = Self.parsePatterns(html: html)
        cache[subject.id] = patterns
        return patterns
    }

    public static func parsePatterns(html: String) -> [UsagePattern] {
        let namePattern = #"<a[^>]*class=[\"'][^\"']*subject-collocations__pattern-name[^\"']*[\"'][^>]*aria-controls=[\"']([^\"']+)[\"'][^>]*>(.*?)</a>"#
        let names = captures(pattern: namePattern, in: html, groups: 2)

        return names.compactMap { values in
            guard values.count == 2 else { return nil }
            let panelID = values[0]
            let name = visibleText(values[1])
            guard !panelID.isEmpty, !name.isEmpty else { return nil }

            let escapedID = NSRegularExpression.escapedPattern(for: panelID)
            let panelPattern = #"<li[^>]*class=[\"'][^\"']*subject-collocations__pattern-collocation[^\"']*[\"'][^>]*id=[\"']"#
                + escapedID
                + #"[\"'][^>]*>(.*?)</li>"#
            guard let panelHTML = captures(pattern: panelPattern, in: html, groups: 1).first?.first else {
                return UsagePattern(name: name, combinations: [])
            }

            let combinationPattern = #"<div[^>]*class=[\"'][^\"']*context-sentences[^\"']*[\"'][^>]*>\s*<p[^>]*lang=[\"']ja[\"'][^>]*>(.*?)</p>\s*<p[^>]*>(.*?)</p>\s*</div>"#
            let combinations = captures(pattern: combinationPattern, in: panelHTML, groups: 2)
                .compactMap { combination -> UsageCombination? in
                    guard combination.count == 2 else { return nil }
                    let japanese = visibleText(combination[0])
                    let meaning = visibleText(combination[1])
                    guard !japanese.isEmpty, !meaning.isEmpty else { return nil }
                    return UsageCombination(japanese: japanese, meaning: meaning)
                }
            return UsagePattern(name: name, combinations: combinations)
        }
    }

    private static func captures(pattern: String, in text: String, groups: Int) -> [[String]] {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else {
            return []
        }
        let fullRange = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: fullRange).map { match in
            (1...groups).compactMap { groupIndex in
                guard let range = Range(match.range(at: groupIndex), in: text) else { return nil }
                return String(text[range])
            }
        }
    }

    private static func visibleText(_ html: String) -> String {
        let withoutTags = html.replacingOccurrences(
            of: #"<[^>]+>"#,
            with: "",
            options: .regularExpression
        )
        return decodeEntities(withoutTags)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeEntities(_ text: String) -> String {
        var decoded = text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")

        guard let numericRegex = try? NSRegularExpression(pattern: #"&#(x?[0-9A-Fa-f]+);"#) else {
            return decoded
        }
        for match in numericRegex.matches(
            in: decoded,
            range: NSRange(decoded.startIndex..., in: decoded)
        ).reversed() {
            guard let fullRange = Range(match.range(at: 0), in: decoded),
                  let valueRange = Range(match.range(at: 1), in: decoded) else { continue }
            let rawValue = String(decoded[valueRange])
            let isHex = rawValue.lowercased().hasPrefix("x")
            let digits = isHex ? String(rawValue.dropFirst()) : rawValue
            guard let value = UInt32(digits, radix: isHex ? 16 : 10),
                  let scalar = UnicodeScalar(value) else { continue }
            decoded.replaceSubrange(fullRange, with: String(Character(scalar)))
        }
        return decoded
    }

    private nonisolated static func anonymousSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration)
    }
}
