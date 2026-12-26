# Roadmap

## Milestone 0 — Repository foundation
- [x] Establish product scope and technical constraints.
- [x] Document the Spotify-to-local-metadata architecture.
- [ ] Add the native macOS app project.
- [ ] Add automated build and static validation.

## Milestone 1 — Spotify metadata
- [ ] Implement Authorization Code with PKCE.
- [ ] Store tokens in macOS Keychain.
- [ ] Poll currently-playing metadata with rate-limit-aware scheduling.
- [ ] Normalize track changes and playback state.
- [ ] Add reconnect, expired-token, and no-active-playback states.

## Milestone 2 — Local bridge
- [ ] Serve a versioned JSON endpoint on loopback.
- [ ] Add health and status endpoints.
- [ ] Add configurable port and graceful shutdown.
- [ ] Add schema documentation and sample payloads.

## Milestone 3 — Mixxx integration
- [ ] Confirm supported integration points against current Mixxx releases.
- [ ] Build a controller-side consumer for the local metadata feed where the Mixxx scripting environment supports it.
- [ ] Test with Spotify audio routed into a Mixxx auxiliary input.
- [ ] Ensure metadata is only published while the Spotify source is actually on-air, if source-state detection is available.
- [ ] Document any Mixxx limitations clearly.

## Milestone 4 — Packaging and release
- [ ] Native macOS UI and menu-bar status.
- [ ] Signed/notarized distribution workflow.
- [ ] Unit and integration tests.
- [ ] Versioned releases and user documentation.

## Non-goals
- Playing Spotify audio inside this app.
- Replacing Mixxx as the mixer or broadcast encoder.
- Bypassing Spotify playback restrictions.
- Claiming direct deck metadata mutation through unsupported Mixxx APIs.
