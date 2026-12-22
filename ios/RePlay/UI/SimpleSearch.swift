import SwiftUI

// Search in the Simple look: your past searches as a list, then flat tiles; and the top result as one plain row.

struct SimpleRecents: View {
    let searches: [String]
    let faces: [String: URL]
    let open: (String) -> Void
    let forget: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(searches, id: \.self) { past in
                HStack(spacing: 12) {
                    Button { open(past) } label: {
                        HStack(spacing: 12) {
                            Group {
                                if let face = faces[past] {
                                    Artwork(url: face, corner: 4)
                                } else {
                                    Image(systemName: "clock").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.muted)
                                }
                            }
                            .frame(width: 44, height: 44)
                            Text(past).font(.inter(15, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    Button { forget(past) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 40, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Forget \(past)")
                }
                .frame(height: 54)
            }
        }
        .buttonStyle(.plain)
        .padding(.leading, 24)
        .padding(.trailing, 14)
    }
}

/// one flat colour and a name, with its cover tipped into the corner
struct SimpleMoodTile: View {
    let title: String
    let color: Color
    let cover: URL?

    var body: some View {
        color
            .frame(height: 92)
            .overlay(alignment: .bottomTrailing) {
                if let cover {
                    Artwork(url: cover, corner: 4)
                        .frame(width: 58, height: 58)
                        .rotationEffect(.degrees(20))
                        .offset(x: 12, y: 6)
                }
            }
            .overlay(alignment: .topLeading) {
                Text(title)
                    .font(.inter(15, .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .padding(12)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct SimpleTopResult: View {
    let hero: SearchHero
    let open: () -> Void
    let play: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Artwork(url: hero.url, corner: 0)
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: hero.artist == nil ? 4 : 32, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(hero.title).font(.inter(17, .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                        Text(hero.kind).font(.inter(13, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            Button(action: play) {
                Image(systemName: "play.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.onInk)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Theme.ink))
            }
            .accessibilityLabel("Play")
        }
        .buttonStyle(Pressable(scale: 0.97))
    }
}
