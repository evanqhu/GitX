import Foundation

extension AIConfig {
    var validEndpoint: URLComponents? {
        let base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parts = URLComponents(string: base),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, parts.url != nil else { return nil }
        return parts
    }

    mutating func editBaseURL(_ value: String) {
        let previous = validEndpoint
        baseURL = value
        let next = validEndpoint
        // Never send the previous account's key to a different origin on auto-refresh.
        if let previous, previous.scheme?.lowercased() != next?.scheme?.lowercased()
            || previous.host?.lowercased() != next?.host?.lowercased()
            || previous.port != next?.port {
            apiKey = ""
        }
        if previous != next { model = "" }
    }

    mutating func editAPIKey(_ value: String) {
        if apiKey.trimmingCharacters(in: .whitespacesAndNewlines) != value.trimmingCharacters(in: .whitespacesAndNewlines) {
            model = ""
        }
        apiKey = value
    }
}
