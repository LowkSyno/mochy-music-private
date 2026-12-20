import AVFoundation
import CoreImage.CIFilterBuiltins
import SwiftUI

/// Tap to share, Re:Play style: a radar that finds phones nearby, an Android tap with NFC waves, and a QR card.
/// Re:Play is built on Mochy Music by realidkroo (github.com/realidkroo/mochy-music).
struct TapShareSheet: View {
    enum Mode: String, CaseIterable, Identifiable {
        case nearby = "Nearby"
        case android = "Tap Android"
        case qr = "QR code"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .nearby: "dot.radiowaves.left.and.right"
            case .android: "wave.3.right"
            case .qr: "qrcode"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Namespace private var pill
    @State private var mode: Mode = .nearby
    @State private var scanning = false
    private var share: TapShare { TapShare.shared }

    var body: some View {
        ZStack {
            ShareAura()
                .ignoresSafeArea()
            VStack(spacing: 18) {
                header
                modePicker
                ZStack {
                    switch mode {
                    case .nearby: NearbyPane()
                    case .android: AndroidPane()
                    case .qr: QRPane(scan: { scanning = true })
                    }
                }
                .transition(.asymmetric(insertion: .scale(scale: 0.92).combined(with: .opacity), removal: .opacity))
                .frame(maxHeight: .infinity)
            }
            .padding(.top, 18)
            if case .received(let song, let from) = share.phase {
                ReceivedCard(song: song, from: from) { dismiss() }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(2)
            }
            if case .failed(let why) = share.phase {
                VStack {
                    Spacer()
                    Label(why, systemImage: "exclamationmark.circle.fill")
                        .font(.inter(14, .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(.red.opacity(0.75), in: Capsule())
                        .padding(.bottom, 30)
                        .onTapGesture { share.reset() }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: share.phase)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: mode)
        .preferredColorScheme(.dark)
        .onAppear { if mode == .nearby { share.startNearby() } }
        .onDisappear { share.closed() }
        .onChange(of: mode) { _, now in
            Haptics.tick()
            if now == .nearby { share.startNearby() } else { share.stopNearby() }
        }
        .fullScreenCover(isPresented: $scanning) {
            QRScanner { text in
                scanning = false
                share.scanned(text)
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tap to share")
                    .font(.inter(28, .bold))
                    .tracking(-1)
                Text(share.offering.map { "\($0.title) · \($0.artist)" } ?? "Ready to catch a song")
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 36, height: 36)
                    .background(.white.opacity(0.12), in: Circle())
            }
            .buttonStyle(Pressable(scale: 0.9))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
    }

    private var modePicker: some View {
        HStack(spacing: 4) {
            ForEach(Mode.allCases) { item in
                let on = item == mode
                Button { mode = item } label: {
                    Label(item.rawValue, systemImage: item.icon)
                        .font(.inter(13, .semibold))
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(on ? .white : .white.opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background {
                            if on {
                                Capsule().fill(Theme.gradient)
                                    .shadow(color: Theme.accent.opacity(0.5), radius: 10, y: 3)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.white.opacity(0.08), in: Capsule())
        .padding(.horizontal, 22)
    }
}

// MARK: - the background

/// two slow blobs of colour behind the sheet
private struct ShareAura: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            ZStack {
                Color(red: 0.04, green: 0.035, blue: 0.06)
                Circle().fill(Theme.accent.opacity(0.32))
                    .frame(width: 360)
                    .offset(x: CGFloat(cos(t / 4)) * 90, y: CGFloat(sin(t / 5)) * 120 - 200)
                Circle().fill(Color.purple.opacity(0.22))
                    .frame(width: 300)
                    .offset(x: CGFloat(sin(t / 6)) * 110, y: CGFloat(cos(t / 4)) * 90 + 260)
            }
            .blur(radius: 90)
        }
    }
}

// MARK: - nearby

private struct NearbyPane: View {
    private var share: TapShare { TapShare.shared }
    @State private var burstAt: Date?

    var body: some View {
        VStack(spacing: 20) {
            Radar(song: share.offering, peers: share.peers, phase: share.phase, burstAt: burstAt) { name in
                share.send(to: name)
            }
            .frame(height: 340)
            VStack(spacing: 6) {
                Text(title)
                    .font(.inter(20, .bold))
                    .contentTransition(.opacity)
                Text(detail)
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 30)
            .id(title)
            .transition(.opacity)
            Spacer(minLength: 0)
        }
        .onChange(of: share.phase) { _, now in
            if case .sent = now { burstAt = Date() }
        }
    }

    private var title: String {
        switch share.phase {
        case .idle, .looking: return share.offering == nil ? "Waiting for a song" : "Looking for phones…"
        case .found: return share.offering == nil ? "Phone nearby" : "Tap a phone to send"
        case .sending(let name): return "Sending to \(name)…"
        case .sent(let name): return "Sent to \(name) 🎧"
        case .received: return "Got a song!"
        case .failed: return "Hmm"
        }
    }

    private var detail: String {
        share.offering == nil
            ? "Hold your phones close. Your friend opens Tap to share on a song, and it lands here."
            : "Your friend opens Tap to share too (Friends → Catch a song). Works between iPhones and iPads with Re:Play, no internet needed."
    }
}

/// rings pulse out from the middle; phones nearby float round it as bubbles; sending flies the cover to one
private struct Radar: View {
    let song: Song?
    let peers: [String]
    let phase: TapShare.Phase
    let burstAt: Date?
    let tapped: (String) -> Void

    @State private var flight: CGFloat = 0
    @State private var target: String?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let orbit = size * 0.38
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    // the rings
                    ForEach(0..<4, id: \.self) { ring in
                        let p = (t / 2.6 + Double(ring) / 4).truncatingRemainder(dividingBy: 1)
                        Circle()
                            .strokeBorder(Theme.gradient, lineWidth: 2)
                            .frame(width: size * 0.25 + size * 0.75 * p, height: size * 0.25 + size * 0.75 * p)
                            .opacity((1 - p) * 0.7)
                            .position(center)
                    }
                    // a sweeping beam
                    Circle()
                        .trim(from: 0, to: 0.12)
                        .stroke(AngularGradient(colors: [Theme.accent.opacity(0), Theme.accent.opacity(0.55)], center: .center),
                                style: StrokeStyle(lineWidth: orbit, lineCap: .butt))
                        .frame(width: orbit, height: orbit)
                        .rotationEffect(.radians(t * 1.4))
                        .position(center)
                        .blendMode(.plusLighter)
                    // the phones nearby
                    ForEach(Array(peers.enumerated()), id: \.element) { index, name in
                        let angle = t * 0.25 + Double(index) / Double(max(peers.count, 1)) * .pi * 2
                        let spot = CGPoint(x: center.x + CGFloat(cos(angle)) * orbit, y: center.y + CGFloat(sin(angle)) * orbit)
                        PeerBubble(name: name, glowing: target == name)
                            .position(spot)
                            .onTapGesture {
                                guard song != nil else { return }
                                target = name
                                flight = 0
                                withAnimation(.easeIn(duration: 0.55)) { flight = 1 }
                                tapped(name)
                            }
                            .transition(.scale.combined(with: .opacity))
                    }
                    // the middle: the cover being offered, or a phone waiting
                    middle(t: t)
                        .position(center)
                    // the cover flying to the phone it's sent to
                    if let target, let index = peers.firstIndex(of: target), let song, flight > 0, flight < 1 {
                        let angle = t * 0.25 + Double(index) / Double(max(peers.count, 1)) * .pi * 2
                        let end = CGPoint(x: center.x + CGFloat(cos(angle)) * orbit, y: center.y + CGFloat(sin(angle)) * orbit)
                        Artwork(url: song.artworkSmall, corner: 12)
                            .frame(width: 60, height: 60)
                            .scaleEffect(1 - flight * 0.6)
                            .rotationEffect(.degrees(Double(flight) * 200))
                            .position(x: center.x + (end.x - center.x) * flight, y: center.y + (end.y - center.y) * flight)
                    }
                    if let burstAt {
                        Burst(start: burstAt, now: context.date)
                            .position(center)
                    }
                }
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: peers)
    }

    @ViewBuilder
    private func middle(t: Double) -> some View {
        let breathe = 1 + 0.04 * sin(t * 2.4)
        if let song {
            Artwork(url: song.artworkSmall, corner: 22)
                .frame(width: 112, height: 112)
                .shadow(color: Theme.accent.opacity(0.7), radius: 24)
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1))
                .scaleEffect(breathe)
        } else {
            Image(systemName: "iphone.radiowaves.left.and.right")
                .font(.system(size: 46, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 112, height: 112)
                .background(Circle().fill(Theme.gradient).shadow(color: Theme.accent.opacity(0.6), radius: 24))
                .scaleEffect(breathe)
        }
    }
}

private struct PeerBubble: View {
    let name: String
    let glowing: Bool

    var body: some View {
        VStack(spacing: 5) {
            Text(String(name.prefix(1)).uppercased())
                .font(.inter(22, .bold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Circle().fill(LinearGradient(colors: [Theme.accent, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)))
                .overlay(Circle().strokeBorder(.white.opacity(glowing ? 0.9 : 0.3), lineWidth: glowing ? 3 : 1))
                .shadow(color: Theme.accent.opacity(glowing ? 0.9 : 0.4), radius: glowing ? 18 : 8)
            Text(name)
                .font(.inter(12, .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: 90)
        }
    }
}

/// a little firework once the song lands
private struct Burst: View {
    let start: Date
    let now: Date

    var body: some View {
        let p = now.timeIntervalSince(start) / 1.1
        if p < 1 {
            ZStack {
                ForEach(0..<18, id: \.self) { i in
                    let angle = Double(i) / 18 * .pi * 2
                    let reach = 40 + 130 * p
                    Circle()
                        .fill(i % 2 == 0 ? Theme.accent : Color.white)
                        .frame(width: 8 * (1 - p) + 2, height: 8 * (1 - p) + 2)
                        .offset(x: CGFloat(cos(angle) * reach), y: CGFloat(sin(angle) * reach))
                }
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(.white, Theme.accent)
                    .scaleEffect(min(p * 3, 1))
                    .opacity(1 - max(p - 0.7, 0) / 0.3)
            }
        }
    }
}

// MARK: - tap an Android

private struct AndroidPane: View {
    private var share: TapShare { TapShare.shared }

    var body: some View {
        VStack(spacing: 22) {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let cycle = (t / 3).truncatingRemainder(dividingBy: 1)
                // the iPhone slides in, touches, and backs off
                let touch = cycle < 0.45 ? cycle / 0.45 : (cycle < 0.7 ? 1 : 1 - (cycle - 0.7) / 0.3)
                let eased = touch * touch * (3 - 2 * touch)
                ZStack {
                    PhoneShape(label: "Android", tint: .green)
                        .offset(x: 70)
                    // NFC waves while they touch
                    ForEach(0..<3, id: \.self) { i in
                        let p = (t * 1.5 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                        Circle()
                            .trim(from: 0.38, to: 0.62)
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .frame(width: 30 + 70 * p, height: 30 + 70 * p)
                            .opacity(eased > 0.9 ? (1 - p) : 0)
                            .offset(x: 18)
                    }
                    PhoneShape(label: "iPhone", tint: Theme.accent)
                        .rotationEffect(.degrees(-8 + 8 * eased))
                        .offset(x: -110 + 95 * eased, y: -10 * (1 - eased))
                }
                .frame(height: 260)
            }
            VStack(spacing: 6) {
                Text("Tap an Android")
                    .font(.inter(20, .bold))
                Text("On the Android, open Re:Play → the song → Tap to share. Then hold the top of your iPhone against its back.")
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 30)
            Button { share.readAndroid() } label: {
                Label("Start reading", systemImage: "wave.3.right")
                    .font(.inter(16, .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.gradient, in: Capsule())
                    .shadow(color: Theme.accent.opacity(0.5), radius: 14, y: 4)
            }
            .buttonStyle(Pressable(scale: 0.96))
            .padding(.horizontal, 30)
            .disabled(!share.canReadNFC)
            .opacity(share.canReadNFC ? 1 : 0.5)
            if !share.canReadNFC {
                Text("This iPhone can't read NFC here. Use the QR code instead.")
                    .font(.inter(12, .medium))
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer(minLength: 0)
        }
    }
}

private struct PhoneShape: View {
    let label: String
    let tint: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
            .frame(width: 104, height: 200)
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(tint.opacity(0.8), lineWidth: 2))
            .overlay(alignment: .top) {
                Capsule().fill(.black).frame(width: 34, height: 9).padding(.top, 9)
            }
            .overlay {
                Text(label)
                    .font(.inter(13, .bold))
                    .foregroundStyle(tint)
            }
            .shadow(color: tint.opacity(0.35), radius: 16)
    }
}

// MARK: - QR

private struct QRPane: View {
    let scan: () -> Void
    private var share: TapShare { TapShare.shared }
    @State private var shine = false

    var body: some View {
        VStack(spacing: 20) {
            if let song = share.offering, let code = QRPane.code(share.link(for: song)) {
                ZStack {
                    Image(uiImage: code)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .padding(18)
                    Artwork(url: song.artworkSmall, corner: 12)
                        .frame(width: 58, height: 58)
                        .padding(5)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .frame(width: 250, height: 250)
                .background(.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .strokeBorder(Theme.gradient, lineWidth: 4)
                        .padding(-8)
                )
                .shadow(color: Theme.accent.opacity(shine ? 0.7 : 0.3), radius: shine ? 30 : 14)
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { shine = true }
                }
                Text("Any phone's camera opens this song")
                    .font(.inter(14, .medium))
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 90, weight: .light))
                    .foregroundStyle(Theme.gradient)
                    .frame(height: 200)
                Text("Scan a friend's Re:Play code")
                    .font(.inter(16, .semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }
            Button(action: scan) {
                Label("Scan a code", systemImage: "camera.viewfinder")
                    .font(.inter(16, .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(.white.opacity(0.12), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.2)))
            }
            .buttonStyle(Pressable(scale: 0.96))
            .padding(.horizontal, 30)
            Spacer(minLength: 0)
        }
        .padding(.top, 10)
    }

    static func code(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "H"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// the camera, with corner brackets and a line sweeping down
private struct QRScanner: View {
    let found: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            CameraCode(found: found)
                .ignoresSafeArea()
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                let p = (context.date.timeIntervalSinceReferenceDate / 2).truncatingRemainder(dividingBy: 1)
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Theme.gradient, style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [60, 130]))
                    Capsule()
                        .fill(LinearGradient(colors: [.clear, Theme.accent, .clear], startPoint: .leading, endPoint: .trailing))
                        .frame(height: 3)
                        .shadow(color: Theme.accent, radius: 8)
                        .offset(y: CGFloat(p * 240 - 120))
                }
                .frame(width: 260, height: 260)
            }
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 42, height: 42)
                            .background(.black.opacity(0.5), in: Circle())
                    }
                }
                .padding(20)
                Spacer()
                Text("Point at a song's QR code")
                    .font(.inter(15, .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.5), in: Capsule())
                    .padding(.bottom, 40)
            }
        }
        .background(.black)
    }
}

private struct CameraCode: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    func makeUIViewController(context: Context) -> CameraController {
        let controller = CameraController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: CameraController, context: Context) {}

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        let found: (String) -> Void
        private var done = false
        init(found: @escaping (String) -> Void) { self.found = found }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !done, let text = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
            done = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            found(text)
        }
    }

    final class CameraController: UIViewController {
        weak var delegate: AVCaptureMetadataOutputObjectsDelegate?
        private let session = AVCaptureSession()
        private var preview: AVCaptureVideoPreviewLayer?

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            guard let camera = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) else { return }
            session.addInput(input)
            let output = AVCaptureMetadataOutput()
            guard session.canAddOutput(output) else { return }
            session.addOutput(output)
            output.setMetadataObjectsDelegate(delegate, queue: .main)
            output.metadataObjectTypes = [.qr]
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            view.layer.addSublayer(layer)
            preview = layer
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            preview?.frame = view.bounds
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            let session = self.session
            DispatchQueue.global(qos: .userInitiated).async { session.startRunning() }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            let session = self.session
            DispatchQueue.global(qos: .userInitiated).async { session.stopRunning() }
        }
    }
}

// MARK: - a song arrived

private struct ReceivedCard: View {
    let song: Song
    let from: String
    let close: () -> Void
    @State private var landed = false
    private var library: Library { Library.shared }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("FROM \(from.uppercased())")
                    .font(.inter(11, .black))
                    .tracking(1.8)
                    .foregroundStyle(Theme.accent)
                Artwork(url: song.artworkLarge, corner: 26)
                    .frame(width: 220, height: 220)
                    .shadow(color: Theme.accent.opacity(0.7), radius: 34)
                    .rotation3DEffect(.degrees(landed ? 0 : 70), axis: (x: 1, y: 0.3, z: 0))
                    .scaleEffect(landed ? 1 : 0.4)
                    .offset(y: landed ? 0 : -260)
                VStack(spacing: 4) {
                    Text(song.title)
                        .font(.inter(22, .bold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                    Text(song.artist)
                        .font(.inter(15, .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .foregroundStyle(.white)
                .opacity(landed ? 1 : 0)
                HStack(spacing: 10) {
                    Button {
                        Player.shared.play(song)
                        close()
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .font(.inter(16, .bold))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(.white, in: Capsule())
                    }
                    Button {
                        Player.shared.playNext(song)
                        close()
                    } label: {
                        Image(systemName: "text.line.first.and.arrowtriangle.forward")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 52, height: 52)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                    Button { library.toggleLike(song) } label: {
                        Image(systemName: library.isLiked(song) ? "heart.fill" : "heart")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(library.isLiked(song) ? Theme.accent : .white)
                            .frame(width: 52, height: 52)
                            .background(.white.opacity(0.14), in: Circle())
                    }
                }
                .buttonStyle(Pressable(scale: 0.94))
                .padding(.horizontal, 30)
                .opacity(landed ? 1 : 0)
                .offset(y: landed ? 0 : 30)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.62)) { landed = true }
        }
    }
}
