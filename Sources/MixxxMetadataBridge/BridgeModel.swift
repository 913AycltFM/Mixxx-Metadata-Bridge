import AppKit
import AuthenticationServices
import Combine
import CryptoKit
import Foundation
import Security

struct SpotifyTrack: Equatable {
    let title: String
    let artist: String
    let album: String
    let spotifyURL: URL?
}

@MainActor
final class BridgeModel: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let redirectURI = "mixxxmetadatabridge://spotify-callback"
    @Published var clientID = ""
    @Published var status = "Not connected"
    @Published var isConnecting = false
    @Published var track: SpotifyTrack?

    private var authSession: ASWebAuthenticationSession?
    private var accessToken: String?
    private var refreshTask: Task<Void, Never>?\n    private var expectedState: String?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApp.keyWindow ?? ASPresentationAnchor()
    }

    func connectSpotify() {
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else { status = "Enter a Client ID"; return }

        let verifier = Self.randomString(length: 64)
        let state = Self.randomString(length: 32)\n        expectedState = state\n        let challenge = Data(SHA256.hash(data: Data(verifier.utf8)))
            .base64URLEncodedString()
        var components = URLComponents(string: "https://accounts.spotify.com/authorize")!
        components.queryItems = [
            .init(name: "client_id", value: id),
            .init(name: "response_type", value: "code"),\n            .init(name: "state", value: state),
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
                      let code = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false)?
                        .queryItems?.first(where: { $0.name == "code" })?.value else {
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
            let (data, _) = try await URLSession.shared.data(for: request)
            let token = try JSONDecoder().decode(TokenResponse.self, from: data)
            accessToken = token.access_token
            status = "Connected to Spotify"
            startPolling()
        } catch {
            status = "Token exchange failed: \(error.localizedDescription)"
        }
    }

    private func startPolling() {
        refreshTask?.cancel()
        refreshTask = Task {
            while !Task.isCancelled {
                await fetchCurrentTrack()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private func fetchCurrentTrack() async {
        guard let accessToken,
              let url = URL(string: "https://api.spotify.com/v1/me/player/currently-playing") else { return }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return }
            if http.statusCode == 204 { track = nil; status = "Connected — nothing playing"; return }
            if http.statusCode == 401 { status = "Spotify session expired — reconnect"; refreshTask?.cancel(); return }
            guard http.statusCode == 200 else { status = "Spotify API returned HTTP \(http.statusCode)"; return }
            let payload = try JSONDecoder().decode(CurrentPlayback.self, from: data)
            guard let item = payload.item else { track = nil; return }
            track = SpotifyTrack(
                title: item.name,
                artist: item.artists.map(\.name).joined(separator: ", "),
                album: item.album.name,
                spotifyURL: item.external_urls?["spotify"].flatMap(URL.init(string:))
            )
            status = "Connected — checking every 10 seconds"
        } catch {
            status = "Metadata request failed: \(error.localizedDescription)"
        }
    }

    private static func randomString(length: Int) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return String((0..<length).compactMap { _ in alphabet.randomElement() })
    }
}

private struct TokenResponse: Decodable {
    let access_token: String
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
    struct Album: Decodable { let name: String }
}

private extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
