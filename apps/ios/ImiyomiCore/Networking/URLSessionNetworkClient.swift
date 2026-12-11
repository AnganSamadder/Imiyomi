import Foundation

public final class URLSessionNetworkClient: NetworkClient {
    private let baseURL: URL
    private let session: URLSession
    private let decoder: JSONDecoder
    private let requestPolicy: NetworkRequestPolicy
    private let now: @Sendable () -> Date

    public init(
        baseURL: URL = URL(string: "https://api.wanikani.com/v2")!,
        session: URLSession? = nil,
        requestPolicy: NetworkRequestPolicy = .currentProcess,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        ProductionDependencyConstructionAudit.preconditionProductionMode(
            .urlSessionNetworkClient
        )
        self.baseURL = baseURL
        self.session = session ?? URLSession(configuration: Self.verificationSessionConfiguration())
        self.requestPolicy = requestPolicy
        self.now = now
        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let dateString = try container.decode(String.self)

            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: dateString) {
                return date
            }

            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: dateString) {
                return date
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid date format: \(dateString)"
            )
        }
    }

    static func verificationSessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        return configuration
    }

    public func request<T: Decodable>(_ endpoint: Endpoint) async throws -> T {
        guard var components = URLComponents(url: baseURL.appendingPathComponent(endpoint.path), resolvingAgainstBaseURL: true) else {
            throw NetworkError.invalidURL
        }

        if !endpoint.queryParameters.isEmpty {
            components.queryItems = endpoint.queryParameters.map { URLQueryItem(name: $0.key, value: $0.value) }
        }

        guard let url = components.url else {
            throw NetworkError.invalidURL
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        request.httpShouldHandleCookies = false
        request.httpMethod = endpoint.method.rawValue
        request.httpBody = endpoint.body

        for (key, value) in endpoint.headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        try requestPolicy.validate(request)

        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await session.data(for: request, delegate: VerificationRedirectDelegate())
        } catch {
            if error is CancellationError ||
                (error as? URLError)?.code == .cancelled {
                throw CancellationError()
            }
            throw NetworkError.noConnection
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw NetworkError.unknown(NSError(domain: "NetworkClient", code: -1))
        }
        guard httpResponse.url == url else {
            throw NetworkError.invalidURL
        }

        switch httpResponse.statusCode {
        case 200...299:
            do {
                return try decoder.decode(T.self, from: data)
            } catch {
                throw NetworkError.decodingFailed(error)
            }
        case 401:
            throw NetworkError.unauthorized
        case 429:
            // WaniKani API provides RateLimit-Reset (epoch timestamp) or Retry-After (seconds)
            let retryAfter: Int
            if let resetHeader = httpResponse.value(forHTTPHeaderField: "RateLimit-Reset"),
               let resetTimestamp = Double(resetHeader), resetTimestamp.isFinite,
               let resetDelay = Self.resetDelay(timestamp: resetTimestamp, now: now()) {
                // Never retry before the documented epoch reset boundary.
                retryAfter = resetDelay
            } else if let retryAfterHeader = httpResponse.value(forHTTPHeaderField: "Retry-After"),
                      let retryAfterValue = Int(retryAfterHeader) {
                retryAfter = retryAfterValue
            } else {
                retryAfter = 60 // Default to 60 seconds
            }
            throw NetworkError.rateLimited(retryAfter: retryAfter)
        case 500...599:
            throw NetworkError.serverError(statusCode: httpResponse.statusCode)
        default:
            throw NetworkError.unknown(NSError(domain: "NetworkClient", code: httpResponse.statusCode))
        }
    }

    private static func resetDelay(timestamp: Double, now: Date) -> Int? {
        let roundedDelay = ceil(Date(timeIntervalSince1970: timestamp).timeIntervalSince(now))
        guard roundedDelay.isFinite, let delay = Int(exactly: roundedDelay) else { return nil }
        return max(1, delay)
    }
}

final class VerificationRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
