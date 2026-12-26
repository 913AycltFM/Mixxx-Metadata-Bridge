import Foundation
import Security

enum StreamingServerType: String, CaseIterable, Identifiable {
    case icecast = "Icecast"
    case shoutcast = "SHOUTcast DNAS 2"

    var id: String { rawValue }
}

struct StreamingServerSettings {
    var type: StreamingServerType
    var host: String
    var port: String
    var mountOrStreamID: String
    var username: String
    var usesTLS: Bool
    var enabled: Bool

    var validPort: Int? {
        guard let value = Int(port), (1...65535).contains(value) else { return nil }
        return value
    }

    var baseURL: URL? {
        let cleanHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanHost.isEmpty, let validPort else { return nil }
        var components = URLComponents()
        components.scheme = usesTLS ? "https" : "http"
        components.host = cleanHost
        components.port = validPort
        return components.url
    }
}

enum StreamingMetadataError: LocalizedError {
    case invalidSettings
    case missingPassword
    case rejected(Int, String)
    case unexpectedResponse

    var errorDescription: String? {
        switch self {
        case .invalidSettings:
            return "Enter a valid server hostname, port, and mount point or stream ID."
        case .missingPassword:
            return "Enter the streaming server password."
        case .rejected(let code, let detail):
            return "Server returned HTTP \(code). \(detail)"
        case .unexpectedResponse:
            return "The server returned an unexpected response."
        }
    }
}

enum StreamingMetadataClient {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    static func update(settings: StreamingServerSettings, password: String, track: SpotifyTrack) async throws {
        let request = try makeRequest(settings: settings, password: password, track: track)
        try await perform(request)
    }

    static func test(settings: StreamingServerSettings, password: String) async throws {
        guard let baseURL = settings.baseURL,
              !settings.mountOrStreamID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              settings.validPort != nil else { throw StreamingMetadataError.invalidSettings }
        guard !password.isEmpty else { throw StreamingMetadataError.missingPassword }

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        switch settings.type {
        case .icecast:
            components.path = "/admin/listclients"
            components.queryItems = [
                URLQueryItem(name: "mount", value: settings.mountOrStreamID.hasPrefix("/") ? settings.mountOrStreamID : "/" + settings.mountOrStreamID)
            ]
        case .shoutcast:
            components.path = "/admin.cgi"
            components.queryItems = [
                URLQueryItem(name: "sid", value: settings.mountOrStreamID),
                URLQueryItem(name: "mode", value: "viewxml"),
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "pass", value: password)
            ]
        }
        guard let url = components.url else { throw StreamingMetadataError.invalidSettings }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("MixxxMetadataBridge/0.1", forHTTPHeaderField: "User-Agent")
        if settings.type == .icecast {
            let credentials = "\(settings.username.isEmpty ? "admin" : settings.username):\(password)"
            request.setValue("Basic \(Data(credentials.utf8).base64EncodedString())", forHTTPHeaderField: "Authorization")
        }
        try await perform(request)
    }

    private static func makeRequest(
        settings: StreamingServerSettings,
        password: String,
        track: SpotifyTrack
    ) throws -> URLRequest {
        guard let baseURL = settings.baseURL,
              !settings.mountOrStreamID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              settings.validPort != nil else { throw StreamingMetadataError.invalidSettings }
        guard !password.isEmpty else { throw StreamingMetadataError.missingPassword }

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        let song = "\(track.artist) - \(track.title)"
        switch settings.type {
        case .icecast:
            components.path = "/admin/metadata"
            components.queryItems = [
                URLQueryItem(name: "mount", value: settings.mountOrStreamID.hasPrefix("/") ? settings.mountOrStreamID : "/" + settings.mountOrStreamID),
                URLQueryItem(name: "mode", value: "updinfo"),
                URLQueryItem(name: "song", value: song),
                URLQueryItem(name: "charset", value: "UTF-8")
            ]
        case .shoutcast:
            components.path = "/admin.cgi"
            components.queryItems = [
                URLQueryItem(name: "sid", value: settings.mountOrStreamID),
                URLQueryItem(name: "mode", value: "updinfo"),
                URLQueryItem(name: "song", value: song),
                URLQueryItem(name: "pass", value: password)
            ]
        }
        guard let url = components.url else { throw StreamingMetadataError.invalidSettings }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("MixxxMetadataBridge/0.1", forHTTPHeaderField: "User-Agent")
        if settings.type == .icecast {
            let credentials = "\(settings.username.isEmpty ? "admin" : settings.username):\(password)"
            request.setValue("Basic \(Data(credentials.utf8).base64EncodedString())", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private static func perform(_ request: URLRequest) async throws {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw StreamingMetadataError.unexpectedResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data.prefix(240), encoding: .utf8)?
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw StreamingMetadataError.rejected(http.statusCode, detail)
        }
        if let text = String(data: data.prefix(500), encoding: .utf8)?.lowercased(),
           text.contains("authentication failed") || text.contains("incorrect password") ||
           text.contains("invalid password") || text.contains("access denied") {
            throw StreamingMetadataError.rejected(http.statusCode, "The server did not accept the credentials.")
        }
    }
}

enum StreamingPasswordStore {
    private static let service = "com.913aycltfm.MixxxMetadataBridge"
    private static let account = "streaming-server-password"

    static func save(_ password: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        guard !password.isEmpty else { return true }
        var item = query
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func read() -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }
}
