import SwiftUI

// My pages: every album, artist and playlist you dressed up in the ReEditor, each as a little card wearing its own look.

struct MyPagesView: View {
    @State private var only: RePageKind?
    @State private var asking: RePageInfo?

    private var extras: AlbumExtras { AlbumExtras.shared }

    var body: some View {
        let pages = extras.dressedPages()
        let kinds = RePageKind.allCases.filter { kind in pages.contains { $0.kind == kind } }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("My pages").font(.inter(34, .black)).tracking(-1.7)
                    Text(pages.isEmpty ? "Pages you dress up show here" : pages.count == 1 ? "1 page you dressed up" : "\(pages.count) pages you dressed up. Hold one to take its look off")
                        .font(.inter(14, .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                if kinds.count > 1 {
                    HStack(spacing: 8) {
                        chip("All", nil)
                        ForEach(kinds, id: \.self) { chip($0.many, $0) }
                    }
                }
                if pages.isEmpty { nothing } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                        ForEach(pages.filter { only == nil || $0.kind == only }) { info in
                            NavigationLink { destination(info).darkPage() } label: { MyPageCard(info: info, look: extras.look(info.key)) }
                                .buttonStyle(Pressable(scale: 0.96))
                                .contextMenu {
                                    Button("Take its look off", systemImage: "eraser", role: .destructive) { asking = info }
                                }
                        }
                    }
                }
            }
            .padding(18)
        }
        .foregroundStyle(.white)
        .barRoom(20)
        .background(Theme.night.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .confirmationDialog("Take the look off \(asking?.title ?? "this page")?", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
                            titleVisibility: .visible, presenting: asking) { info in
            Button("Take it off", role: .destructive) { withAnimation { extras.undress(info.key) } }
        } message: { _ in
            Text("The page goes back to how it was. Its songs stay.")
        }
    }

    private var nothing: some View {
        VStack(spacing: 10) {
            Image(systemName: "wand.and.stars").font(.system(size: 32, weight: .semibold)).frame(width: 84, height: 84).background(.white.opacity(0.09), in: Circle())
            Text("Nothing here yet").font(.inter(20, .black)).tracking(-0.6).padding(.top, 8)
            Text("Open an album, an artist or a playlist and tap the sliders next to Play. That opens the ReEditor.")
                .font(.inter(14, .medium))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
        .padding(.horizontal, 20)
    }

    private func chip(_ text: String, _ kind: RePageKind?) -> some View {
        let on = only == kind
        return Button {
            Haptics.tick()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { only = kind }
        } label: {
            Text(text)
                .font(.inter(13, .bold))
                .foregroundStyle(on ? Color.black : .white)
                .padding(.horizontal, 15)
                .frame(height: 36)
                .background(on ? Color.white : .white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(Pressable(scale: 0.94))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private func destination(_ info: RePageInfo) -> some View {
        switch info.kind {
        case .album:
            AlbumView(list: MusicList(id: info.pageId, title: info.title, subtitle: info.by, artwork: info.cover))
        case .artist:
            ArtistView(artist: ArtistRef(id: info.pageId, name: info.title, subtitle: nil, thumbnail: info.cover))
        case .playlist:
            if Library.shared.playlist(info.pageId) != nil {
                PlaylistView(id: info.pageId)
            } else {
                MusicListView(list: MusicList(id: info.pageId, title: info.title, subtitle: info.by, artwork: info.cover))
            }
        }
    }
}

private struct MyPageCard: View {
    let info: RePageInfo
    let look: AlbumLook
    @State private var cover: UIImage?

    var body: some View {
        let back = look.backgroundColor ?? Color(white: 0.11)
        let still = look.artMoving ? nil : AlbumExtras.shared.picture(look.artFile)
        ZStack(alignment: .bottomLeading) {
            LinearGradient(stops: [.init(color: back, location: 0.5), .init(color: look.background2.map { Color(argb: $0) } ?? back, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            GeometryReader { geo in
                let band = geo.size.height * 0.74
                ZStack {
                    ReCover(look: small, band: band, soft: still ?? cover, live: false) {
                        if let picture = still ?? cover { Image(uiImage: picture).resizable().scaledToFill() } else { Color.white.opacity(0.05) }
                    }
                }
                .frame(height: band)
                .reMelt(look, into: back)
            }
            VStack(alignment: .leading, spacing: 4) {
                if look.mode == .image, !look.logoMoving, let logo = AlbumExtras.shared.picture(look.imageFile) {
                    Image(uiImage: logo).resizable().scaledToFit().frame(maxHeight: 44, alignment: .bottomLeading)
                } else {
                    Text(look.titleCaps ? info.title.uppercased() : info.title)
                        .font((look.mode == .font ? ReFonts.shared.font(look.titleFontKey, size: 19) ?? look.font.font(19) : nil) ?? .inter(19, .heavy))
                        .foregroundStyle(look.primaryColor ?? .white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
                Text([info.kind.label, info.by].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.inter(11, .semibold))
                    .foregroundStyle(look.secondaryColor ?? .white.opacity(0.7))
                    .lineLimit(1)
            }
            .multilineTextAlignment(.leading)
            .padding(14)
        }
        .aspectRatio(0.74, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.12)) }
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .task(id: info.cover) {
            guard let url = Song.sized(info.cover, 400) else { return }
            cover = await ArtCache.shared.image(for: url)
        }
    }

    /// the look without what only makes sense at full size
    private var small: AlbumLook {
        var l = look
        l.air = .none
        l.drift = false
        l.blur = look.blur * 0.4
        return l
    }
}
