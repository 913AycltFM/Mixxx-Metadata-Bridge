import AppKit
import AuthenticationServices
import Combine
import CryptoKit
import Foundation
import Security

struct SpotifyTrack: Equatable, Codable {
    let title: String
    let artist: String
    let album: String
    let spotifyURL: URL?
    let artworkURL: URL?
}

@MainActor
final class BridgeModel: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let redirectURI = "mixxxmetadatabridge://spotify-callback"
    @Published var clientID = UserDefaults.standard.string(forKey: "spotify-client-id") ?? ""
    @Published var status = "Not connected"
    @Published var sourceStatus = "Checking for Spotify Desktop…"
    @Published var isConnecting = false
    @Published var track: SpotifyTrack?

    @Published var streamingServerType = StreamingServerType(rawValue: UserDefaults.standard.string(forKey: "stream-type") ?? "") ?? .icecast
    @Published var streamingHost = UserDefaults.standard.string(forKey: "stream-host") ?? ""
    @Published var streamingPort = UserDefaults.standard.string(forKey: "stream-port") ?? "8000"
    @Published var streamingMount = UserDefaults.standard.string(forKey: "stream-mount") ?? "/stream"
    @Published var streamingUsername = UserDefaults.standard.string(forKey: "stream-username") ?? "admin"
    @Published var streamingUsesTLS = UserDefaults.standard.bool(forKey: "stream-tls")
    @Published var streamingEnabled = UserDefaults.standard.bool(forKey: "stream-enabled")
    @Published var streamingPassword = StreamingPasswordStore.read()
    @Published var streamingStatus = "Server metadata output is disabled"

    private var lastPushedMetadata: String?
    private var authSession: ASWebAuthenticationSession?
    private var accessToken: String?
    private var refreshToken: String?
    private var tokenExpiry = Date.distantPast
    private var pollingTask: Task<Void, Never>?
    private var expectedState: String?
    private let server = BridgeHTTPServer()

    override init() {
        super.init()
        refreshToken = KeychainStore.read("spotify-refresh-token")
        startPolling()
        do {
            try server.start()
            status = "Local feed ready at http://127.0.0.1:8765/now-playing"
        } catch {
            status = "Local feed could not start: \(error.localizedDescription)"
        }
    }

    private var streamingSettings: StreamingServerSettings {
        StreamingServerSettings(
            type: streamingServerType,
            host: streamingHost,
            port: streamingPort,
            mountOrStreamID: streamingMount,
            username: streamingUsername,
            usesTLS: streamingUsesTLS,
            enabled: streamingEnabled
        )
    }

    func saveStreamingSettings() {
        let defaults = UserDefaults.standard
        defaults.set(streamingServerType.rawValue, forKey: "stream-type")
        defaults.set(streamingHost.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "stream-host")
        defaults.set(streamingPort, forKey: "stream-port")
        defaults.set(streamingMount, forKey: "stream-mount")
        defaults.set(streamingUsername, forKey: "stream-username")
        defaults.set(streamingUsesTLS, forKey: "stream-tls")
        defaults.set(streamingEnabled, forKey: "stream-enabled")
        guard StreamingPasswordStore.save(streamingPassword) else {
            streamingStatus = "Could not save the server password to macOS Keychain"
            return
        }
        streamingStatus = streamingEnabled ? "Server settings saved" : "Server metadata output is disabled"
    }

    func testStreamingConnection() {
        saveStreamingSettings()
        guard streamingEnabled else {
            streamingStatus = "Enable server metadata output before testing"
            return
        }
        streamingStatus = "Testing server connection…"
        let settings = streamingSettings
        let password = streamingPassword
        Task {
            do {
                try await StreamingMetadataClient.test(settings: settings, password: password)
                streamingStatus = "Server connection and authentication test succeeded"
            } catch {
                streamingStatus = "Server test failed: \(error.localizedDescription)"
            }
        }
    }

    private func pushMetadataIfNeeded(_ track: SpotifyTrack) {
        guard streamingEnabled else { return }
        let identity = "\(track.artist)|\(track.title)"
        guard identity != lastPushedMetadata else { return }
        saveStreamingSettings()
        let settings = streamingSettings
        let password = streamingPassword
        lastPushedMetadata = identity
        Task {
            do {
                try await StreamingMetadataClient.update(settings: settings, password: password, track: track)
                streamingStatus = "Metadata sent to \(settings.type.rawValue)"
            } catch {
                streamingStatus = "Metadata update failed: \(error.localizedDescription)"
                lastPushedMetadata = nil
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? ASPresentationAnchor()
    }

    func connectSpotify() {
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { status = "Enter a Client ID"; return }
        UserDefaults.standard.set(id, forKey: "spotify-client-id")

        let verifier = Self.randomString(length: 64)
        let state = Self.randomString(length: 32)
        expectedState = state
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncodedString()
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            .init(name: "client_id", value: id),
            .init(name: "response_type", value: "code"),
            .init(name: "state", value: state),
            .init(name: "redirect_uri", value: Self.redirectURI),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "code_challenge", value: challenge),
            .init(name: "scope", value: "user-read-currently-playing user-read-playback-state")
        ]
        guard let url = components.url else { status = "Could not create sign-in URL"; return }

        isConnecting = true
        status = "Waiting for Spotify sign-in…"
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "mixxxmetadatabridge") { [weak self] callbackURL, error in
            Task { @MainActor in
                guard let self else { return }
                self.isConnecting = false
                if let error {
                    self.status = "Sign-in cancelled or failed: \(error.localizedDescription)"
                    return
                }
                guard let callbackURL,
                      let items = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?.queryItems,
                      let returnedState = items.first(where: { $0.name == "state" })?.value,
                      returnedState == self.expectedState else {
                    self.status = "Spotify sign-in state check failed"
                    return
                }
                self.expectedState = nil
                if let authError = items.first(where: { $0.name == "error" })?.value {
                    self.status = "Spotify authorization failed: \(authError)"
                    return
                }
                guard let code = items.first(where: { $0.name == "code" })?.value else {
                    self.status = "Spotify did not return an authorization code"
                    return
                }
                await self.exchangeCode(code, verifier: verifier)
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = false
        authSession = session
        session.start()
    }

    private func exchangeCode(_ code: String, verifier: String) async {
        guard let url = URL(string: "https://accounts.spotify.com/api/token") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "grant_type", value: "authorization_code"),
            .init(name: "code", value: code),
            .init(name: "redirect_uri", value: Self.redirectURI),
            .init(name: "code_verifier", value: verifier)
        ]
        request.httpBody = form.percentEncodedQuery?.data(using: .utf8)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            try validate(response)
            let token = try JSONDecoder().decode(TokenResponse.self, from: data)
            save(token)
            status = "Spotify connected"
            startPolling()
        } catch {
            status = "Token exchange failed: \(error.localizedDescription)"
        }
    }

    private func save(_ token: TokenResponse) {
        accessToken = token.access_token
        if let refresh = token.refresh_token {
            refreshToken = refresh
            _ = KeychainStore.save(refresh, for: "spotify-refresh-token")
        }
        tokenExpiry = Date().addingTimeInterval(TimeInterval(token.expires_in ?? 3600))
    }

    private func ensureValidToken() async -> Bool {
        if accessToken != nil, Date() < tokenExpiry.addingTimeInterval(-60) { return true }
        guard let refreshToken,
              let url = URL(string: "https://accounts.spotify.com/api/token") else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "grant_type", value: "refresh_token"),
            .init(name: "refresh_token", value: refreshToken)
        ]
        request.httpBody = form.percentEncodedQuery?.data(using: .utf8)
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            try validate(response)
            save(try JSONDecoder().decode(TokenResponse.self, from: data))
            return accessToken != nil
        } catch {
            status = "Spotify token refresh failed — reconnect: \(error.localizedDescription)"
            return false
        }
    }

    private func startPolling() {
        pollingTask?.cancel()
        pollingTask = Task {
            while !Task.isCancelled {
                do {
                    if let desktop = try SpotifyDesktopMonitor.readCurrentTrack() {
                        sourceStatus = "Source: Spotify Desktop"
                        track = desktop.track
                        server.update(track: desktop.track)
                        pushMetadataIfNeeded(desktop.track)
                        status = desktop.playerState == "playing"
                            ? "Spotify Desktop detected — metadata active"
                            : "Spotify Desktop paused — current metadata retained"
                    } else {
                        sourceStatus = "Source: Spotify Web API fallback"
                        await fetchCurrentTrack()
                    }
                } catch {
                    sourceStatus = "Source: Spotify Web API fallback"
                    status = error.localizedDescription
                    await fetchCurrentTrack()
                }
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func fetchCurrentTrack() async {
        guard await ensureValidToken(),
              let accessToken,
              let url = URL(string: "https://api.spotify.com/v1/me/player/currently-playing") else { return }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return }
            if http.statusCode == 204 {
                track = nil
                server.update(track: nil)
                status = "Spotify connected — nothing playing"
                return
            }
            if http.statusCode == 401 {
                self.accessToken = nil
                status = "Spotify authorization expired — reconnect"
                return
            }
            try validate(response)
            let payload = try JSONDecoder().decode(CurrentPlayback.self, from: data)
            guard let item = payload.item else {
                track = nil
                server.update(track: nil)
                return
            }
            let artworkURLString = item.album.images?.first?.url
            let spotifyURLString = item.external_urls?["spotify"]
            let next = SpotifyTrack(
                title: item.name,
                artist: item.artists.map(\.name).joined(separator: ", "),
                album: item.album.name,
                spotifyURL: spotifyURLString.flatMap { URL(string: $0) },
                artworkURL: artworkURLString.flatMap { URL(string: $0) }
            )
            track = next
            server.update(track: next)
            pushMetadataIfNeeded(next)
            status = "Connected — metadata feed active"
        } catch {
            status = "Metadata request failed: \(error.localizedDescription)"
        }
    }

    private func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw BridgeError.httpStatus(code)
        }
    }

    private static func randomString(length: Int) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return String((0..<length).compactMap { _ in alphabet.randomElement() })
    }
}

private enum BridgeError: LocalizedError {
    case httpStatus(Int)
    var errorDescription: String? {
        switch self {
        case .httpStatus(let code): return "HTTP status \(code)"
        }
    }
}

private struct TokenResponse: Decodable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Int?
}

private struct CurrentPlayback: Decodable {
    let item: TrackItem?
    struct TrackItem: Decodable {
        let name: String
        let artists: [Artist]
        let album: Album
        let external_urls: [String: String]?
    }
    struct Artist: Decodable { let name: String }
    struct Album: Decodable {
        let name: String
        let images: [Image]?
    }
    struct Image: Decodable { let url: String }
}

private enum KeychainStore {
    static func save(_ value: String, for account: String) -> Bool {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.913aycltfm.MixxxMetadataBridge",
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(insert as CFDictionary, nil) == errSecSuccess
    }

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.913aycltfm.MixxxMetadataBridge",
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
