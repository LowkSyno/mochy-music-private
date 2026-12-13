import SwiftUI

/// "About this song": the story behind a song and who made it, from Mochy's Song & Album Info pack (Genius and
/// Wikipedia), like the song info card on Android.
struct SongInfoSheet: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var facts: SongFacts?
    @State private var loading = true
    @State private var expanded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if loading {
                        HStack {
                            Spacer()
                            ProgressView().tint(.white)
                            Spacer()
                        }
                        .padding(.top, 30)
                    } else if let facts {
                        if let about = facts.about { aboutCard(about, source: facts.aboutSource) }
                        factList(facts)
                        links(facts)
                    } else {
                        Text("Nothing's written about this song yet.")
                            .font(.inter(15, .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 30)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("About this song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(.inter(15, .semibold))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.background)
        .foregroundStyle(.white)
        .task {
            let found = await SongInfo.shared.facts(for: song)
            withAnimation(.easeOut(duration: 0.25)) {
                facts = found
                loading = false
            }
        }
    }

    // MARK: - parts

    private var header: some View {
        HStack(spacing: 14) {
            Artwork(url: song.artworkLarge, corner: 10)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(song.title)
                    .font(.inter(17, .bold))
                    .lineLimit(2)
                Text(song.artist)
                    .font(.inter(14, .medium))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func aboutCard(_ about: String, source: String?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(about)
                .font(.inter(15, .regular))
                .foregroundStyle(Color.white.opacity(0.88))
                .lineSpacing(3)
                .lineLimit(expanded ? nil : 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                if let source {
                    Text("From \(source)")
                        .font(.inter(12, .medium))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                if about.count > 280 {
                    Button(expanded ? "Less" : "More") {
                        Haptics.tap()
                        withAnimation(.easeOut(duration: 0.25)) { expanded.toggle() }
                    }
                    .font(.inter(13, .semibold))
                    .foregroundStyle(.white)
                }
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private func factList(_ facts: SongFacts) -> some View {
        let rows = SongInfoSheet.rows(facts)
        if !rows.isEmpty {
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.0)
                            .font(.inter(14, .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(width: 96, alignment: .leading)
                        Text(row.1)
                            .font(.inter(14, .semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, 11)
                    if index < rows.count - 1 {
                        Divider().overlay(Theme.stroke)
                    }
                }
            }
            .padding(.horizontal, 16)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    @ViewBuilder
    private func links(_ facts: SongFacts) -> some View {
        let all = SongInfoSheet.links(facts)
        if !all.isEmpty {
            HStack(spacing: 10) {
                ForEach(all, id: \.name) { name, link in
                    Button {
                        Haptics.tap()
                        openURL(link)
                    } label: {
                        Label("Open on \(name)", systemImage: "arrow.up.right")
                            .font(.inter(13, .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Theme.surfaceStrong, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// the fact rows that have something to say, in a set order
    private static func rows(_ facts: SongFacts) -> [(String, String)] {
        func list(_ names: [String], _ most: Int) -> String? {
            names.isEmpty ? nil : names.prefix(most).joined(separator: ", ")
        }
        var rows: [(String, String)] = []
        if let released = facts.released { rows.append(("Released", readableDate(released))) }
        if let album = facts.album { rows.append(("Album", album)) }
        if let genres = list(facts.genres, 3) { rows.append(("Genre", genres)) }
        if let label = facts.label { rows.append(("Label", label)) }
        if let writers = list(facts.writers, 6) { rows.append(("Written by", writers)) }
        if let producers = list(facts.producers, 6) { rows.append(("Produced by", producers)) }
        return rows
    }

    private static func links(_ facts: SongFacts) -> [(name: String, link: URL)] {
        var all: [(name: String, link: URL)] = []
        if let link = facts.geniusLink { all.append((name: "Genius", link: link)) }
        if let link = facts.wikipediaLink { all.append((name: "Wikipedia", link: link)) }
        return all
    }

    /// "2014-03-17" → "17 Mar 2014", "2014-03" → "March 2014", "2014" stays
    private static func readableDate(_ text: String) -> String {
        let reader = DateFormatter()
        reader.locale = Locale(identifier: "en_US_POSIX")
        reader.timeZone = TimeZone(identifier: "UTC")
        let writer = DateFormatter()
        writer.timeZone = TimeZone(identifier: "UTC")
        switch text.count {
        case 10:
            reader.dateFormat = "yyyy-MM-dd"
            writer.dateStyle = .medium
        case 7:
            reader.dateFormat = "yyyy-MM"
            writer.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        default:
            return text
        }
        guard let date = reader.date(from: text) else { return text }
        return writer.string(from: date)
    }
}
