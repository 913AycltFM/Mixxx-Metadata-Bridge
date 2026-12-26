import AppKit
import Foundation

/// Reads track metadata exposed by the Spotify macOS desktop app through its
/// AppleScript dictionary. This reads metadata only; it does not access audio.
enum SpotifyDesktopMonitor {
    static func readCurrentTrack() throws -> (track: SpotifyTrack, playerState: String)? {
        let spotifyIsRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.spotify.client"
        }
        guard spotifyIsRunning else { return nil }

        let script = NSAppleScript(source: """
        tell application "Spotify"
            if player state is stopped then
                return "NO_TRACK"
            end if
            set trackName to name of current track
            set trackArtist to artist of current track
            set trackAlbum to album of current track
            set stateName to player state as string
            return trackName & (ASCII character 31) & trackArtist & (ASCII character 31) & trackAlbum & (ASCII character 31) & stateName
        end tell
        """)
        guard let script else {
            throw SpotifyDesktopError.scriptUnavailable
        }

        var errorInfo: NSDictionary?
        let result = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "macOS automation permission was denied"
            throw SpotifyDesktopError.automation(message)
        }

        guard let value = result.stringValue, value != "NO_TRACK" else { return nil }
        let fields = value.components(separatedBy: "\u{1F}")
        guard fields.count == 4,
              !fields[0].isEmpty,
              !fields[1].isEmpty else {
            return nil
        }

        let track = SpotifyTrack(
            title: fields[0],
            artist: fields[1],
            album: fields[2],
            spotifyURL: nil,
            artworkURL: nil
        )
        return (track, fields[3])
    }
}

private enum SpotifyDesktopError: LocalizedError {
    case scriptUnavailable
    case automation(String)

    var errorDescription: String? {
        switch self {
        case .scriptUnavailable:
            return "Could not initialize Spotify desktop metadata detection"
        case .automation(let message):
            return "Spotify desktop access failed: \(message). Allow Mixxx Metadata Bridge to control Spotify in System Settings → Privacy & Security → Automation."
        }
    }
}
