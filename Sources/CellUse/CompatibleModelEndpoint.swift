import Foundation

public struct CompatibleModelEndpoint: Sendable, Equatable {
    public let baseURL: URL

    public init(_ value: String) throws {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var parts = URLComponents(string: trimmed),
              parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil else {
            throw EndpointError.invalidAddress
        }
        let segments = parts.percentEncodedPath.split(separator: "/").compactMap {
            String($0).removingPercentEncoding
        }
        guard !segments.contains(where: { $0 == "." || $0 == ".." }) else {
            throw EndpointError.invalidAddress
        }

        var path = parts.path
        while path.hasSuffix("/") { path.removeLast() }
        for suffix in ["/chat/completions", "/models"] where path.hasSuffix(suffix) {
            path.removeLast(suffix.count)
            break
        }
        parts.path = path
        guard let baseURL = parts.url else { throw EndpointError.invalidAddress }
        self.baseURL = baseURL
    }

    public var modelsURL: URL { appending("models") }
    public var chatCompletionsURL: URL { appending("chat/completions") }

    private func appending(_ suffix: String) -> URL {
        var parts = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        let path = parts.path.hasSuffix("/") ? String(parts.path.dropLast()) : parts.path
        parts.path = path + "/" + suffix
        return parts.url!
    }

    public enum EndpointError: Error, Equatable {
        case invalidAddress
    }
}
