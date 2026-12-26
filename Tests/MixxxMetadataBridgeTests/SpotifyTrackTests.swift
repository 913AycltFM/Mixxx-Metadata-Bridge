import XCTest
@testable import MixxxMetadataBridge

final class SpotifyTrackTests: XCTestCase {
    func testTrackEncodesMetadataForLocalFeed() throws {
        let track = SpotifyTrack(
            title: "Example Song",
            artist: "Example Artist",
            album: "Example Album",
            spotifyURL: URL(string: "https://open.spotify.com/track/example"),
            artworkURL: URL(string: "https://example.com/artwork.jpg")
        )

        let data = try JSONEncoder().encode(track)
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(object["title"] as? String, "Example Song")
        XCTAssertEqual(object["artist"] as? String, "Example Artist")
        XCTAssertEqual(object["album"] as? String, "Example Album")
        XCTAssertEqual(object["spotifyURL"] as? String, "https://open.spotify.com/track/example")
        XCTAssertEqual(object["artworkURL"] as? String, "https://example.com/artwork.jpg")
    }
}
