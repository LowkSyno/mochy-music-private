import SwiftUI

/// A Blend with one friend or a group: how alike your tastes are, the artists you share, and today's mix.
/// The mix is the same one your friends see on their phones, iPhone or Android, and it changes once a day.
struct BlendView: View {
    let friendIds: [String]
    @Environment(\.dismiss) private var dismiss
    @State private var members: [BlendMember] = []
    @State private var mix: [BlendSong] = []
    @State private var missing: [String] = []
    @State private var problem: String?
    @State private var loading = true

    private var social: Social { Social.shared }
    private var player: Player { Player.shared }
    private var songs: [Song] { mix.map(\.song.song) }
    private var friendNames: [String] { members.filter { $0.id != social.me?.id }.map(\.name) }

    var body: some View {
        NavigationStack {
            List {
                header
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                ForEach(mix) { item in
                    row(item)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .contentShape(Rectangle())
                        .onTapGesture { player.play(item.song.song, in: songs) }
                        .contextMenu { SongMenuItems(song: item.song.song) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Blend")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                }
            }
            .task { await load() }
        }
    }

    @ViewBuilder private var header: some View {
        VStack(spacing: 16) {
            avatars
                .padding(.top, 8)
            if loading {
                ProgressView().padding(.vertical, 30)
            } else if let problem {
                Text(problem)
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 4) {
                    Text(title).font(.inter(.title3, .bold)).multilineTextAlignment(.center)
                    Text("\(Blend.groupMatch(members))% taste match")
                        .font(.inter(30, .heavy))
                        .foregroundStyle(Theme.gradient)
                    Text("A fresh mix every day, the same on all your phones")
                        .font(.inter(.caption))
                        .foregroundStyle(Theme.muted)
                }
                let artists = Blend.sharedArtists(members)
                if !artists.isEmpty {
                    VStack(spacing: 8) {
                        Text("You all play").font(.inter(.caption, .semibold)).foregroundStyle(Theme.muted)
                        FlowChips(items: artists)
                    }
                }
                if !missing.isEmpty {
                    Text("\(missing.joined(separator: ", ")) \(missing.count == 1 ? "hasn't" : "haven't") played enough on Re:Play yet, so they're not in today's mix.")
                        .font(.inter(.caption))
                        .foregroundStyle(.orange)
                        .multilineTextAlignment(.center)
                }
                HStack(spacing: 10) {
                    Button { player.playAll(songs) } label: {
                        Pill(title: "Play", icon: "play.fill", iconColor: .black, filled: true)
                    }
                    Button { player.playAll(songs, shuffle: true) } label: {
                        Pill(title: "Shuffle", icon: "shuffle")
                    }
                    Button {
                        BlendStore.save(key: Blend.key(members.map(\.id)), name: Blend.name(friends: friendNames), songs: mix)
                    } label: {
                        Pill(title: "Save", icon: "plus")
                    }
                }
                .buttonStyle(Pressable())
                .disabled(mix.isEmpty)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 8)
    }

    private var title: String {
        friendNames.count <= 2 ? "You + " + friendNames.joined(separator: " + ") : "You + \(friendNames.count) friends"
    }

    private var avatars: some View {
        let ids = [social.me?.id].compactMap { $0 } + friendIds
        return HStack(spacing: -18) {
            ForEach(Array(ids.prefix(5).enumerated()), id: \.offset) { _, id in
                Avatar(name: name(of: id), data: social.avatars[id], size: 64)
                    .overlay(Circle().stroke(Theme.background, lineWidth: 3))
            }
        }
    }

    private func row(_ item: BlendSong) -> some View {
        HStack(spacing: 12) {
            Artwork(url: item.song.song.artworkSmall, corner: 8)
                .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.song.title)
                    .font(.inter(.body, .medium))
                    .foregroundStyle(player.current?.id == item.id ? Theme.accent : .white)
                    .lineLimit(1)
                Text(item.song.artist)
                    .font(.inter(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            // who in the Blend plays it
            HStack(spacing: -8) {
                ForEach(item.from.prefix(3), id: \.self) { id in
                    Avatar(name: name(of: id), data: social.avatars[id], size: 24)
                        .overlay(Circle().stroke(Theme.background, lineWidth: 2))
                }
            }
        }
    }

    private func name(of id: String) -> String {
        if id == social.me?.id { return social.me?.name ?? "You" }
        return social.friends.first { $0.id == id }?.profile.name ?? "?"
    }

    private func load() async {
        defer { loading = false }
        guard let me = social.me else {
            problem = "Friends isn't connected yet"
            return
        }
        let mine = Tastes.mine()
        guard !mine.isEmpty else {
            problem = "Play some songs first, then your Blend has something to mix."
            return
        }
        await Tastes.upload()
        guard let tastes = await Tastes.of(friendIds) else {
            problem = "Couldn't reach the friends server. Pull to try again in a bit."
            return
        }
        var people = [BlendMember(id: me.id, name: "You", songs: mine)]
        missing = []
        for id in friendIds {
            if let songs = tastes[id] {
                people.append(BlendMember(id: id, name: name(of: id), songs: songs))
            } else {
                missing.append(name(of: id))
            }
        }
        guard people.count >= 2 else {
            problem = "\(missing.joined(separator: ", ")) \(missing.count == 1 ? "hasn't" : "haven't") played enough on Re:Play yet. Once they have, your Blend shows up here."
            missing = []
            return
        }
        members = people
        mix = Blend.mix(people)
    }
}

/// artist names in rows that wrap
private struct FlowChips: View {
    let items: [String]

    var body: some View {
        ViewThatFits {
            HStack(spacing: 6) { chips(items) }
            VStack(spacing: 6) {
                HStack(spacing: 6) { chips(Array(items.prefix(3))) }
                HStack(spacing: 6) { chips(Array(items.dropFirst(3))) }
            }
        }
    }

    private func chips(_ list: [String]) -> some View {
        ForEach(list, id: \.self) { name in
            Text(name)
                .font(.inter(.caption, .semibold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.08), in: Capsule())
        }
    }
}

/// Pick friends for a group Blend.
struct BlendPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<String> = []
    @State private var showBlend = false

    private var social: Social { Social.shared }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(social.friends) { friend in
                        Button {
                            if picked.contains(friend.id) { picked.remove(friend.id) } else { picked.insert(friend.id) }
                            Haptics.tap()
                        } label: {
                            HStack(spacing: 12) {
                                Avatar(name: friend.profile.name, data: social.avatars[friend.id], size: 40)
                                Text(friend.profile.name).foregroundStyle(.white)
                                Spacer()
                                Image(systemName: picked.contains(friend.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.inter(.title3))
                                    .foregroundStyle(picked.contains(friend.id) ? Theme.accent : Theme.muted)
                            }
                        }
                    }
                } footer: {
                    Text("One mix made of what all of you play most. New every day.")
                }
            }
            .navigationTitle("Blend with…")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Blend") { showBlend = true }
                        .disabled(picked.isEmpty)
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showBlend) {
                BlendView(friendIds: social.friends.map(\.id).filter { picked.contains($0) })
            }
        }
    }
}
