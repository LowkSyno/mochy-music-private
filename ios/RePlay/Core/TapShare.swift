import CoreNFC
import Foundation
import MultipeerConnectivity
import Observation
import UIKit

/// Tap to share on iPhone, three ways in one sheet:
/// - Nearby: two iPhones (or iPads) with the sheet open find each other over Bluetooth and Wi-Fi and the song flies over.
///   Nothing goes through the internet and only Re:Play phones with the sheet open can see each other.
/// - Tap an Android: Re:Play on Android turns into an NFC sticker holding the song's link; the iPhone reads it.
/// - QR: the song's link as a code; any phone's camera opens it, and Re:Play's scanner plays it.
/// Apple doesn't let apps send over NFC, so an iPhone can read from Android but not write to it.
@MainActor
@Observable
final class TapShare: NSObject {
    static let shared = TapShare()

    enum Phase: Equatable {
        case idle
        case looking
        case found(String)
        case sending(String)
        case sent(String)
        case received(Song, from: String)
        case failed(String)
    }

    /// what the sheet shows
    private(set) var phase: Phase = .idle
    /// the song this phone is offering; nil when it's only here to receive
    private(set) var offering: Song?
    /// the phones nearby with the sheet open
    private(set) var peers: [String] = []
    /// opens the sheet from anywhere (the player menu, Friends)
    var presented = false

    @ObservationIgnored private var me: MCPeerID?
    @ObservationIgnored private var session: MCSession?
    @ObservationIgnored private var advertiser: MCNearbyServiceAdvertiser?
    @ObservationIgnored private var browser: MCNearbyServiceBrowser?
    @ObservationIgnored private var found: [String: MCPeerID] = [:]
    @ObservationIgnored private var nfc: NFCNDEFReaderSession?

    private static let service = "replay-share"

    /// the sheet opens: offering a song, or with nil just ready to catch one
    func open(_ song: Song?) {
        offering = song
        phase = .idle
    }

    /// Friends → Catch a song: the sheet opens from the app's root, ready to receive
    func catchSong() {
        open(nil)
        presented = true
    }

    // MARK: - nearby

    var myName: String {
        let name = Social.shared.me?.name ?? ""
        return name.isEmpty ? "Re:Play friend" : String(name.prefix(40))
    }

    func startNearby() {
        stopNearby()
        let id = MCPeerID(displayName: myName)
        let session = MCSession(peer: id, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        let advertiser = MCNearbyServiceAdvertiser(peer: id, discoveryInfo: ["offering": offering == nil ? "0" : "1"], serviceType: Self.service)
        advertiser.delegate = self
        let browser = MCNearbyServiceBrowser(peer: id, serviceType: Self.service)
        browser.delegate = self
        me = id
        self.session = session
        self.advertiser = advertiser
        self.browser = browser
        advertiser.startAdvertisingPeer()
        browser.startBrowsingForPeers()
        phase = .looking
    }

    func stopNearby() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        found = [:]
        peers = []
    }

    /// sends the offered song to one phone nearby
    func send(to name: String) {
        guard offering != nil, let peer = found[name], let session, let browser else { return }
        phase = .sending(name)
        Haptics.tap()
        if session.connectedPeers.contains(peer) {
            deliver(to: peer)
        } else {
            browser.invitePeer(peer, to: session, withContext: nil, timeout: 20)
        }
    }

    private func deliver(to peer: MCPeerID) {
        guard let song = offering, let session else { return }
        let packet = Packet(song: song, from: myName)
        guard let data = try? JSONEncoder().encode(packet) else { return }
        do {
            try session.send(data, toPeers: [peer], with: .reliable)
            phase = .sent(peer.displayName)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            phase = .failed("Couldn't reach \(peer.displayName). Keep both phones close with the sheet open.")
        }
    }

    private struct Packet: Codable {
        var song: Song
        var from: String
    }

    fileprivate func peerFound(_ peer: MCPeerID) {
        found[peer.displayName] = peer
        if !peers.contains(peer.displayName) { peers.append(peer.displayName) }
        if case .looking = phase {
            phase = .found(peer.displayName)
            Haptics.tick()
        }
    }

    fileprivate func peerLost(_ peer: MCPeerID) {
        found[peer.displayName] = nil
        peers.removeAll { $0 == peer.displayName }
        if case .found(let name) = phase, name == peer.displayName {
            phase = peers.first.map { .found($0) } ?? .looking
        }
    }

    fileprivate func connected(_ peer: MCPeerID) {
        if case .sending(let name) = phase, name == peer.displayName { deliver(to: peer) }
    }

    fileprivate func got(_ data: Data) {
        guard let packet = try? JSONDecoder().decode(Packet.self, from: data) else { return }
        land(packet.song, from: packet.from)
    }

    // MARK: - NFC, reading an Android

    var canReadNFC: Bool { NFCNDEFReaderSession.readingAvailable }

    func readAndroid() {
        guard canReadNFC else {
            phase = .failed("This iPhone can't read NFC")
            return
        }
        let reader = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: true)
        reader.alertMessage = "Hold the top of your iPhone against the back of the Android"
        nfc = reader
        reader.begin()
    }

    fileprivate func readLink(_ url: URL?) {
        guard let url, let id = Self.songId(in: url.absoluteString) else {
            phase = .failed("That wasn't a song link")
            return
        }
        Task { await self.fetchAndLand(id, from: "Android") }
    }

    // MARK: - links, QR

    func link(for song: Song) -> String { "https://music.youtube.com/watch?v=\(song.id)" }

    /// the video id in any music.youtube.com, youtube.com or youtu.be link
    nonisolated static func songId(in text: String) -> String? {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        let host = parts.host?.lowercased() ?? ""
        var id: String?
        if host.hasSuffix("youtu.be") {
            id = parts.path.split(separator: "/").first.map(String.init)
        } else if host.contains("youtube.com") {
            id = parts.queryItems?.first { $0.name == "v" }?.value
        } else if parts.scheme == "replay", host == "song" {
            id = parts.path.split(separator: "/").first.map(String.init)
        }
        guard let id, id.count >= 6, id.count <= 20,
              id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
        return id
    }

    /// a scanned or tapped link: looks the song up and shows it
    func scanned(_ text: String) {
        guard let id = Self.songId(in: text) else {
            phase = .failed("That code isn't a song")
            return
        }
        Task { await self.fetchAndLand(id, from: "QR code") }
    }

    private func fetchAndLand(_ id: String, from: String) async {
        phase = .sending("Getting the song…")
        let song = (try? await YouTube.shared.song(id)) ?? nil
        guard let song else {
            phase = .failed("Couldn't load that song")
            return
        }
        land(song, from: from)
    }

    private func land(_ song: Song, from: String) {
        phase = .received(song, from: from)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if !presented {
            offering = nil
            presented = true
        }
    }

    func reset() {
        phase = .looking
        if session == nil { phase = .idle }
    }

    func closed() {
        stopNearby()
        nfc?.invalidate()
        nfc = nil
        phase = .idle
    }
}

// MARK: - the system's callbacks, handed back to the main thread

extension TapShare: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        guard state == .connected else { return }
        Task { @MainActor in self.connected(peerID) }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in self.got(data) }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        Task { @MainActor in
            // only while this phone's sheet is open, which is the only time it's advertising
            invitationHandler(self.session != nil, self.session)
        }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in self.peerFound(peerID) }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in self.peerLost(peerID) }
    }
}

extension TapShare: NFCNDEFReaderSessionDelegate {
    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        let code = (error as? NFCReaderError)?.code
        Task { @MainActor in
            self.nfc = nil
            // closing it yourself, or a read that went through, isn't a problem
            if code != .readerSessionInvalidationErrorUserCanceled, code != .readerSessionInvalidationErrorFirstNDEFTagRead {
                if case .received = self.phase { return }
                self.phase = .failed(code == .readerSessionInvalidationErrorSessionTimeout
                    ? "No Android found. Open Tap to share on it first, then try again"
                    : "NFC stopped. Try again")
            }
        }
    }

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        let url = messages.lazy.flatMap(\.records).compactMap { $0.wellKnownTypeURIPayload() }.first
        Task { @MainActor in self.readLink(url) }
    }
}
