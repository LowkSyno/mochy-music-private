import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Your live line to the friends server: friend requests, friends' songs and reactions arrive here
/// the moment they happen. It reconnects by itself when the connection drops.
@MainActor
final class Realtime {
    private let config: SupabaseConfig
    private let topic: String
    private var token: String
    private let onMessage: @MainActor (J) -> Void
    private var task: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var ref = 0
    private var retryDelay: Double = 2
    private var closed = false
    /// false for a listen together room, which only passes messages between phones
    private let watchesTables: Bool

    init(config: SupabaseConfig, channel: String, token: String, watchesTables: Bool = true, onMessage: @escaping @MainActor (J) -> Void) {
        self.config = config
        self.topic = "realtime:\(channel)"
        self.token = token
        self.watchesTables = watchesTables
        self.onMessage = onMessage
    }

    /// sends a message to everyone else on this channel
    func send(event: String, payload: [String: Any]) {
        push(topic: topic, event: "broadcast", payload: ["type": "broadcast", "event": event, "payload": payload])
    }

    var isConnected: Bool { task?.state == .running }

    func connect() {
        closed = false
        stopTasks()
        guard var parts = URLComponents(url: config.url.appendingPathComponent("realtime/v1/websocket"), resolvingAgainstBaseURL: false) else { return }
        parts.scheme = config.url.scheme == "http" ? "ws" : "wss"
        parts.queryItems = [URLQueryItem(name: "apikey", value: config.key), URLQueryItem(name: "vsn", value: "1.0.0")]
        guard let url = parts.url else { return }
        let socket = URLSession.shared.webSocketTask(with: url)
        task = socket
        socket.resume()
        join()
        receiveTask = Task { [weak self] in
            await self?.receive(on: socket)
        }
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 25_000_000_000)
                guard !Task.isCancelled else { return }
                self?.push(topic: "phoenix", event: "heartbeat", payload: [:])
            }
        }
    }

    func close() {
        closed = true
        stopTasks()
    }

    func update(token: String) {
        self.token = token
        push(topic: topic, event: "access_token", payload: ["access_token": token])
    }

    private func stopTasks() {
        receiveTask?.cancel()
        heartbeatTask?.cancel()
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    private func join() {
        let tables: [[String: Any]] = watchesTables ? [
            ["event": "*", "schema": "public", "table": "friendships"],
            ["event": "*", "schema": "public", "table": "presence"],
        ] : []
        let payload: [String: Any] = [
            "config": [
                "broadcast": ["self": false, "ack": false],
                "presence": ["key": ""],
                "postgres_changes": tables,
                "private": false,
            ] as [String: Any],
            "access_token": token,
        ]
        push(topic: topic, event: "phx_join", payload: payload, isJoin: true)
    }

    private func push(topic: String, event: String, payload: [String: Any], isJoin: Bool = false) {
        guard let task else { return }
        ref += 1
        var message: [String: Any] = ["topic": topic, "event": event, "payload": payload, "ref": String(ref)]
        if isJoin { message["join_ref"] = String(ref) }
        guard let data = try? JSONSerialization.data(withJSONObject: message),
              let text = String(data: data, encoding: .utf8) else { return }
        task.send(.string(text)) { _ in }
    }

    private func receive(on socket: URLSessionWebSocketTask) async {
        while !Task.isCancelled {
            do {
                let message = try await socket.receive()
                var data = Data()
                switch message {
                case .string(let text): data = Data(text.utf8)
                case .data(let raw): data = raw
                @unknown default: continue
                }
                retryDelay = 2
                let json = J(data: data)
                if json["event"].string == "phx_reply", json["payload"]["status"].string == "error" {
                    AppLog.note("live join refused: \(json["payload"]["response"]["reason"].string ?? "")")
                }
                onMessage(json)
            } catch {
                guard !Task.isCancelled, !closed, socket === task else { return }
                AppLog.note("live connection dropped: \(error.localizedDescription)")
                retryLater()
                return
            }
        }
    }

    private func retryLater() {
        let delay = retryDelay
        retryDelay = min(retryDelay * 2, 60)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !self.closed else { return }
            self.connect()
        }
    }
}
