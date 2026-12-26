# Mixxx Metadata Bridge

A macOS companion app that reads the currently playing Spotify track and exposes its metadata locally for broadcast workflows that use Mixxx.

> **Important:** Mixxx remains the audio player/mixer and broadcast encoder. This project does not capture, play, or re-encode Spotify audio. Spotify playback must be routed into Mixxx separately if it is part of the live program. The first milestone provides a local metadata feed; direct injection into Mixxx's loaded-deck metadata is not claimed because Mixxx's public controller scripting API exposes track metadata as read-only player properties.

## Project status

Early development — foundation and architecture are being established. Not production-ready.

## Features in development

- macOS native desktop application.
- Spotify OAuth using Authorization Code with PKCE (no client secret embedded in the app).
- Prefer automatic Spotify Desktop Detection on macOS, reading the current track through Spotify's AppleScript metadata interface.
- Fall back to the Spotify Web API when desktop detection is unavailable and the user has connected their Spotify account.
- Poll desktop metadata every three seconds and update downstream metadata when the track changes.
- Local read-only JSON endpoint for compatible Mixxx-side scripts and other broadcast tools.
- Optional metadata-only updates to Icecast and SHOUTcast DNAS 2 servers when Spotify track information changes.
- Server passwords stored in the macOS Keychain.
- Built-in **Check for Updates** button powered by Sparkle, plus a matching application-menu command.
- Background update checks and update installation through Sparkle when signed releases are published.

## Download and install on macOS

The macOS build workflow creates **`Mixxx-Metadata-Bridge.dmg`**. Open the disk image and drag **Mixxx Metadata Bridge.app** onto the **Applications** shortcut in the window. Then launch it from Applications.

Successful builds on `main` upload the DMG as a temporary GitHub Actions artifact. To publish a downloadable GitHub pre-release, push a version tag in the form `v*` (for example, `v0.1.0`). The workflow rebuilds the app for that version, runs tests, creates and verifies the DMG, then attaches `Mixxx-Metadata-Bridge.dmg` to the GitHub Release. Open the repository's **Releases** page to download it. Tag-triggered releases are marked as pre-releases while the project is in early development.

**macOS distribution note:** The current CI package is not yet Developer ID signed or notarized. macOS may show a security warning when opening it. Signing and notarization should be completed before calling the installer production-ready.

## Automatic updates

The app includes the Sparkle updater and checks this HTTPS appcast:

`https://913aycltfm.github.io/Mixxx-Metadata-Bridge/appcast.xml`

Users can select **Check for Updates** inside the app. Sparkle handles checking, downloading, verifying, and installing published updates; users do not need to manually replace the app.

**GitHub installer publishing is automated for version tags, but Sparkle in-app updates are not fully enabled yet.** Production updates must be code-signed and distributed with a Sparkle EdDSA signature. The public key must be embedded as `SUPublicEDKey`, and the matching private key must be kept securely outside the repository and used by the release process. Do not publish unsigned update archives or commit the private signing key. Apple Developer ID signing and notarization are also recommended for smooth macOS distribution.

## Architecture

1. **Spotify source** — Spotify Desktop Detection is preferred; OAuth PKCE and the Spotify currently-playing API provide a fallback.
2. **Metadata model** — normalized track metadata with a stable track identity.
3. **Local bridge** — localhost-only HTTP JSON endpoint; no public listener by default.
4. **Mixxx integration** — a separate controller-side integration will be developed and tested against supported Mixxx versions.
5. **Broadcast output** — Mixxx remains responsible for audio mixing and encoding.

## Requirements

- macOS 13 or later (initial target).
- Xcode 15 or later / Swift 5.9 or later.
- A Spotify Developer application and its Client ID.
- Spotify desktop or another active Spotify playback session.

## Local metadata endpoint

The default endpoint is:

`http://127.0.0.1:8765/now-playing`

It returns JSON and binds only to loopback:

- `GET /now-playing` — current track fields (`title`, `artist`, `album`, `spotifyURL`, `artworkURL`), or `{ "playing": false }` when nothing is playing.
- `GET /health` — `{ "ok": true }`.

## Streaming server metadata output

The optional **Streaming Server Metadata** section can send the current Spotify track title and artist to a configured server. It sends metadata only; it does not connect to an audio source, transmit audio, or change Mixxx's encoding.

Supported protocols:

- **Icecast:** sends an authenticated request to `/admin/metadata` with the configured mount point and `artist - title`. The Icecast account must have permission to update metadata for that mount.
- **SHOUTcast DNAS 2:** sends an update to `/admin.cgi` using the configured stream ID and DNAS admin password. The DNAS administration username is `admin`.

Enter the server hostname, port, mount point or stream ID, and credentials in the app. Use HTTPS whenever the server supports it. SHOUTcast DNAS 2's documented admin update interface accepts the admin password as a request parameter, so HTTPS is especially important; avoid using this feature over an untrusted network without TLS. The **Test Connection** button checks the server's admin endpoint and credentials without changing the current song. Metadata is sent only when the track identity changes. When Spotify stops or no track is available, the app leaves the server's last title unchanged.

Server settings are stored in macOS preferences and the password is stored in the macOS Keychain. The app does not log the password.

## Privacy and safety

- Spotify audio is not downloaded or redistributed by this application.
- OAuth tokens must be stored in the macOS Keychain.
- The local metadata service binds to `127.0.0.1` by default.
- No credentials or playback history should be logged.
- Spotify attribution and link-back requirements will be followed in the UI.

## Development

See [ROADMAP.md](ROADMAP.md) for scope and acceptance criteria.

## License

License selection is pending. Until a license is added, the repository's contents are not granted an open-source license by default.
