import SwiftUI

/// Re:Wrapped: a little story of your month (or all time), tap left/right, auto moves on.
struct WrappedView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key: String? = nil   // nil = all time
    @State private var page = 0
    @State private var progress: Double = 0
    @State private var shareImage: UIImage?

    private let pageTime: Double = 6
    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var monthKeys: [String] { Library.shared.months.keys.sorted(by: >) }
    private var summary: WrappedSummary {
        if let key, let log = Library.shared.months[key] { return WrappedSummary.month(key, log) }
        return WrappedSummary.allTime()
    }
    private let pageCount = 8

    var body: some View {
        let s = summary
        ZStack {
            LinearGradient(colors: colors(for: page), startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.6), value: page)

            if s.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "gift.fill").font(.system(size: 48))
                    Text("Nothing to wrap yet").font(.inter(.title2, .bold))
                    Text("Play some songs and come back, your story fills in as you listen.")
                        .font(.inter(.body)).multilineTextAlignment(.center).opacity(0.8)
                }
                .foregroundStyle(.white).padding(32)
            } else {
                content(s)
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        let width = UIScreen.main.bounds.width
                        go(tap.location.x < width / 3 ? -1 : 1)
                    })
            }

            VStack(spacing: 10) {
                if !s.isEmpty { bars }
                HStack {
                    Menu {
                        Button("All time") { pick(nil) }
                        ForEach(monthKeys, id: \.self) { k in
                            Button(WrappedSummary.monthName(k)) { pick(k) }
                        }
                    } label: {
                        Label(s.title, systemImage: "calendar")
                            .font(.inter(.subheadline, .bold))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline)
                            .frame(width: 36, height: 36)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                }
                .foregroundStyle(.white)
                Spacer()
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
        .onReceive(timer) { _ in
            guard !s.isEmpty, page < pageCount - 1 else { return }
            progress += 0.05 / pageTime
            if progress >= 1 { go(1) }
        }
        .sheet(item: Binding(get: { shareImage.map(ShareBox.init) }, set: { if $0 == nil { shareImage = nil } })) { box in
            WrappedShareSheet(image: box.image)
        }
    }

    private func pick(_ k: String?) {
        key = k; page = 0; progress = 0
    }

    private func go(_ step: Int) {
        Haptics.tap()
        let next = page + step
        if next < 0 { progress = 0; return }
        if next >= pageCount { dismiss(); return }
        withAnimation(.easeInOut(duration: 0.35)) { page = next }
        progress = 0
    }

    private var bars: some View {
        HStack(spacing: 4) {
            ForEach(0..<pageCount, id: \.self) { i in
                GeometryReader { geo in
                    Capsule().fill(.white.opacity(0.3))
                        .overlay(alignment: .leading) {
                            Capsule().fill(.white)
                                .frame(width: geo.size.width * (i < page ? 1 : i == page ? progress : 0))
                        }
                }
                .frame(height: 3)
            }
        }
    }

    private func colors(for page: Int) -> [Color] {
        let sets: [[Color]] = [
            [Color(red: 0.48, green: 0.36, blue: 1), Color(red: 0, green: 0.72, blue: 1)],
            [Color(red: 1, green: 0.35, blue: 0.5), Color(red: 1, green: 0.62, blue: 0.2)],
            [Color(red: 0.1, green: 0.1, blue: 0.2), Color(red: 0.4, green: 0.2, blue: 0.6)],
            [Color(red: 0.05, green: 0.55, blue: 0.45), Color(red: 0.1, green: 0.25, blue: 0.5)],
            [Color(red: 0.9, green: 0.2, blue: 0.35), Color(red: 0.35, green: 0.1, blue: 0.5)],
            [Color(red: 0.2, green: 0.3, blue: 0.9), Color(red: 0.6, green: 0.2, blue: 0.8)],
            [Color(red: 0.08, green: 0.08, blue: 0.18), Color(red: 0.2, green: 0.35, blue: 0.7)],
            [Color(red: 0.48, green: 0.36, blue: 1), Color(red: 1, green: 0.35, blue: 0.5)],
        ]
        return sets[min(page, sets.count - 1)]
    }

    @ViewBuilder
    private func content(_ s: WrappedSummary) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            switch page {
            case 0:
                big("Re:Wrapped", sub: s.title)
                Text("Let's look back at what you played 🎧").font(.inter(.title3)).opacity(0.85)
            case 1:
                Text("You listened for").font(.inter(.title3)).opacity(0.85)
                big("\(s.minutes.formatted())", sub: "minutes")
                Text("\(s.totalPlays.formatted()) plays across \(s.uniqueSongs.formatted()) songs").font(.inter(.body)).opacity(0.85)
            case 2:
                if let top = s.topSongs.first {
                    Text("Your #1 song").font(.inter(.title3)).opacity(0.85)
                    Artwork(url: top.song.artworkLarge ?? top.song.artworkSmall, corner: 22)
                        .aspectRatio(1, contentMode: .fit)
                        .shadow(radius: 24)
                    Text(top.song.title).font(.inter(.title, .bold)).lineLimit(2)
                    Text("\(top.song.artist) · \(top.plays) plays").font(.inter(.body)).opacity(0.85)
                }
            case 3:
                Text("Top songs").font(.inter(.title, .bold))
                ForEach(Array(s.topSongs.enumerated()), id: \.element.id) { i, r in
                    row(i + 1, url: r.song.artworkSmall, title: r.song.title, sub: "\(r.song.artist) · \(r.plays) plays")
                }
            case 4:
                if let a = s.topArtists.first {
                    Text("Your top artist").font(.inter(.title3)).opacity(0.85)
                    Artwork(url: a.cover, corner: 200)
                        .frame(width: 220, height: 220)
                        .frame(maxWidth: .infinity)
                    big(a.name, sub: "\(a.plays) plays")
                }
            case 5:
                Text("Top artists").font(.inter(.title, .bold))
                ForEach(Array(s.topArtists.enumerated()), id: \.element.id) { i, a in
                    row(i + 1, url: a.cover, title: a.name, sub: "\(a.plays) plays", round: true)
                }
            case 6:
                Image(systemName: s.personality.icon).font(.system(size: 64))
                Text("Your listening vibe").font(.inter(.title3)).opacity(0.85)
                big(s.personality.title, sub: nil)
                Text(s.personality.line).font(.inter(.body)).opacity(0.9)
                if let h = s.peakHour {
                    Text("Peak hour: \(WrappedSummary.hourText(h))").font(.inter(.headline))
                }
            default:
                Text("Share your story").font(.inter(.title, .bold))
                WrappedCard(summary: s).frame(maxWidth: .infinity)
                Button {
                    let renderer = ImageRenderer(content: WrappedCard(summary: s))
                    renderer.scale = 3
                    shareImage = renderer.uiImage
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.inter(.headline)).frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(.white, in: Capsule()).foregroundStyle(.black)
                }
            }
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, 60)
        .id(page)
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
    }

    private func big(_ text: String, sub: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text).font(.inter(44, .bold)).minimumScaleFactor(0.5).lineLimit(2)
            if let sub { Text(sub).font(.inter(.title2, .bold)).opacity(0.85) }
        }
    }

    private func row(_ n: Int, url: URL?, title: String, sub: String, round: Bool = false) -> some View {
        HStack(spacing: 12) {
            Text("\(n)").font(.inter(.title2, .bold)).frame(width: 28)
            Artwork(url: url, corner: round ? 30 : 10).frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.inter(.headline)).lineLimit(1)
                Text(sub).font(.inter(.subheadline)).opacity(0.8).lineLimit(1)
            }
        }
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
            Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 20)).padding()
            ShareLink(item: Image(uiImage: image), preview: SharePreview("My Re:Wrapped", image: Image(uiImage: image))) {
                Label("Share image", systemImage: "square.and.arrow.up").font(.inter(.headline))
            }
        }
        .presentationDetents([.large])
    }
}

/// The card that gets turned into a picture. AsyncImage won't load inside ImageRenderer, so text only.
struct WrappedCard: View {
    let summary: WrappedSummary
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("RE:WRAPPED · \(summary.title.uppercased())").font(.inter(13, .bold)).opacity(0.8)
            Text("\(summary.minutes.formatted()) min").font(.inter(36, .bold))
            Text("Top songs").font(.inter(14, .bold)).opacity(0.8)
            ForEach(Array(summary.topSongs.prefix(5).enumerated()), id: \.element.id) { i, r in
                Text("\(i + 1). \(r.song.title)").font(.inter(15, .bold)).lineLimit(1)
            }
            Text("Top artists").font(.inter(14, .bold)).opacity(0.8).padding(.top, 4)
            ForEach(Array(summary.topArtists.prefix(3).enumerated()), id: \.element.id) { i, a in
                Text("\(i + 1). \(a.name)").font(.inter(15, .bold)).lineLimit(1)
            }
            HStack {
                Image(systemName: summary.personality.icon)
                Text(summary.personality.title).font(.inter(15, .bold))
            }
            .padding(.top, 4)
            Text("Re:Play").font(.inter(12, .bold)).opacity(0.6)
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(width: 300, alignment: .leading)
        .background(LinearGradient(colors: [Color(red: 0.48, green: 0.36, blue: 1), Color(red: 1, green: 0.35, blue: 0.5)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

/// Banner that opens Re:Wrapped.
struct WrappedBanner: View {
    @State private var open = false
    var body: some View {
        Button { Haptics.tap(); open = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "gift.fill").font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Re:Wrapped").font(.inter(.headline, .bold))
                    Text("Your month in music").font(.inter(.subheadline)).opacity(0.85)
                }
                Spacer()
                Image(systemName: "chevron.right")
            }
            .foregroundStyle(.white)
            .padding(16)
            .background(LinearGradient(colors: [Color(red: 0.48, green: 0.36, blue: 1), Color(red: 1, green: 0.35, blue: 0.5)],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .fullScreenCover(isPresented: $open) { WrappedView() }
    }
}
