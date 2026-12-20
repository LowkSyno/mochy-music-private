// HeroCards.swift
// the glowing cards at the top of Settings and the Library, like on Android: a dark card lit by soft lights in the
// colours of a cover (what's playing for Settings, your most played song for the Library), lilac and pink otherwise

import SwiftUI

/// two glowing shades of a cover, a little apart in hue
enum HeroGlow {
    static let fallback = (Color(red: 0xB3 / 255, green: 0xA6 / 255, blue: 0xEC / 255),
                           Color(red: 1, green: 0x8F / 255, blue: 0xB8 / 255))

    /// the cover's light (from Covers.light, the same one the ambient light uses) as two shades; nil for a grey cover
    static func colors(of url: URL?) async -> (Color, Color)? {
        guard let url, let fetched = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: fetched.0) else { return nil }
        let hex = await Task.detached(priority: .utility) { Covers.light(of: image) }.value
        guard let hex else { return nil }
        let base = UIColor(Color(hexString: hex))
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        base.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        func at(_ shift: CGFloat) -> Color {
            Color(hue: (hue + shift).truncatingRemainder(dividingBy: 1), saturation: 0.72, brightness: 0.95)
        }
        return (at(0), at(40.0 / 360))
    }
}

/// the card's dark face with two lights drifting slowly across it, and a thin bright edge
private struct HeroBackground: View {
    let first: Color
    let second: Color?
    @AppStorage(SmoothMode.key) private var smooth = false
    @State private var drift = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Color(red: 0x0E / 255, green: 0x0D / 255, blue: 0x12 / 255)
                RadialGradient(colors: [first.opacity(0.75), .clear], center: .center, startRadius: 0, endRadius: w * 0.75)
                    .frame(width: w * 1.5, height: w * 1.5)
                    .position(x: w * (drift ? 0.45 : 0.15), y: h * 0.1)
                if let second {
                    RadialGradient(colors: [second.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: w * 0.7)
                        .frame(width: w * 1.4, height: w * 1.4)
                        .position(x: w * (drift ? 0.7 : 0.95), y: h * 1.05)
                }
            }
        }
        // the lights spill past the card's edges before it's clipped; they must never catch a tap meant for the
        // search field, tabs or cards around it (that's what made the Library feel dead)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !smooth else { return }
            withAnimation(.linear(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}

private struct HeroEdge: ViewModifier {
    func body(content: Content) -> some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.04), .white.opacity(0.18)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            )
            .environment(\.colorScheme, .dark)
    }
}

// MARK: - Settings

/// you, the build you're on, and the three things people change most
struct SettingsHero: View {
    @State private var glow: (Color, Color)?
    private var social: Social { Social.shared }
    private var player: Player { Player.shared }

    private var first: Color { glow?.0 ?? HeroGlow.fallback.0 }
    private var second: Color { glow?.1 ?? HeroGlow.fallback.1 }

    private var versionLine: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return build.isEmpty ? "Re:Play \(short)" : "Re:Play \(short) · build #\(build)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    picture
                    VStack(alignment: .leading, spacing: 3) {
                        Text(social.me?.name ?? "Your Re:Play")
                            .font(.inter(22, .bold))
                            .tracking(-0.6)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Circle().fill(first).frame(width: 7, height: 7)
                            Text(versionLine)
                                .font(.inter(12, .semibold))
                                .foregroundStyle(.white.opacity(0.62))
                        }
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    NavigationLink { SettingsGroupPage(group: .customisation, highlight: "Light & dark mode") } label: {
                        HeroChip(icon: "paintpalette.fill", text: "Themes")
                    }
                    NavigationLink { SettingsGroupPage(group: .customisation, highlight: "Ambient light") } label: {
                        HeroChip(icon: "sparkles", text: "Ambient")
                    }
                    NavigationLink { LyricsFontPage() } label: {
                        HeroChip(icon: "textformat", text: "Lyrics font")
                    }
                    .layoutPriority(1)
                }
                .buttonStyle(Pressable(scale: 0.95))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .topTrailing) {
                HeroBackground(first: first, second: second)
                // the big faint name running off the card's edge
                Text("RE:PLAY")
                    .font(.inter(92, .black))
                    .tracking(-4)
                    .foregroundStyle(.white.opacity(0.07))
                    .lineLimit(1)
                    .fixedSize()
                    .offset(x: 60, y: -6)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .modifier(HeroEdge())
        .animation(.easeInOut(duration: 0.9), value: glow?.0)
        .task(id: player.current?.id) { glow = await HeroGlow.colors(of: player.current?.artworkSmall) }
    }

    private var picture: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [first, second], startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(Color(red: 0x1B / 255, green: 0x1A / 255, blue: 0x21 / 255)).padding(2.5)
            if let me = social.me {
                Avatar(name: me.name, data: social.avatars[me.id], size: 53)
            } else {
                Text("R").font(.inter(22, .black)).foregroundStyle(.white)
            }
        }
        .frame(width: 58, height: 58)
    }
}

private struct HeroChip: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
            Text(text).font(.inter(13, .semibold)).lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(Capsule().fill(Color.white.opacity(0.12)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .contentShape(Capsule())
    }
}

// MARK: - Library

/// a fan of your covers on a glow in their colour, how big the library is, and one tap to shuffle or play it all
struct LibraryHero: View {
    let songs: [Song]
    let artists: Int
    let albums: Int

    @State private var glow: Color?
    @State private var sway = false
    @AppStorage(SmoothMode.key) private var smooth = false

    private var library: Library { Library.shared }

    /// the most played covers lead the fan, so it looks like your library and not just the newest adds
    private var covers: [URL] {
        let plays = library.plays
        var seen = Set<URL>()
        return songs
            .sorted { (plays[$0.id]?.count ?? 0) > (plays[$1.id]?.count ?? 0) }
            .compactMap(\.artworkSmall)
            .filter { seen.insert($0).inserted }
            .prefix(3)
            .map { $0 }
    }

    /// what the last six weeks add up to (that's as far back as the listening log goes)
    private var hours: Int { Int(library.listening.values.reduce(0, +) / 3600) }

    var body: some View {
        let fan = covers
        VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("YOUR LIBRARY")
                            .font(.inter(11, .black))
                            .tracking(1.6)
                            .foregroundStyle(.white.opacity(0.55))
                        Text("\(songs.count.formatted()) \(songs.count == 1 ? "song" : "songs")")
                            .font(.inter(28, .black))
                            .tracking(-1)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(details)
                            .font(.inter(13, .semibold))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineSpacing(2)
                    }
                    Spacer(minLength: 8)
                    coverFan(fan)
                }
                HStack(spacing: 8) {
                    heroButton("shuffle", "Shuffle", filled: true) { Player.shared.playAll(songs, shuffle: true) }
                    heroButton("play.fill", "Play all", filled: false) { Player.shared.playAll(songs) }
                }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { HeroBackground(first: glow ?? HeroGlow.fallback.0, second: nil) }
        .modifier(HeroEdge())
        .animation(.easeInOut(duration: 0.9), value: glow)
        .task(id: fan.first) {
            if let pair = await HeroGlow.colors(of: fan.first) { glow = pair.0 }
        }
        .onAppear {
            guard !smooth else { return }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { sway = true }
        }
    }

    private var details: String {
        var text = "\(artists) \(artists == 1 ? "artist" : "artists") · \(albums) \(albums == 1 ? "album" : "albums")"
        if hours > 0 { text += "\n\(hours) h listened lately" }
        return text
    }

    /// three covers leaning out from behind each other, swaying a touch
    private func coverFan(_ fan: [URL]) -> some View {
        ZStack {
            ForEach(Array(fan.enumerated().reversed()), id: \.element) { index, url in
                let depth = CGFloat(index)
                let lean = (depth - 1) * 11 + (sway ? 1 : -1) * (2 - depth * 0.5)
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.white.opacity(0.08)
                }
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                .scaleEffect(1 - depth * 0.08)
                .rotationEffect(.degrees(lean))
                .offset(x: (depth - 1) * 20, y: depth * 3)
            }
        }
        .frame(width: 112, height: 104)
        .accessibilityHidden(true)
    }

    private func heroButton(_ icon: String, _ text: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 15, weight: .bold))
                Text(text).font(.inter(14, .bold))
            }
            .foregroundStyle(filled ? Color.black : .white)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Capsule().fill(filled ? Color.white : Color.white.opacity(0.12)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(filled ? 0 : 0.1), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(Pressable(scale: 0.95))
        .disabled(songs.isEmpty)
    }
}
