import Foundation
import Network

final class BridgeHTTPServer {
    private let queue = DispatchQueue(label: "com.913aycltfm.mixxx-bridge.http")
    private var listener: NWListener?
    private let lock = NSLock()
    private var currentTrack: SpotifyTrack?

    func start() throws {
        guard listener == nil else { return }
        let port = NWEndpoint.Port(rawValue: 8765)!
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(
            host: .ipv4(IPv4Address("127.0.0.1")!),
            port: port
        )
        let server = try NWListener(using: parameters)
        server.newConnectionHandler = { [weak self] connection in
            self?.handle(connection)
        }
        server.start(queue: queue)
        listener = server
    }

    func update(track: SpotifyTrack?) {
        lock.lock()
        currentTrack = track
        lock.unlock()
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self else { connection.cancel(); return }
            let requestText = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let firstLine = requestText.components(separatedBy: "\r\n").first ?? ""
            let requestParts = firstLine.split(separator: " ")
            let method = requestParts.first.map(String.init) ?? ""
            let path = requestParts.dropFirst().first.map(String.init) ?? "/"
            let body: Data
            let status: String
            if method != "GET" {
                body = Data("{\"error\":\"method not allowed\"}".utf8)
                status = "405 Method Not Allowed"
            } else if path == "/health" {
                body = Data("{\"ok\":true}".utf8)
                status = "200 OK"
            } else if path == "/now-playing" {
                self.lock.lock()
                let snapshot = self.currentTrack
                self.lock.unlock()
                if let snapshot, let encoded = try? JSONEncoder().encode(snapshot) {
                    body = encoded
                } else {
                    body = Data("{\"playing\":false}".utf8)
                }
                status = "200 OK"
            } else {
                body = Data("{\"error\":\"not found\"}".utf8)
                status = "404 Not Found"
            }
            let header = "HTTP/1.1 \(status)\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\nAccess-Control-Allow-Origin: *\r\n\r\n"
            var response = Data(header.utf8)
            response.append(body)
            connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
