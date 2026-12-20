import AVFoundation
import Combine
import SwiftUI

/// Re:Wrapped: your month (or all time) as a story with your own songs playing under it.
/// Tap right/left to move, hold to pause, swipe down to close.
struct WrappedView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SmoothMode.key) private var smooth = false
    @State private var key: String? = nil   // nil = all time
    @State private var page = 0
    @State private var progress: Double = 0
    @State private var held = false
    @State private var pressStart: Date?
    @State private var muted = false
    @State private var shareBox: ShareBox?
    @State private var making = false
    @State private var soundtrack = WrappedSoundtrack()

    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var monthKeys: [String] { Library.shared.months.keys.sorted(by: >) }
    private var summary: WrappedSummary {
        if let key, let log = Library.shared.months[key] { return WrappedSummary.month(key, log) }
        return WrappedSummary.allTime()
    }

    enum Page: Int, CaseIterable {
        case intro, minutes, variety, topArtist, artists, countdown, hours, vibe, summary

        var seconds: Double {
            switch self {
            case .countdown: return 10
            case .intro, .topArtist: return 7
            default: return 6.5
            }
        }

        var palette: [Color] {
            switch self {
            case .intro: return [WrappedColor.violet, WrappedColor.pink, WrappedColor.blue]
            case .minutes: return [WrappedColor.lime, WrappedColor.teal, WrappedColor.blue]
            case .variety: return [WrappedColor.orange, WrappedColor.pink, WrappedColor.violet]
            case .topArtist: return [WrappedColor.pink, WrappedColor.red, WrappedColor.violet]
            case .artists: return [WrappedColor.blue, WrappedColor.violet, WrappedColor.teal]
            case .countdown: return [WrappedColor.red, WrappedColor.orange, WrappedColor.pink]
            case .hours: return [WrappedColor.navy, WrappedColor.blue, WrappedColor.violet]
            case .vibe: return [WrappedColor.teal, WrappedColor.lime, WrappedColor.violet]
            case .summary: return [WrappedColor.violet, WrappedColor.pink, WrappedColor.orange]
            }
        }
    }

    private var current: Page { Page(rawValue: page) ?? .intro }

    var body: some View {
        let s = summary
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                WrappedAura(colors: current.palette, still: smooth || held)
                    .ignoresSafeArea()
                    .animation(.easeInOut(duration: 0.9), value: page)

                if s.isEmpty {
                    emptyState
                } else {
                    // taps and holds land on this layer; only the last page's buttons sit above it
                    Color.clear
                        .contentShape(Rectangle())
                        .gesture(pressGesture(width: geo.size.width))
                    pageView(s)
                        .id("\(key ?? "all")-\(page)")
                        .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.04)),
                                                removal: .opacity.combined(with: .scale(scale: 0.97))))
                        .allowsHitTesting(current == .summary)
                }

                VStack(spacing: 12) {
                    if !s.isEmpty { bars }
                    topBar(s)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .onReceive(timer) { _ in tick(s) }
        .onAppear { soundtrack.begin(); playMusic(for: s) }
        .onDisappear { soundtrack.end() }
        .onChange(of: page) { _, _ in playMusic(for: s) }
        .onChange(of: key) { _, _ in playMusic(for: s) }
        .onChange(of: muted) { _, quiet in soundtrack.setMuted(quiet) }
        .onChange(of: held) { _, isHeld in soundtrack.setHeld(isHeld) }
        .sheet(item: $shareBox) { box in WrappedShareSheet(image: box.image) }
    }

    // MARK: - moving through it

    private func tick(_ s: WrappedSummary) {
        guard !s.isEmpty, !held, current != .summary else { return }
        progress += 0.05 / current.seconds
        if progress >= 1 { go(1) }
    }

    private func go(_ step: Int) {
        let next = page + step
        if next < 0 { progress = 0; return }
        if next >= Page.allCases.count { dismiss(); return }
        Haptics.tap()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { page = next }
        progress = 0
    }

    private func pick(_ k: String?) {
        withAnimation(.easeInOut(duration: 0.3)) { key = k; page = 0 }
        progress = 0
    }

    /// a quick tap moves, holding pauses, a swipe down closes
    private func pressGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                if pressStart == nil { pressStart = Date() }
                if let start = pressStart, Date().timeIntervalSince(start) > 0.22, !held { held = true }
            }
            .onEnded { value in
                let quick = Date().timeIntervalSince(pressStart ?? Date()) < 0.22
                pressStart = nil
                held = false
                if value.translation.height > 120 { dismiss(); return }
                if quick && abs(value.translation.width) < 30 && abs(value.translation.height) < 30 {
                    go(value.location.x < width / 3 ? -1 : 1)
                } else if value.translation.width < -60 {
                    go(1)
                } else if value.translation.width > 60 {
                    go(-1)
                }
            }
    }

    /// what plays under each page: your number one, the top artist's best song, then your number two
    private func playMusic(for s: WrappedSummary) {
        guard !s.isEmpty else { return }
        let top = s.topSongs.first?.song
        let song: Song?
        switch current {
        case .topArtist, .artists:
            let name = s.topArtists.first?.name.lowercased() ?? ""
            song = s.topSongs.first { $0.song.artist.lowercased().contains(name) }?.song ?? top
        case .hours, .vibe:
            song = s.topSongs.dropFirst().first?.song ?? top
        default:
            song = top
        }
        if let song { soundtrack.play(song) }
    }

    // MARK: - chrome

    private var bars: some View {
        HStack(spacing: 4) {
            ForEach(Page.allCases, id: \.rawValue) { item in
                GeometryReader { geo in
                    Capsule().fill(.white.opacity(0.28))
                        .overlay(alignment: .leading) {
                            Capsule().fill(.white)
                                .frame(width: geo.size.width * fill(for: item))
                        }
                }
                .frame(height: 3)
            }
        }
    }

    private func fill(for item: Page) -> Double {
        if item.rawValue < page { return 1 }
        if item.rawValue > page { return 0 }
        return current == .summary ? 1 : progress
    }

    private func topBar(_ s: WrappedSummary) -> some View {
        HStack(spacing: 10) {
            Menu {
                Button("All time") { pick(nil) }
                ForEach(monthKeys, id: \.self) { k in
                    Button(WrappedSummary.monthName(k)) { pick(k) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text("RE:WRAPPED").font(.inter(12, .heavy)).tracking(1.5)
                    Text("·").opacity(0.6)
                    Text(s.title).font(.inter(12, .bold))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                }
                .padding(.horizontal, 12).frame(height: 32)
                .background(.white.opacity(0.14), in: Capsule())
            }
            Spacer()
            Button { muted.toggle() } label: {
                Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .accessibilityLabel(muted ? "Sound on" : "Sound off")
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.14), in: Circle())
            }
            .accessibilityLabel("Close")
        }
        .foregroundStyle(.white)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "gift.fill").font(.system(size: 54))
            Text("Nothing to wrap yet").font(.inter(26, .heavy)).tracking(-1)
            Text("Play some songs and come back. Your story fills in while you listen.")
                .font(.inter(16, .medium)).multilineTextAlignment(.center).opacity(0.8)
        }
        .foregroundStyle(.white)
        .padding(36)
    }

    // MARK: - pages

    @ViewBuilder
    private func pageView(_ s: WrappedSummary) -> some View {
        switch current {
        case .intro: WrappedIntro(summary: s)
        case .minutes: WrappedMinutes(summary: s)
        case .variety: WrappedVariety(summary: s)
        case .topArtist: WrappedTopArtist(summary: s)
        case .artists: WrappedArtists(summary: s)
        case .countdown: WrappedCountdown(summary: s)
        case .hours: WrappedHours(summary: s)
        case .vibe: WrappedVibe(summary: s)
        case .summary:
            WrappedFinale(summary: s, making: making) { share(s) } replay: {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.86)) { page = 0 }
                progress = 0
            }
        }
    }

    private func share(_ s: WrappedSummary) {
        guard !making else { return }
        making = true
        Task {
            async let artist = WrappedImages.load(s.topArtists.first?.cover)
            async let song = WrappedImages.load(s.topSongs.first.map { $0.song.artworkLarge ?? $0.song.artworkSmall } ?? nil)
            let card = WrappedCard(summary: s, artistImage: await artist, songImage: await song)
            let renderer = ImageRenderer(content: card)
            renderer.scale = 3
            if let image = renderer.uiImage {
                Haptics.success()
                shareBox = ShareBox(image: image)
            }
            making = false
        }
    }
}

// MARK: - the colours and the moving light behind every page

enum WrappedColor {
    static let violet = Color(red: 0.49, green: 0.30, blue: 1.0)
    static let pink = Color(red: 1.0, green: 0.30, blue: 0.62)
    static let blue = Color(red: 0.12, green: 0.55, blue: 1.0)
    static let lime = Color(red: 0.70, green: 1.0, blue: 0.25)
    static let teal = Color(red: 0.0, green: 0.82, blue: 0.70)
    static let orange = Color(red: 1.0, green: 0.55, blue: 0.12)
    static let red = Color(red: 1.0, green: 0.18, blue: 0.28)
    static let navy = Color(red: 0.08, green: 0.10, blue: 0.35)
}

/// three big soft lights drifting around, in the page's colours
struct WrappedAura: View {
    let colors: [Color]
    var still = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { context in
            GeometryReader { geo in
                lights(time: context.date.timeIntervalSinceReferenceDate, size: geo.size)
            }
        }
    }

    private func lights(time: Double, size: CGSize) -> some View {
        let side: CGFloat = size.width * 1.05
        return ZStack {
            ForEach(Array(colors.prefix(3).enumerated()), id: \.offset) { item in
                Circle()
                    .fill(item.element)
                    .frame(width: side, height: side)
                    .position(Self.spot(index: item.offset, time: time, size: size))
                    .opacity(0.85)
            }
        }
        .blur(radius: 70)
        .overlay(Color.black.opacity(0.18))
    }

    /// where light number `index` floats at `time`
    private static func spot(index: Int, time: Double, size: CGSize) -> CGPoint {
        let i = Double(index)
        let speed: Double = 0.23 + i * 0.09
        let sx: Double = sin(time * speed + i * 2.1)
        let cy: Double = cos(time * speed * 0.8 + i * 1.3)
        let x: Double = Double(size.width) * (0.5 + 0.38 * sx)
        let y: Double = Double(size.height) * (0.45 + 0.32 * cy)
        return CGPoint(x: x, y: y)
    }
}

/// a number that rolls up from zero when the page shows
struct CountUp: View {
    let value: Int
    var font: Font = .inter(96, .heavy)
    @State private var shown = 0

    var body: some View {
        Text(shown.formatted())
            .font(font)
            .tracking(-4)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(shown)))
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .task {
                shown = 0
                let steps = 36
                for i in 1...steps {
                    try? await Task.sleep(nanoseconds: 38_000_000)
                    let eased = 1 - pow(1 - Double(i) / Double(steps), 3)
                    withAnimation(.snappy(duration: 0.12)) { shown = Int(Double(value) * eased) }
                }
                shown = value
                Haptics.thud()
            }
    }
}

/// slides a piece in a beat after the page opens
private struct Rise: ViewModifier {
    let delay: Double
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .opacity(on ? 1 : 0)
            .offset(y: on ? 0 : 28)
            .blur(radius: on ? 0 : 6)
            .onAppear {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.82).delay(delay)) { on = true }
            }
    }
}

private extension View {
    func rise(_ delay: Double = 0) -> some View { modifier(Rise(delay: delay)) }
}

private struct PageFrame<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer(minLength: 90)
            content
            Spacer(minLength: 60)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - 1 intro

private struct WrappedIntro: View {
    let summary: WrappedSummary
    @State private var spin = false

    private static func tilt(_ i: Int) -> Double { Double(i - 2) * 11 }
    private static func fan(_ i: Int) -> CGSize {
        let step: CGFloat = CGFloat(i - 2)
        return CGSize(width: step * 46, height: abs(step) * 12)
    }

    var body: some View {
        PageFrame {
            // your top covers fanned out like a hand of cards
            ZStack {
                ForEach(Array(summary.topSongs.prefix(5).enumerated().reversed()), id: \.offset) { i, r in
                    Artwork(url: r.song.artworkLarge ?? r.song.artworkSmall, corner: 18)
                        .frame(width: 150, height: 150)
                        .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
                        .rotationEffect(.degrees(spin ? Self.tilt(i) : 0))
                        .offset(spin ? Self.fan(i) : .zero)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 220)
            .onAppear { withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.15)) { spin = true } }

            Text("Your")
                .font(.inter(30, .bold)).opacity(0.85)
                .rise(0.35)
            Text(summary.title == "All time" ? "story so far" : summary.title)
                .font(.custom("BBHBartle-Regular", size: 62))
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .rise(0.5)
            Text("on Re:Play. Turn it up 🔊")
                .font(.inter(20, .semibold)).opacity(0.85)
                .rise(0.75)
        }
    }
}

// MARK: - 2 minutes

private struct WrappedMinutes: View {
    let summary: WrappedSummary

    private var line: String {
        let hours = summary.minutes / 60
        switch hours {
        case 0..<2: return "Short and sweet. Every minute counted."
        case 2..<10: return "That's \(hours) hours. A whole road trip of music."
        case 10..<50: return "That's \(hours) hours. You basically lived in your headphones."
        case 50..<200: return "\(hours) hours?? Music isn't a hobby for you, it's oxygen."
        default: return "\(hours) hours. Legendary behaviour. The speakers are tired."
        }
    }

    var body: some View {
        PageFrame {
            Text("You listened for").font(.inter(26, .bold)).opacity(0.9).rise(0.1)
            CountUp(value: summary.minutes, font: .inter(110, .heavy)).rise(0.2)
            Text("minutes").font(.custom("BBHBartle-Regular", size: 44)).rise(0.35)
            Text(line).font(.inter(20, .semibold)).opacity(0.9).rise(1.4)
        }
    }
}

// MARK: - 3 variety

private struct WrappedVariety: View {
    let summary: WrappedSummary

    var body: some View {
        PageFrame {
            Text("Your soundtrack had").font(.inter(26, .bold)).opacity(0.9).rise(0.1)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                CountUp(value: summary.uniqueSongs, font: .inter(88, .heavy))
                Text("songs").font(.custom("BBHBartle-Regular", size: 38))
            }
            .rise(0.25)
            Text("played \(summary.totalPlays.formatted()) times in total.")
                .font(.inter(20, .semibold)).opacity(0.9).rise(1.2)
            // a wall of what you played
            let covers = summary.topSongs.map { $0.song.artworkSmall } + summary.topArtists.map(\.cover)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                ForEach(Array(covers.prefix(10).enumerated()), id: \.offset) { i, url in
                    Artwork(url: url, corner: 10)
                        .aspectRatio(1, contentMode: .fit)
                        .rise(1.4 + Double(i) * 0.07)
                }
            }
            .padding(.top, 10)
        }
    }
}

// MARK: - 4 top artist

private struct WrappedTopArtist: View {
    let summary: WrappedSummary
    @State private var pulse = false
    @State private var shown = false

    var body: some View {
        PageFrame {
            if let artist = summary.topArtists.first {
                Text("Your top artist was").font(.inter(26, .bold)).opacity(0.9).rise(0.1)
                ZStack {
                    ForEach(0..<3, id: \.self) { ring in
                        Circle()
                            .stroke(.white.opacity(0.35), lineWidth: 2)
                            .frame(width: 230, height: 230)
                            .scaleEffect(pulse ? 1.25 + Double(ring) * 0.18 : 0.9)
                            .opacity(pulse ? 0 : 0.8)
                            .animation(.easeOut(duration: 2.2).repeatForever(autoreverses: false).delay(Double(ring) * 0.5), value: pulse)
                    }
                    Artwork(url: artist.cover, corner: 0)
                        .frame(width: 230, height: 230)
                        .clipShape(Circle())
                        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)
                        .scaleEffect(shown ? 1 : 0.3)
                        .opacity(shown ? 1 : 0)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 290)
                .onAppear {
                    withAnimation(.spring(response: 0.8, dampingFraction: 0.62).delay(0.5)) { shown = true }
                    Task {
                        try? await Task.sleep(nanoseconds: 700_000_000)
                        pulse = true
                        Haptics.thud()
                    }
                }
                Text(artist.name)
                    .font(.custom("BBHBartle-Regular", size: 52))
                    .lineLimit(2).minimumScaleFactor(0.5)
                    .rise(1.0)
                Text("\(artist.plays.formatted()) plays. Nobody came close.")
                    .font(.inter(20, .semibold)).opacity(0.9).rise(1.3)
            }
        }
    }
}

// MARK: - 5 top artists

private struct WrappedArtists: View {
    let summary: WrappedSummary

    var body: some View {
        PageFrame {
            Text("Your top artists").font(.custom("BBHBartle-Regular", size: 44)).rise(0.1)
            ForEach(Array(summary.topArtists.enumerated()), id: \.element.id) { i, a in
                HStack(spacing: 14) {
                    Text("\(i + 1)").font(.inter(30, .heavy)).frame(width: 34, alignment: .leading)
                    Artwork(url: a.cover, corner: 0).frame(width: 62, height: 62).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name).font(.inter(20, .bold)).lineLimit(1)
                        Text("\(a.plays.formatted()) plays").font(.inter(14, .medium)).opacity(0.75)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .background(.white.opacity(i == 0 ? 0.2 : 0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .rise(0.35 + Double(i) * 0.25)
            }
        }
    }
}

// MARK: - 6 the countdown to your number one

private struct WrappedCountdown: View {
    let summary: WrappedSummary
    @State private var reveal = false
    @State private var spin = 0.0

    var body: some View {
        PageFrame {
            Text("Your top songs").font(.custom("BBHBartle-Regular", size: 44)).rise(0.1)
            // 5 down to 2 first
            let rest = Array(summary.topSongs.dropFirst().enumerated()).reversed()
            ForEach(Array(rest), id: \.element.id) { item in
                let i = item.offset
                let r = item.element
                HStack(spacing: 12) {
                    Text("\(i + 2)").font(.inter(24, .heavy)).frame(width: 28, alignment: .leading)
                    Artwork(url: r.song.artworkSmall, corner: 8).frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.song.title).font(.inter(16, .bold)).lineLimit(1)
                        Text(r.song.artist).font(.inter(13, .medium)).opacity(0.75).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .rise(0.4 + Double(summary.topSongs.count - 2 - i) * 0.45)
            }
            // then the big one
            if let top = summary.topSongs.first {
                HStack(spacing: 16) {
                    Artwork(url: top.song.artworkLarge ?? top.song.artworkSmall, corner: 14)
                        .frame(width: 112, height: 112)
                        .rotation3DEffect(.degrees(spin), axis: (x: 0, y: 1, z: 0))
                        .shadow(color: .black.opacity(0.4), radius: 18, y: 10)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("#1").font(.inter(40, .heavy))
                        Text(top.song.title).font(.inter(22, .heavy)).lineLimit(2)
                        Text("\(top.song.artist) · \(top.plays) plays").font(.inter(14, .medium)).opacity(0.8).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .scaleEffect(reveal ? 1 : 0.6)
                .opacity(reveal ? 1 : 0)
                .padding(.top, 6)
                .onAppear {
                    let wait = 0.5 + Double(max(summary.topSongs.count - 1, 0)) * 0.45 + 0.4
                    Task {
                        try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                        withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { reveal = true }
                        withAnimation(.easeOut(duration: 0.9)) { spin = 360 }
                        Haptics.success()
                    }
                }
            }
        }
    }
}

// MARK: - 7 when you listen

private struct WrappedHours: View {
    let summary: WrappedSummary
    @State private var grow = false

    var body: some View {
        PageFrame {
            if let peak = summary.peakHour, let hours = summary.hours {
                Text("You hit play most at").font(.inter(26, .bold)).opacity(0.9).rise(0.1)
                Text(WrappedSummary.hourText(peak))
                    .font(.custom("BBHBartle-Regular", size: 76))
                    .rise(0.3)
                let top = Double(max(hours.max() ?? 1, 1))
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<24, id: \.self) { h in
                        Capsule()
                            .fill(h == peak ? Color.white : Color.white.opacity(0.35))
                            .frame(height: grow ? Self.bar(hours[h], top: top) : 4)
                            .animation(.spring(response: 0.7, dampingFraction: 0.7).delay(0.6 + Double(h) * 0.03), value: grow)
                    }
                }
                .frame(height: 150, alignment: .bottom)
                .onAppear { grow = true }
                HStack {
                    Text("12 AM"); Spacer(); Text("6 AM"); Spacer(); Text("12 PM"); Spacer(); Text("6 PM"); Spacer(); Text("11 PM")
                }
                .font(.inter(11, .semibold)).opacity(0.7)
                Text(peakLine(peak)).font(.inter(20, .semibold)).opacity(0.9).rise(1.6)
            } else {
                Text("Every hour is your hour").font(.custom("BBHBartle-Regular", size: 52)).rise(0.1)
                Text("Keep listening and your favourite hours fill in from here.")
                    .font(.inter(18, .semibold)).opacity(0.9).rise(0.4)
            }
        }
    }

    private static func bar(_ count: Int, top: Double) -> CGFloat {
        let height: Double = 150 * Double(count) / top
        return CGFloat(max(4, height))
    }

    private func peakLine(_ hour: Int) -> String {
        switch hour {
        case 0..<5: return "The late night sessions hit different 🌙"
        case 5..<10: return "Soundtracking the sunrise ☀️"
        case 10..<14: return "Midday main character energy."
        case 14..<18: return "The afternoon grind needed a soundtrack."
        case 18..<22: return "Evenings are for the good stuff."
        default: return "Winding down with the volume up 🌙"
        }
    }
}

// MARK: - 8 your vibe

private struct WrappedVibe: View {
    let summary: WrappedSummary
    @State private var glow = false

    var body: some View {
        PageFrame {
            Text("Your listening vibe").font(.inter(26, .bold)).opacity(0.9).rise(0.1)
            Image(systemName: summary.personality.icon)
                .font(.system(size: 110, weight: .bold))
                .shadow(color: .white.opacity(glow ? 0.7 : 0.1), radius: glow ? 30 : 6)
                .scaleEffect(glow ? 1.06 : 0.94)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .rise(0.3)
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { glow = true }
                }
            Text(summary.personality.title)
                .font(.custom("BBHBartle-Regular", size: 54))
                .lineLimit(2).minimumScaleFactor(0.5)
                .rise(0.7)
            Text(summary.personality.line).font(.inter(20, .semibold)).opacity(0.9).rise(1.0)
        }
    }
}

// MARK: - 9 the finale and the share card

private struct WrappedFinale: View {
    let summary: WrappedSummary
    let making: Bool
    let share: () -> Void
    let replay: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 80)
            Text("That's a wrap").font(.custom("BBHBartle-Regular", size: 46)).rise(0.1)
            WrappedCard(summary: summary, artistImage: nil, songImage: nil, liveArt: true)
                .scaleEffect(0.82)
                .frame(width: 360 * 0.82, height: 640 * 0.82)
                .rise(0.3)
            HStack(spacing: 10) {
                Button(action: replay) {
                    Label("Replay", systemImage: "arrow.counterclockwise")
                        .font(.inter(16, .bold))
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(.white.opacity(0.16), in: Capsule())
                }
                Button(action: share) {
                    HStack(spacing: 8) {
                        if making { ProgressView().tint(.black) } else { Image(systemName: "square.and.arrow.up") }
                        Text("Share")
                    }
                    .font(.inter(16, .bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(.white, in: Capsule())
                }
            }
            .buttonStyle(Pressable(scale: 0.95))
            .padding(.horizontal, 26)
            .rise(0.6)
            Spacer(minLength: 30)
        }
        .foregroundStyle(.white)
    }
}

/// the story-sized card that gets shared. AsyncImage can't load inside ImageRenderer, so the pictures come in ready.
struct WrappedCard: View {
    let summary: WrappedSummary
    var artistImage: UIImage?
    var songImage: UIImage?
    /// on screen the pictures load by themselves
    var liveArt = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                art(artistImage, url: summary.topArtists.first?.cover)
                    .frame(width: 360, height: 300)
                    .clipped()
                LinearGradient(colors: [.clear, Color(red: 0.12, green: 0.05, blue: 0.22)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 2) {
                    Text("RE:WRAPPED").font(.inter(13, .heavy)).tracking(2).opacity(0.85)
                    Text(summary.title).font(.custom("BBHBartle-Regular", size: 34)).lineLimit(1).minimumScaleFactor(0.5)
                }
                .padding(20)
            }
            .frame(width: 360, height: 300)

            HStack(alignment: .top, spacing: 18) {
                column("Top artists", summary.topArtists.prefix(5).map(\.name))
                column("Top songs", summary.topSongs.prefix(5).map(\.song.title))
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            HStack(alignment: .bottom, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Minutes").font(.inter(12, .bold)).opacity(0.7)
                    Text(summary.minutes.formatted()).font(.inter(30, .heavy)).tracking(-1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vibe").font(.inter(12, .bold)).opacity(0.7)
                    HStack(spacing: 6) {
                        Image(systemName: summary.personality.icon).font(.system(size: 16, weight: .bold))
                        Text(summary.personality.title).font(.inter(17, .heavy)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(height: 36)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            Spacer(minLength: 0)
            HStack {
                art(songImage, url: summary.topSongs.first.map { $0.song.artworkSmall } ?? nil)
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(summary.topSongs.first.map { "On repeat: \($0.song.title)" } ?? "")
                    .font(.inter(12, .semibold)).opacity(0.85).lineLimit(1)
                Spacer()
                Text("Re:Play").font(.inter(14, .heavy))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
        }
        .foregroundStyle(.white)
        .frame(width: 360, height: 640)
        .background(
            LinearGradient(colors: [Color(red: 0.12, green: 0.05, blue: 0.22), WrappedColor.violet.opacity(0.9), WrappedColor.pink],
                           startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    @ViewBuilder
    private func art(_ image: UIImage?, url: URL?) -> some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFill()
        } else if liveArt {
            Artwork(url: url, corner: 0)
        } else {
            LinearGradient(colors: [WrappedColor.pink, WrappedColor.violet], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private func column(_ title: String, _ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.inter(12, .bold)).opacity(0.7)
            ForEach(Array(items.enumerated()), id: \.offset) { i, name in
                Text("\(i + 1)  \(name)").font(.inter(14, .bold)).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum WrappedImages {
    static func load(_ url: URL?) async -> UIImage? {
        guard let url, let result = try? await URLSession.shared.data(from: url) else { return nil }
        return UIImage(data: result.0)
    }
}

private struct ShareBox: Identifiable {
    let image: UIImage
    let id = UUID()
}

private struct WrappedShareSheet: View {
    let image: UIImage
    var body: some View {
        VStack(spacing: 20) {
            Image(uiImage: image).resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 40)
                .padding(.top, 24)
            ShareLink(item: Image(uiImage: image), preview: SharePreview("My Re:Wrapped", image: Image(uiImage: image))) {
                Label("Share to your story", systemImage: "square.and.arrow.up")
                    .font(.inter(17, .bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(.white, in: Capsule())
            }
            .padding(.horizontal, 24)
            Spacer(minLength: 0)
        }
        .presentationDetents([.large])
        .presentationBackground(.black)
    }
}

// MARK: - the music under the story

/// Plays your songs under Re:Wrapped on its own player, from the good part, and gives your music back after.
@MainActor
final class WrappedSoundtrack {
    private var player: AVPlayer?
    private var task: Task<Void, Never>?
    private var playingId: String?
    private var resumeMain = false
    private var muted = false
    private var held = false

    func begin() {
        if Player.shared.isPlaying {
            resumeMain = true
            Player.shared.pause()
        }
    }

    func end() {
        task?.cancel()
        player?.pause()
        player = nil
        playingId = nil
        if resumeMain {
            resumeMain = false
            Player.shared.toggle()
        }
    }

    func setMuted(_ quiet: Bool) {
        muted = quiet
        player?.volume = quiet ? 0 : 1
    }

    func setHeld(_ isHeld: Bool) {
        held = isHeld
        if isHeld { player?.pause() } else if playingId != nil { player?.play() }
    }

    func play(_ song: Song) {
        guard song.id != playingId else { return }
        playingId = song.id
        task?.cancel()
        task = Task { [weak self] in
            guard let stream = try? await YouTube.shared.stream(for: song.id), !Task.isCancelled, let self else { return }
            // fade the old song out
            if let old = self.player {
                for step in stride(from: old.volume, through: 0, by: -0.1) {
                    old.volume = max(step, 0)
                    try? await Task.sleep(nanoseconds: 40_000_000)
                }
                old.pause()
            }
            guard !Task.isCancelled else { return }
            let item = AVPlayerItem(asset: AppProxy.asset(for: stream))
            let fresh = AVPlayer(playerItem: item)
            fresh.volume = 0
            self.player = fresh
            // wait until it can play, then jump to the good part (a third of the way in)
            for _ in 0..<60 where item.status != .readyToPlay {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
            }
            let length = stream.length ?? Double(song.duration)
            if length > 60 {
                _ = await fresh.seek(to: CMTime(seconds: length * 0.33, preferredTimescale: 600))
            }
            guard !Task.isCancelled else { return }
            if !self.held { fresh.play() }
            guard !self.muted else { return }
            for step in 1...15 {
                fresh.volume = Float(step) / 15
                try? await Task.sleep(nanoseconds: 80_000_000)
                if Task.isCancelled { return }
            }
        }
    }
}

/// Banner that opens Re:Wrapped.
struct WrappedBanner: View {
    @State private var open = false
    var body: some View {
        Button { Haptics.tap(); open = true } label: {
            ZStack(alignment: .leading) {
                WrappedAura(colors: [WrappedColor.violet, WrappedColor.pink, WrappedColor.orange])
                    .allowsHitTesting(false)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("RE:WRAPPED").font(.inter(11, .heavy)).tracking(1.5).opacity(0.85)
                        Text("Your music, your story").font(.custom("BBHBartle-Regular", size: 22))
                    }
                    Spacer()
                    Image(systemName: "play.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 40, height: 40)
                        .background(.white, in: Circle())
                }
                .padding(16)
            }
            .foregroundStyle(.white)
            .frame(height: 84)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.97))
        .fullScreenCover(isPresented: $open) { WrappedView() }
    }
}
