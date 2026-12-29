import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One live connection to Discord, signed in the way Discord's own Social SDK does it. A status lasts as long as the
/// connection, so when Re:Play closes Discord takes it down by itself. It doesn't reconnect on its own; it says once when
/// it closes. Android's DiscordGateway, from Mochy Music by realidkroo.
actor DiscordGateway {
    /// Discord closes with this when the key is no good any more
    static let keyRefused = 4004

    private let token: String
    private let session: URLSession
    private let onClosed: @Sendable (Int) -> Void

    private var socket: URLSessionWebSocketTask?
    private var beat: Task<Void, Never>?
    private var sequence: Int?
    private var answered = true
    private(set) var ready = false
    private(set) var closed = false
    private var waiting: CheckedContinuation<Bool, Never>?

    private let address: URL

    init(token: String, session: URLSession, address: String = "wss://gateway.discord.gg/?v=9&encoding=json",
         onClosed: @escaping @Sendable (Int) -> Void) {
        self.token = token
        self.address = URL(string: address)!
        self.session = session
        self.onClosed = onClosed
    }

    /// opens it and waits for Discord to say it's ready; false if it never does
    func connect() async -> Bool {
        let socket = session.webSocketTask(with: address)
        // the first message lists every server you're in, which can be far over the usual 1 MB
        socket.maximumMessageSize = 64 * 1024 * 1024
        self.socket = socket
        socket.resume()
        Task { await listen(socket) }
        Task {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            if !ready { close(4009) }
        }
        return await withCheckedContinuation { done in
            if ready || closed { done.resume(returning: ready && !closed) } else { waiting = done }
        }
    }

    /// shows an activity (as JSON) on your profile, or nothing at all when it's nil
    func show(_ activity: Data?) async -> Bool {
        guard ready, !closed else { return false }
        let shown = activity.flatMap { try? JSONSerialization.jsonObject(with: $0) }
        return await send(3, ["since": NSNull(), "activities": shown.map { [$0] } ?? [Any](), "status": "online", "afk": false] as [String: Any])
    }

    func close(_ code: Int = 1000) {
        guard !closed else { return }
        closed = true
        beat?.cancel()
        socket?.cancel(with: .normalClosure, reason: nil)
        socket = nil
        waiting?.resume(returning: false)
        waiting = nil
        onClosed(code)
    }

    private func send(_ op: Int, _ data: Any) async -> Bool {
        guard let socket, let frame = try? JSONSerialization.data(withJSONObject: ["op": op, "d": data] as [String: Any]),
              let text = String(data: frame, encoding: .utf8) else { return false }
        do {
            try await socket.send(.string(text))
            return true
        } catch {
            return false
        }
    }

    private func listen(_ socket: URLSessionWebSocketTask) async {
        while !closed {
            do {
                switch try await socket.receive() {
                case .string(let text): await read(Data(text.utf8))
                case .data(let data): await read(data)
                @unknown default: break
                }
            } catch {
                let code = socket.closeCode.rawValue
                close(code > 0 ? code : 4000)
            }
        }
    }

    private func read(_ data: Data) async {
        let message = J(data: data)
        if let number = message["s"].int { sequence = number }
        switch message["op"].int {
        case 10:
            keepAlive(every: message["d"]["heartbeat_interval"].double ?? 41_250)
            await identify()
        case 11: answered = true
        case 1: await sendBeat()
        // Discord wants a fresh connection; whoever holds this one makes it
        case 7, 9: close(4000)
        case 0:
            guard message["t"].string == "READY", !closed else { return }
            ready = true
            waiting?.resume(returning: true)
            waiting = nil
        default: break
        }
    }

    private func identify() async {
        // what the Social SDK sends. Friends' own statuses are left out: Re:Play never reads them, and with many friends
        // online they'd keep the phone busy for nothing
        func bits(_ places: [Int]) -> Int { places.reduce(0) { $0 | 1 << $1 } }
        let able = bits([4, 5, 12, 16]), wants = bits([12, 18, 19, 22, 27, 28, 29])
        _ = await send(2, ["token": "Bearer \(token)", "capabilities": able, "intents": wants,
                           "properties": ["os": "iOS", "browser": "Mochy", "device": "iPhone"]] as [String: Any])
    }

    private func keepAlive(every milliseconds: Double) {
        beat?.cancel()
        beat = Task { [weak self] in
            // Discord asks for a random first beat, so a crowd of reconnecting apps spreads out
            var wait = milliseconds * Double.random(in: 0..<1)
            while true {
                do { try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000)) } catch { return }
                guard let self, await self.beatOnce() else { return }
                wait = milliseconds
            }
        }
    }

    /// false when the last beat got no answer: the connection is dead even if it doesn't know yet
    private func beatOnce() async -> Bool {
        guard !closed else { return false }
        guard answered else {
            close(4009)
            return false
        }
        await sendBeat()
        return true
    }

    private func sendBeat() async {
        answered = false
        _ = await send(1, sequence.map { $0 as Any } ?? NSNull())
    }
}
