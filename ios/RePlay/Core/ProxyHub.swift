import Foundation
import Observation

/// How much data has gone through your proxy, by day, counted on this phone (paid proxies charge by the gigabyte).
/// It counts songs, searches and downloads as they arrive; the small extras of every connection aren't in it, so your
/// proxy's own page can say a little more.
enum ProxyMeter {
    static let daysKey = "rp.proxy.days"
    /// this month's limit in GB, 0 for none
    static let limitKey = "rp.proxy.limitGB"
    /// stop using the proxy once the limit is reached
    static let stopKey = "rp.proxy.stopAtLimit"

    private static let lock = NSLock()
    private static var waiting = 0
    private static var written = Date.distantPast

    static func add(_ bytes: Int) {
        lock.lock()
        waiting += bytes
        // kept in hand and written now and then: a song arrives in hundreds of little pieces
        let due = waiting > 400_000 || Date().timeIntervalSince(written) > 5
        if due { write() }
        lock.unlock()
        if due { Task { @MainActor in ProxyHub.shared.metered() } }
    }

    /// only with the lock held
    private static func write() {
        var days = stored
        days[key(Date()), default: 0] += waiting
        waiting = 0
        written = Date()
        for old in days.keys.sorted().dropLast(62) { days[old] = nil }
        UserDefaults.standard.set(days, forKey: daysKey)
    }

    private static var stored: [String: Int] {
        UserDefaults.standard.dictionary(forKey: daysKey) as? [String: Int] ?? [:]
    }

    static func key(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static var thisMonth: Int {
        let month = String(key(Date()).prefix(7))
        return stored.filter { $0.key.hasPrefix(month) }.values.reduce(0, +)
    }

    /// the last days, oldest first
    static func lastDays(_ count: Int) -> [(day: Date, bytes: Int)] {
        let days = stored
        return (0..<count).reversed().compactMap { back in
            Calendar.current.date(byAdding: .day, value: -back, to: Date()).map { ($0, days[key($0)] ?? 0) }
        }
    }

    static func reset() {
        lock.lock()
        waiting = 0
        UserDefaults.standard.removeObject(forKey: daysKey)
        lock.unlock()
    }

    static func text(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .decimal)
    }
}

/// Proxy 2.0: every proxy you've saved, how each is doing, and what happens when the one in use dies. A backup takes
/// over by itself; with none left it can go straight to YouTube until one answers again.
@MainActor
@Observable
final class ProxyHub {
    static let shared = ProxyHub()

    struct Entry: Codable, Hashable, Identifiable {
        var id = UUID().uuidString
        var name: String
        var address: String
        var kind: AppProxy.Kind
        var user: String
    }

    enum Health: Equatable {
        case unknown, checking
        case up(Int)
        case down(String)
    }

    private static let listKey = "rp.proxy.list"
    private static let activeKey = "rp.proxy.active"
    private static let placesKey = "rp.proxy.places"
    static let failoverKey = "rp.proxy.failover"
    static let directKey = "rp.proxy.directWhenDown"

    private(set) var entries: [Entry] = []
    private(set) var activeId: String?
    private(set) var health: [String: Health] = [:]
    /// the country each one comes out in, "US"
    private(set) var places: [String: String] = [:]
    private(set) var isOn = false
    /// why it's going straight out right now: "", "down" or "limit"
    private(set) var resting = ""
    private(set) var monthBytes = 0

    @ObservationIgnored private var rescue: Task<Bool, Never>?
    @ObservationIgnored private var comeback: Task<Void, Never>?
    @ObservationIgnored private var lastGood = Date.distantPast

    var active: Entry? { entries.first { $0.id == activeId } }
    var activeHealth: Health { activeId.flatMap { health[$0] } ?? .unknown }

    var limitGB: Int { UserDefaults.standard.integer(forKey: ProxyMeter.limitKey) }
    private var failover: Bool { UserDefaults.standard.object(forKey: Self.failoverKey) as? Bool ?? true }
    private var directWhenDown: Bool { UserDefaults.standard.object(forKey: Self.directKey) as? Bool ?? true }

    /// one line for the settings rows
    var summary: String {
        guard isOn, active != nil else { return "Off" }
        switch resting {
        case "down": return "None answer, playing directly"
        case "limit": return "Data limit reached, playing directly"
        default: return AppProxy.mode.short
        }
    }

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Self.listKey), let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        }
        activeId = defaults.string(forKey: Self.activeKey)
        places = defaults.dictionary(forKey: Self.placesKey) as? [String: String] ?? [:]
        // the one proxy from before there was a list becomes the first on it
        if entries.isEmpty, let old = AppProxy.saved() {
            let entry = Entry(name: "My proxy", address: defaults.string(forKey: AppProxy.addressKey) ?? "", kind: old.kind, user: old.user)
            ProxyKeychain.save(old.password, account: entry.id)
            entries = [entry]
            activeId = entry.id
            store()
        }
        isOn = defaults.bool(forKey: AppProxy.onKey) && active != nil
        // a fresh start gives every proxy a fresh chance
        rest("")
        metered()
    }

    // MARK: - your list

    private func store() {
        let defaults = UserDefaults.standard
        if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: Self.listKey) }
        defaults.set(activeId, forKey: Self.activeKey)
    }

    func password(of id: String) -> String { ProxyKeychain.read(account: id) ?? "" }

    func config(of entry: Entry) -> AppProxy.Config? {
        guard let spot = AppProxy.parse(entry.address) else { return nil }
        return AppProxy.Config(host: spot.host, port: spot.port, kind: entry.kind, user: entry.user, password: password(of: entry.id))
    }

    /// adds a proxy or changes one; the first one you add is used straight away
    func save(_ entry: Entry, password: String) {
        ProxyKeychain.save(password, account: entry.id)
        if let at = entries.firstIndex(where: { $0.id == entry.id }) { entries[at] = entry } else { entries.append(entry) }
        health[entry.id] = .unknown
        places[entry.id] = nil
        if active == nil || activeId == entry.id { use(entry.id) } else { store() }
        Task { await check(entry.id) }
    }

    func remove(_ id: String) {
        ProxyKeychain.delete(account: id)
        entries.removeAll { $0.id == id }
        health[id] = nil
        places[id] = nil
        if activeId == id {
            activeId = nil
            if let next = entries.first {
                use(next.id)
            } else {
                setOn(false)
                UserDefaults.standard.removeObject(forKey: AppProxy.addressKey)
                ProxyKeychain.delete()
            }
        }
        store()
    }

    /// makes this the one everything goes through
    func use(_ id: String) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        activeId = id
        store()
        let defaults = UserDefaults.standard
        defaults.set(entry.address, forKey: AppProxy.addressKey)
        defaults.set(entry.kind.rawValue, forKey: AppProxy.kindKey)
        defaults.set(entry.user, forKey: AppProxy.userKey)
        ProxyKeychain.save(password(of: id))
        lastGood = .distantPast
        if resting == "down" { rest("") }
        AppProxy.changed()
    }

    func setOn(_ on: Bool) {
        isOn = on && active != nil
        UserDefaults.standard.set(isOn, forKey: AppProxy.onKey)
        rest("")
        metered()
        AppProxy.changed()
        if isOn, let activeId { Task { await check(activeId) } }
    }

    // MARK: - is it alive

    /// tests one: how quick it is and the country it comes out in
    @discardableResult
    func check(_ id: String) async -> Bool {
        guard let entry = entries.first(where: { $0.id == id }), let config = config(of: entry) else { return false }
        health[id] = .checking
        let answer = await AppProxy.check(config, patience: 8)
        guard entries.contains(where: { $0.id == id }) else { return false }
        switch answer {
        case .success(let ms):
            health[id] = .up(ms)
            if id == activeId { lastGood = Date() }
            if places[id] == nil, let country = await AppProxy.country(of: config) {
                places[id] = country
                UserDefaults.standard.set(places, forKey: Self.placesKey)
            }
            return true
        case .failure(let error):
            health[id] = .down(error.localizedDescription)
            return false
        }
    }

    func checkAll() async {
        let ids = entries.map(\.id)
        await withTaskGroup(of: Void.self) { group in
            for id in ids { group.addTask { await self.check(id) } }
        }
    }

    func appCameForward() {
        metered()
        guard isOn, let activeId, Date().timeIntervalSince(lastGood) > 300 else { return }
        Task {
            if resting == "down" { await tryAgain() } else if !(await check(activeId)) { _ = await trouble() }
        }
    }

    /// Something sent through the proxy failed. Finds out whether the proxy is to blame and, if it is, moves on to a
    /// backup or straight out. True when the way out changed, so it's worth asking again.
    func trouble() async -> Bool {
        guard isOn, resting.isEmpty else { return false }
        // several songs and searches can fail at once; they all wait for the same answer
        if let rescue { return await rescue.value }
        guard Date().timeIntervalSince(lastGood) > 8 else { return false }
        let task = Task { await self.findAnotherWay() }
        rescue = task
        let changed = await task.value
        rescue = nil
        return changed
    }

    private func findAnotherWay() async -> Bool {
        guard let dead = activeId else { return false }
        if await check(dead) { return false }
        // no internet at all isn't the proxy's fault
        guard case .success = await AppProxy.check(nil, patience: 5) else {
            AppLog.note("proxy: no internet, nothing to switch to")
            return false
        }
        // maybe you switched it yourself while this was looking
        guard isOn, activeId == dead else { return true }
        if failover, let backup = await quickest(besides: dead) {
            use(backup.id)
            lastGood = Date()
            AppLog.note("proxy: the one in use stopped answering, a backup took over")
            Toaster.shared.show("Switched to \(backup.name)", detail: "Your other proxy stopped answering", icon: "arrow.triangle.2.circlepath")
            return true
        }
        guard directWhenDown else { return false }
        rest("down")
        AppProxy.changed()
        AppLog.note("proxy: none answers, going straight out for now")
        Toaster.shared.show("Your proxy isn't answering", detail: "Playing directly until it's back", icon: "network.slash")
        waitForComeback()
        return true
    }

    private func quickest(besides dead: String?) async -> Entry? {
        let others = entries.filter { $0.id != dead }
        await withTaskGroup(of: Void.self) { group in
            for entry in others { group.addTask { await self.check(entry.id) } }
        }
        func speed(_ entry: Entry) -> Int {
            if case .up(let ms) = health[entry.id] { return ms }
            return .max
        }
        return others.filter { speed($0) < .max }.min { speed($0) < speed($1) }
    }

    /// while it goes straight out: asks every minute whether one is back
    private func waitForComeback() {
        comeback?.cancel()
        comeback = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled, let self, self.resting == "down" else { return }
                await self.tryAgain()
            }
        }
    }

    private func tryAgain() async {
        guard isOn, resting == "down", let id = activeId else { return }
        var back: Entry?
        if await check(id) { back = active } else if failover { back = await quickest(besides: id) }
        guard let back, isOn, resting == "down" else { return }
        use(back.id)
        lastGood = Date()
        Toaster.shared.show("\(back.name) is back", icon: "network")
    }

    private func rest(_ why: String) {
        resting = why
        UserDefaults.standard.set(why, forKey: AppProxy.resting)
        if why != "down" { comeback?.cancel() }
    }

    // MARK: - data

    /// new numbers on the meter: warns at 80% and at the limit (once a month each), and rests the proxy if you asked for that
    func metered() {
        monthBytes = ProxyMeter.thisMonth
        let limit = Double(limitGB) * 1_000_000_000
        let used = limit > 0 ? Double(monthBytes) / limit : 0
        let stop = UserDefaults.standard.bool(forKey: ProxyMeter.stopKey)
        if resting == "limit", used < 1 || !stop {
            rest("")
            AppProxy.changed()
        }
        guard isOn, used >= 0.8 else { return }
        if used >= 1, stop, resting != "limit" {
            rest("limit")
            AppProxy.changed()
        }
        let mark = "\(ProxyMeter.key(Date()).prefix(7))-\(limitGB)-\(used >= 1 ? 100 : 80)"
        guard UserDefaults.standard.string(forKey: "rp.proxy.warned") != mark else { return }
        UserDefaults.standard.set(mark, forKey: "rp.proxy.warned")
        Toaster.shared.show(used >= 1 ? "Proxy data used up" : "80% of your proxy data used",
                            detail: used >= 1 ? (stop ? "Playing directly until next month" : "It keeps going, your proxy may charge more")
                                : "\(ProxyMeter.text(monthBytes)) of \(limitGB) GB this month",
                            icon: "gauge.with.dots.needle.67percent")
    }

    func resetMeter() {
        ProxyMeter.reset()
        UserDefaults.standard.removeObject(forKey: "rp.proxy.warned")
        metered()
    }
}
