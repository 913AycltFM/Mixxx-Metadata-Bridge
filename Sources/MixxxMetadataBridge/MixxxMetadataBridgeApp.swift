import AppKit
import SwiftUI

@main
struct MixxxMetadataBridgeApp: App {
    @StateObject private var model = BridgeModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 520, minHeight: 420)
        }
        .windowResizability(.contentSize)
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: BridgeModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 28, weight: .semibold))
                VStack(alignment: .leading) {
                    Text("Mixxx Metadata Bridge").font(.title2.bold())
                    Text("Spotify metadata → local broadcast workflow")
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Spotify Developer Client ID").font(.headline)
                TextField("Enter your Spotify Client ID", text: $model.clientID)
                    .textFieldStyle(.roundedBorder)
                Text("Register this redirect URI in your Spotify app:")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Text(BridgeModel.redirectURI)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer()
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(BridgeModel.redirectURI, forType: .string)
                    }
                }
            }

            HStack {
                Button("Connect Spotify") { model.connectSpotify() }
                    .disabled(model.clientID.trimmingCharacters(in: .whitespaces).isEmpty || model.isConnecting)
                if model.isConnecting { ProgressView().controlSize(.small) }
                Spacer()
                Text(model.status).font(.caption).foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Local Metadata Feed").font(.headline)
                HStack {
                    Text("http://127.0.0.1:8765/now-playing")
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Spacer()
                    Button("Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString("http://127.0.0.1:8765/now-playing", forType: .string)
                    }
                }
                Text("Health check: http://127.0.0.1:8765/health")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Now Playing").font(.headline)
                if let track = model.track {
                    Text(track.title).font(.title3.bold())
                    Text(track.artist).foregroundStyle(.secondary)
                    if !track.album.isEmpty { Text(track.album).font(.caption).foregroundStyle(.secondary) }
                    if let url = track.spotifyURL {
                        Link("Open in Spotify", destination: url)
                            .font(.caption)
                    }
                } else {
                    Text("No Spotify track is currently available.")
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Text("Mixxx remains responsible for audio mixing and broadcast encoding. This app reads metadata only.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(22)
    }
}
