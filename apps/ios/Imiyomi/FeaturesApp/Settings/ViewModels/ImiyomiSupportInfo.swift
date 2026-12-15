import Foundation

/// The signed app bundle supplies the complete allowlist of Imiyomi destinations.
/// Never build a destination or a message from account, session, or diagnostic data.
struct ImiyomiSupportInfo {
    static let installed = ImiyomiSupportInfo(info: Bundle.main.infoDictionary ?? [:])

    let versionDescription: String
    let privacyURL: URL?
    let supportURL: URL?
    let feedbackURL: URL?

    var quickReportURL: URL? {
        guard let supportURL, var components = URLComponents(url: supportURL, resolvingAgainstBaseURL: false)
        else { return nil }
        components.fragment = "report"
        return components.url
    }

    init(info: [String: Any]) {
        let version = Self.number(info["CFBundleShortVersionString"])
        let build = Self.number(info["CFBundleVersion"])
        switch (version, build) {
        case let (version?, build?): versionDescription = "Version \(version) (Build \(build))"
        case let (version?, nil): versionDescription = "Version \(version)"
        case let (nil, build?): versionDescription = "Build \(build)"
        case (nil, nil): versionDescription = "Version unavailable"
        }
        privacyURL = Self.webURL(info["ImiyomiPrivacyURL"])
        supportURL = Self.webURL(info["ImiyomiSupportURL"])
        feedbackURL = Self.emailURL(info["ImiyomiFeedbackEmail"])
    }

    private static func number(_ value: Any?) -> String? {
        guard let text = value as? String,
              text.wholeMatch(of: #/[0-9]{1,10}(\.[0-9]{1,10}){0,2}/#) != nil else { return nil }
        return text
    }

    private static func webURL(_ value: Any?) -> URL? {
        guard let text = value as? String,
              let url = URL(string: text, encodingInvalidCharacters: false),
              let host = url.host, isPublicDomain(host) else { return nil }
        let path = url.path(percentEncoded: true)
        guard text == "https://\(host)\(path)",
              path.wholeMatch(of: #/(/[a-zA-Z0-9._~-]+)*/?/#) != nil,
              !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else { return nil }
        return url
    }

    private static func emailURL(_ value: Any?) -> URL? {
        guard let address = value as? String, address.utf8.count <= 254 else { return nil }
        let parts = address.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].utf8.count <= 64,
              parts[0].wholeMatch(of: #/[a-zA-Z0-9_+-]+(\.[a-zA-Z0-9_+-]+)*/#) != nil,
              isPublicDomain(String(parts[1])) else { return nil }
        return URL(string: "mailto:\(address)", encodingInvalidCharacters: false)
    }

    private static func isPublicDomain(_ host: String) -> Bool {
        guard host.utf8.count <= 253, host.utf8.allSatisfy({ $0 < 128 }) else { return false }
        let labels = host.lowercased().split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count > 1, let tld = labels.last,
              tld.wholeMatch(of: #/[a-z]{2,63}/#) != nil,
              !["example", "invalid", "localhost", "local", "internal", "test"].contains(tld),
              !["example.com", "example.net", "example.org"].contains(labels.suffix(2).joined(separator: "."))
        else { return false }
        return labels.allSatisfy {
            $0.wholeMatch(of: #/[a-z0-9-]{1,63}/#) != nil && !$0.hasPrefix("-") && !$0.hasSuffix("-")
        }
    }
}
