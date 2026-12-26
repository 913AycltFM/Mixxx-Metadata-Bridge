# Mixxx Metadata Bridge

A macOS companion app that reads the currently playing Spotify track and exposes its metadata locally for broadcast workflows that use Mixxx.

> **Important:** Mixxx remains the audio player/mixer and broadcast encoder. This project does not capture, play, or re-encode Spotify audio. Spotify playback must be routed into Mixxx separately if it is part of the live program. The first milestone provides a local metadata feed; direct injection into Mixxx's loaded-deck metadata is not claimed because Mixxx's public controller scripting API exposes track metadata as read-only player properties.

## Project status

Early development — foundation and architecture are being established. Not production-ready.

## Planned features

- macOS native menu-bar/desktop application.
- Spotify OAuth using Authorization Code with PKCE (no client secret embedded in the app).
- Read the signed-in user's current Spotify playback metadata.
- Detect track changes and expose artist, title, album, artwork URL, Spotify URL, and playback state.
- Local read-only JSON endpoint for compatible Mixxx-side scripts and other broadcast tools.
- Optional output adapters for supported streaming-server metadata APIs, configured explicitly by the user.
- Clear connection status, error reporting, and privacy controls.

## Architecture

1. **Spotify source** — OAuth PKCE and the Spotify currently-playing API.
2. **Metadata model** — normalized track metadata with a stable track identity.
3. **Local bridge** — localhost-only HTTP JSON endpoint; no public listener by default.
4. **Mixxx integration** — a separate controller-side integration will be developed and tested against supported Mixxx versions. The bridge will not claim to modify Mixxx deck metadata unless a supported interface is verified.
5. **Broadcast output** — Mixxx remains responsible for audio mixing and encoding.

## Requirements

- macOS 13 or later (initial target).
- Xcode 15 or later / Swift 5.9 or later.
- A Spotify Developer application and its Client ID.
- Spotify desktop or another active Spotify playback session.

## Spotify setup

1. Create an application in the Spotify Developer Dashboard.
2. Add the app's registered redirect URI once the OAuth callback implementation is available.
3. Copy the Spotify Client ID into the app's settings.
4. Sign in and grant only the playback metadata permissions requested by the app.

Do not commit client IDs that belong to private deployments, access tokens, refresh tokens, or client secrets.

## Local metadata endpoint (planned)

The default endpoint is intended to be:

`http://127.0.0.1:8765/now-playing`

It returns JSON and binds only to loopback. The current endpoints are:\n\n- `GET /now-playing` — current track fields (`title`, `artist`, `album`, `spotifyURL`, `artworkURL`), or `{ "playing": false }` when nothing is playing.\n- `GET /health` — `{ "ok": true }`.\n\nThe initial implementation uses port `8765` and does not expose the service to the local network.

## Privacy and safety

- Spotify audio is not downloaded or redistributed by this application.
- OAuth tokens must be stored in the macOS Keychain.
- The local metadata service should bind to `127.0.0.1` by default.
- No credentials or playback history should be logged.
- Spotify attribution and link-back requirements will be followed in the UI.

## Development

The repository is being built in milestones. See [ROADMAP.md](ROADMAP.md) for scope and acceptance criteria.

## License

License selection is pending. Until a license is added, the repository's contents are not granted an open-source license by default.
