import SwiftUI

/// queues you saved to come back to later; kept on this phone only
@MainActor
@Observable
final class SavedQueues {
    static let shared = SavedQueues()

    struct Entry: Codable, Identifiable {
        var id = UUID()
        var name: String
        var date: Date
        var songs: [Song]
    }

    private(set) var all: [Entry] = []
    private let key = "rp.savedQueues"

    private init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([Entry].self, from: data) {
            all = list
        }
    }

    func save(_ songs: [Song]) {
        guard !songs.isEmpty else { return }
        let name = songs.first.map { "\($0.title) + \(songs.count - 1) more" } ?? "Queue"
        all.insert(Entry(name: name, date: Date(), songs: Array(songs.prefix(200))), at: 0)
        if all.count > 20 { all.removeLast(all.count - 20) }
        store()
        Haptics.success()
        Toaster.shared.show("Queue saved", detail: name, icon: "tray.and.arrow.down")
    }

    func delete(_ entry: Entry) {
        all.removeAll { $0.id == entry.id }
        store()
    }

    private func store() {
        if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: key) }
    }
}

/// the "Saved queues" submenu in the queue page
struct SavedQueuesMenu: View {
    private var saved: SavedQueues { SavedQueues.shared }
    var body: some View {
        Menu {
            if saved.all.isEmpty {
                Text("No saved queues yet")
            }
            ForEach(saved.all) { entry in
                Menu(entry.name) {
                    Button { Player.shared.playSaved(entry.songs) } label: { Label("Play", systemImage: "play.fill") }
                    Button(role: .destructive) { saved.delete(entry) } label: { Label("Delete", systemImage: "trash") }
                }
            }
        } label: {
            Label("Saved queues", systemImage: "tray.full")
        }
    }
}
