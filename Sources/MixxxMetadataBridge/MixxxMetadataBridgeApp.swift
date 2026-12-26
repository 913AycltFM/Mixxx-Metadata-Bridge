import AppKit
import Sparkle
import SwiftUI

@main
struct MixxxMetadataBridgeApp: App {
    @StateObject private var model = BridgeModel()
    private let updaterController = SPUStandardUpdaterController(
        startingUpdater: true,
        updaterDelegate: nil,
        userDriverDelegate: nil
    )

    var body: some Scene {
        WindowGroup {
            ContentView(updater: updaterController.updater)
                .environmentObject(model)
                .frame(minWidth: 560, minHeight: 700)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    updaterController.checkForUpdates(nil)
                }
            }
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: BridgeModel
    let updater: SPUUpdater

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 28, weight: .semibold))
                VStack(alignment: .leading) {
                    Text("Mixxx Metadata Bridge").font(.title2.bold())
                    Text("Spotify Desktop → metadata → broadcast workflow")
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Spotify Desktop Detection").font(.headline)
                Text("Automatically reads the track playing in the Spotify Mac app. Keep Spotify open; metadata is checked every 3 seconds.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Spotify Web API is available as a fallback when desktop detection is unavailable.")
                    .font(.caption).foregroundStyle(.secondary)
                Text(model.sourceStatus)
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
                Text("Optional Spotify Web API Fallback").font(.headline)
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

            VStack(alignment: .leading, spacing: 10) {
                Text("Streaming Server Metadata").font(.headline)
                Toggle("Send track metadata to my streaming server", isOn: $model.streamingEnabled)
                Picker("Server type", selection: $model.streamingServerType) {
                    ForEach(StreamingServerType.allCases) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
                .pickerStyle(.segmented)
                TextField("Server IP or hostname", text: $model.streamingHost)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    TextField("Port", text: $model.streamingPort)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 100)
                    TextField(model.streamingServerType == .icecast ? "Mount point (e.g. /stream)" : "Stream ID (e.g. 1)", text: $model.streamingMount)
                        .textFieldStyle(.roundedBorder)
                }
                TextField("Username (Icecast; SHOUTcast uses admin)", text: $model.streamingUsername)
                    .textFieldStyle(.roundedBorder)
                    .disabled(model.streamingServerType == .shoutcast)
                SecureField("Server password", text: $model.streamingPassword)
                    .textFieldStyle(.roundedBorder)
                Toggle("Use secure HTTPS connection", isOn: $model.streamingUsesTLS)
                HStack {
                    Button("Save Server Settings") { model.saveStreamingSettings() }
                    Button("Test Connection") { model.testStreamingConnection() }
                        .disabled(!model.streamingEnabled)
                }
                Text(model.streamingStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(model.streamingServerType == .icecast
                     ? "Icecast uses its /admin/metadata endpoint. Your account must have permission to update this mount."
                     : "SHOUTcast DNAS 2 uses /admin.cgi. Enter the stream ID; the admin username is fixed to admin. HTTPS is strongly recommended.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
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

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Software Updates").font(.headline)
                    Text("Check for the latest version without manually reinstalling.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Check for Updates") {
                    updater.checkForUpdates()
                }
                .disabled(!updater.canCheckForUpdates)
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
