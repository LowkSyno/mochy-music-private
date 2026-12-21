import SwiftUI

/// Settings → Playing → Proxy: send YouTube through another server, for countries YouTube Music isn't in and networks
/// that block it. You bring your own (HTTP or SOCKS5, with a login if it needs one), as many as you like; when the one
/// in use stops answering a backup takes over.
struct ProxySettingsView: View {
    @State private var mode = AppProxy.mode
    @State private var editing: ProxyHub.Entry?
    @State private var checking = false
    @State private var confirmReset = false
    @AppStorage(ProxyHub.failoverKey) private var failover = true
    @AppStorage(ProxyHub.directKey) private var direct = true
    @AppStorage(ProxyMeter.limitKey) private var limit = 0
    @AppStorage(ProxyMeter.stopKey) private var stop = false

    private var hub: ProxyHub { ProxyHub.shared }

    var body: some View {
        SettingsPage(title: "Proxy", searchable: false) {
            ProxyRouteCard()
                .padding(.bottom, 18)
            yours
            SettingsGroupCard(label: "What goes through it") {
                VStack(spacing: 8) {
                    ForEach(AppProxy.Mode.allCases) { modeCard($0) }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            SettingsGroupCard(label: "When one stops working", note: direct
                ? "Playing directly means YouTube sees your own connection until a proxy answers again."
                : "With this off, songs wait until a proxy answers again.") {
                SettingsToggleRow(icon: "arrow.triangle.2.circlepath", title: "Switch to a backup",
                                  detail: hub.entries.count > 1 ? "The quickest one that answers" : "Add a second proxy for this", isOn: $failover)
                SettingsToggleRow(icon: "arrow.right", title: "Play directly if none answer", detail: "Goes back by itself", isOn: $direct)
            }
            SettingsGroupCard(label: "Data", note: "Counted on this iPhone: songs, searches and downloads that went through a proxy. Your provider's own number can be a little higher. Music videos don't go through it.") {
                ProxyDataCard(limit: limit)
                SettingsMenuRow(icon: "gauge.with.dots.needle.67percent", title: "Monthly limit", selection: $limit,
                                options: [SettingsOption(label: "None", value: 0)] + [1, 2, 5, 10, 25, 50, 100].map { SettingsOption(label: "\($0) GB", value: $0) })
                if limit > 0 {
                    SettingsToggleRow(icon: "hand.raised", title: "Stop at the limit", detail: "Plays directly until next month", isOn: $stop)
                }
                SettingsButtonRow(icon: "arrow.counterclockwise", title: "Start the count again") { confirmReset = true }
            }
        }
        .sheet(item: $editing) { ProxyEditor(entry: $0) }
        .confirmationDialog("Set the data count back to zero?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Start again", role: .destructive) { hub.resetMeter() }
        }
        .onChange(of: limit) { hub.metered() }
        .onChange(of: stop) { hub.metered() }
        .task {
            hub.metered()
            // fresh numbers when you open the page
            if hub.isOn { await hub.checkAll() }
        }
    }

    private var yours: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Your proxies").font(.inter(15, .bold)).tracking(-0.3).foregroundStyle(Theme.ink)
                Spacer()
                if !hub.entries.isEmpty {
                    Button {
                        checking = true
                        Task {
                            await hub.checkAll()
                            checking = false
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if checking { ProgressView().controlSize(.mini) } else { Image(systemName: "bolt.fill").font(.system(size: 11, weight: .bold)) }
                            Text(checking ? "Testing" : "Test all").font(.inter(13, .bold))
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Theme.ink.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(Pressable(scale: 0.93))
                    .disabled(checking)
                }
            }
            .padding(.horizontal, 4)
            ForEach(hub.entries) { entry in
                ProxyCard(entry: entry) { editing = entry }
            }
            Button {
                Haptics.tap()
                editing = ProxyHub.Entry(name: "", address: "", kind: .http, user: "")
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                    Text(hub.entries.isEmpty ? "Add your first proxy" : "Add another").font(.inter(15, .bold))
                }
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Theme.ink.opacity(0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Pressable(scale: 0.98))
            if hub.entries.isEmpty {
                Text("You need your own: a paid one or a server you run. Free ones from lists are slow, and whoever runs them can see where you connect.")
                    .font(.inter(13, .medium))
                    .foregroundStyle(SettingsLook.path)
                    .padding(.horizontal, 6)
            }
        }
        .padding(.bottom, 20)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: hub.entries)
    }

    private func modeCard(_ option: AppProxy.Mode) -> some View {
        let on = option == mode
        let icon: String, note: String
        switch option {
        case .smart: (icon, note) = ("sparkles", "Search shows the proxy country's results. Songs stay at full speed.")
        case .blocked: (icon, note) = ("lock.open.fill", "Fastest, and uses the least data. Only songs blocked where you are.")
        case .all: (icon, note) = ("globe", "For when YouTube Music doesn't open at all. Uses the most data.")
        }
        return Button {
            Haptics.tick()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { mode = option }
            UserDefaults.standard.set(option.rawValue, forKey: AppProxy.modeKey)
            AppProxy.changed()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(on ? Theme.onInk : Theme.ink)
                    .frame(width: 38, height: 38)
                    .background(on ? Theme.ink : Theme.ink.opacity(0.08), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label).font(.inter(15, .bold)).foregroundStyle(Theme.ink)
                    Text(note).font(.inter(12, .medium)).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(Theme.ink.opacity(on ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.ink.opacity(on ? 0.4 : 0), lineWidth: 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(Pressable(scale: 0.98))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// how a proxy is doing, as a colour and a word
private struct ProxyMood {
    var color: Color
    var word: String

    init(_ health: ProxyHub.Health) {
        switch health {
        case .unknown: color = .gray; word = "Not tested"
        case .checking: color = .gray; word = "Testing"
        case .up(let ms):
            word = "\(ms) ms"
            color = ms < 500 ? .green : ms < 1300 ? .yellow : .orange
        case .down: color = .red; word = "No answer"
        }
    }

    /// "US" → 🇺🇸
    static func flag(_ code: String) -> String {
        String(String.UnicodeScalarView(code.unicodeScalars.compactMap { UnicodeScalar(127_397 + $0.value) }))
    }

    static func country(_ code: String) -> String { Locale(identifier: "en_US").localizedString(forRegionCode: code) ?? code }
}

/// The big card up top: your phone, the proxy and YouTube with the music travelling between them, and the switch.
/// The dots take the way things really go right now: through the proxy, or straight past it while it's resting.
private struct ProxyRouteCard: View {
    @AppStorage(SmoothMode.key) private var smooth = false
    private var hub: ProxyHub { ProxyHub.shared }

    var body: some View {
        let through = hub.isOn && hub.resting.isEmpty
        let mood = ProxyMood(hub.activeHealth)
        let color: Color = !hub.isOn ? .gray : hub.resting.isEmpty ? mood.color : .orange
        VStack(spacing: 16) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: smooth || !hub.isOn)) { context in
                route(at: context.date.timeIntervalSinceReferenceDate, through: through, color: color)
            }
            .frame(height: 118)
            .accessibilityHidden(true)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(headline).font(.inter(21, .heavy)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.7)
                    Text(detail(mood)).font(.inter(13, .medium)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
                }
                Spacer(minLength: 0)
                Button {
                    Haptics.thud()
                    guard hub.active != nil else {
                        Toaster.shared.show("Add a proxy first", icon: "network")
                        return
                    }
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { hub.setOn(!hub.isOn) }
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 23, weight: .heavy))
                        .foregroundStyle(hub.isOn ? Color.black : .white)
                        .frame(width: 62, height: 62)
                        .background(hub.isOn ? Color.white : Color.white.opacity(0.14), in: Circle())
                        .shadow(color: hub.isOn ? color.opacity(0.8) : .clear, radius: 18)
                }
                .buttonStyle(Pressable(scale: 0.88))
                .accessibilityLabel("Proxy")
                .accessibilityValue(hub.isOn ? "On" : "Off")
                .accessibilityAddTraits(.isToggle)
            }
        }
        .padding(18)
        .foregroundStyle(.white)
        .background {
            ZStack {
                Color(white: 0.07)
                RadialGradient(colors: [color.opacity(hub.isOn ? 0.45 : 0.12), .clear], center: UnitPoint(x: 0.5, y: 0.2), startRadius: 0, endRadius: 260)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.12)))
        .animation(.easeInOut(duration: 0.5), value: hub.isOn)
        .animation(.easeInOut(duration: 0.5), value: hub.resting)
    }

    private var headline: String {
        guard hub.isOn, let active = hub.active else { return hub.entries.isEmpty ? "No proxy yet" : "Proxy is off" }
        switch hub.resting {
        case "down": return "Playing directly"
        case "limit": return "Limit reached"
        default: return active.name
        }
    }

    private func detail(_ mood: ProxyMood) -> String {
        guard hub.isOn, let active = hub.active else { return "Everything goes straight to YouTube" }
        switch hub.resting {
        case "down": return "None of your proxies answer. Trying again every minute"
        case "limit": return "This month's data is used up"
        default:
            let place = hub.places[active.id].map { "\(ProxyMood.country($0)) · " } ?? ""
            return place + mood.word
        }
    }

    private func route(at t: Double, through: Bool, color: Color) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let phone = CGPoint(x: 30, y: 78), tube = CGPoint(x: w - 30, y: 78), middle = CGPoint(x: w / 2, y: 30)
            let on = hub.isOn
            Canvas { canvas, _ in
                // up over the proxy, or a flat line straight across
                var line = Path()
                line.move(to: phone)
                if through || !on { line.addQuadCurve(to: tube, control: CGPoint(x: w / 2, y: -18)) } else { line.addLine(to: tube) }
                canvas.stroke(line, with: .color(.white.opacity(0.16)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 7]))
                guard on else { return }
                for i in 0..<5 {
                    let along = (t * 0.32 + Double(i) / 5).truncatingRemainder(dividingBy: 1)
                    guard let spot = line.trimmedPath(from: 0, to: max(along, 0.001)).currentPoint else { continue }
                    // bright in the middle of the trip, gone at both ends
                    let glow = sin(along * .pi)
                    canvas.fill(Path(ellipseIn: CGRect(x: spot.x - 8, y: spot.y - 8, width: 16, height: 16)), with: .color(color.opacity(0.25 * glow)))
                    canvas.fill(Path(ellipseIn: CGRect(x: spot.x - 3.5, y: spot.y - 3.5, width: 7, height: 7)), with: .color(.white.opacity(glow)))
                }
            }
            stop("iphone", name: "You", size: 50).position(x: phone.x, y: phone.y + 8)
            stop("play.fill", name: "YouTube", size: 50).position(x: tube.x, y: tube.y + 8)
            ZStack {
                Circle().fill(Color(white: 0.12))
                Circle().strokeBorder(color, lineWidth: 2)
                if let code = hub.active.flatMap({ hub.places[$0.id] }) {
                    Text(ProxyMood.flag(code)).font(.system(size: 28))
                } else {
                    Image(systemName: "network").font(.system(size: 22, weight: .bold))
                }
            }
            .frame(width: 58, height: 58)
            .opacity(through ? 1 : 0.35)
            .position(middle)
        }
    }

    private func stop(_ icon: String, name: String, size: CGFloat) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .bold))
                .frame(width: size, height: size)
                .background(Color(white: 0.16), in: Circle())
            Text(name).font(.inter(11, .bold)).foregroundStyle(.white.opacity(0.6)).fixedSize()
        }
    }
}

/// one saved proxy: tap to use it, the menu to change, test or remove it
private struct ProxyCard: View {
    let entry: ProxyHub.Entry
    let onEdit: () -> Void
    @State private var asking = false

    private var hub: ProxyHub { ProxyHub.shared }

    var body: some View {
        let on = hub.activeId == entry.id
        let health = hub.health[entry.id] ?? .unknown
        let mood = ProxyMood(health)
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                guard !on else { return }
                hub.use(entry.id)
                Task { await hub.check(entry.id) }
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        Circle().fill(Theme.ink.opacity(0.08))
                        if let code = hub.places[entry.id] {
                            Text(ProxyMood.flag(code)).font(.system(size: 22))
                        } else {
                            Image(systemName: "network").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                        }
                    }
                    .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(entry.name).font(.inter(16, .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                            if on {
                                Text("In use")
                                    .font(.inter(10, .heavy))
                                    .foregroundStyle(Theme.onInk)
                                    .padding(.horizontal, 7)
                                    .frame(height: 18)
                                    .background(Theme.ink, in: Capsule())
                            }
                        }
                        Text("\(entry.kind.label) · \(entry.address)").font(.inter(12, .medium)).foregroundStyle(Theme.muted).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 5) {
                        if health == .checking { ProgressView().controlSize(.mini) } else { Circle().fill(mood.color).frame(width: 7, height: 7) }
                        Text(mood.word).font(.inter(12, .bold)).foregroundStyle(Theme.muted).fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            Menu {
                Button("Change", systemImage: "pencil", action: onEdit)
                Button("Test", systemImage: "bolt") { Task { await hub.check(entry.id) } }
                if case .down(let why) = health { Section("Last test: \(why)") {} }
                Button("Remove", systemImage: "trash", role: .destructive) { asking = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 34, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More for \(entry.name)")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 12)
        .background(SettingsKit.card, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.ink.opacity(on ? 0.45 : 0), lineWidth: 1.5))
        .confirmationDialog("Remove \(entry.name)?", isPresented: $asking, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { withAnimation { hub.remove(entry.id) } }
        }
    }
}

/// this month's data: a ring when there's a limit, and the last two weeks as bars
private struct ProxyDataCard: View {
    let limit: Int
    private var hub: ProxyHub { ProxyHub.shared }

    var body: some View {
        // read here so the card moves along as songs play
        let month = hub.monthBytes
        let days = ProxyMeter.lastDays(14)
        let most = max(days.map(\.bytes).max() ?? 0, 1)
        let part = limit > 0 ? min(Double(month) / (Double(limit) * 1_000_000_000), 1) : 0
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ProxyMeter.text(month)).font(.inter(30, .heavy)).tracking(-1.2).foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                    Text(limit > 0 ? "of \(limit) GB this month" : "this month").font(.inter(13, .medium)).foregroundStyle(Theme.muted)
                }
                Spacer()
                if limit > 0 {
                    ZStack {
                        Circle().stroke(Theme.ink.opacity(0.1), lineWidth: 7)
                        Circle()
                            .trim(from: 0, to: CGFloat(part))
                            .stroke(part >= 1 ? Color.red : part >= 0.8 ? Color.orange : Theme.ink, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(Int(part * 100))%").font(.inter(13, .heavy)).foregroundStyle(Theme.ink)
                    }
                    .frame(width: 62, height: 62)
                }
            }
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(days, id: \.day) { day in
                    let height = CGFloat(Double(day.bytes) / Double(most)) * 54
                    VStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Theme.ink.opacity(day.bytes == 0 ? 0.1 : Calendar.current.isDateInToday(day.day) ? 1 : 0.45))
                            .frame(height: max(height, 4))
                        Text(day.day.formatted(.dateTime.day())).font(.inter(9, .medium)).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.day.formatted(.dateTime.day().month())): \(ProxyMeter.text(day.bytes))")
                }
            }
            .frame(height: 74, alignment: .bottom)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: month)
    }
}

/// adding a proxy or changing one; pasting the link your provider gave you fills everything in
private struct ProxyEditor: View {
    @State var entry: ProxyHub.Entry
    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""
    @State private var password = ""
    @State private var testing = false
    @State private var result: String?
    @State private var worked = false
    @State private var isNew = true

    private var valid: Bool { AppProxy.parse(entry.address) != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(isNew ? "Add a proxy" : "Change proxy").font(.inter(28, .heavy)).tracking(-1.1).padding(.top, 26)
                block {
                    field("link", "Paste a link", text: $pasted, keyboard: .URL)
                }
                Text("Like socks5://name:password@1.2.3.4:1080, or host:port:name:password. It fills in the rest.")
                    .font(.inter(13, .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.horizontal, 6)
                block {
                    field("tag", "Name", text: $entry.name)
                    line
                    field("server.rack", "Address:port", text: $entry.address, keyboard: .URL)
                    line
                    Picker("Type", selection: $entry.kind) {
                        ForEach(AppProxy.Kind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(14)
                }
                block {
                    field("person", "Username, if it has one", text: $entry.user)
                    line
                    HStack(spacing: 14) {
                        Image(systemName: "key").font(.system(size: 15, weight: .semibold)).frame(width: 22).opacity(0.6)
                        SecureField("", text: $password, prompt: Text("Password, if it has one").foregroundColor(.white.opacity(0.4)))
                            .font(.inter(16, .medium))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 54)
                }
                Text("The password stays in this iPhone's Keychain.").font(.inter(13, .medium)).foregroundStyle(.white.opacity(0.55)).padding(.horizontal, 6)
                if let result {
                    Label(result, systemImage: worked ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.inter(14, .bold))
                        .foregroundStyle(worked ? Color.green : Color.red)
                        .padding(.horizontal, 6)
                }
                HStack(spacing: 10) {
                    Button(action: test) {
                        HStack(spacing: 7) {
                            if testing { ProgressView().controlSize(.small).tint(.white) }
                            Text(testing ? "Testing" : "Test")
                        }
                        .font(.inter(16, .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(.white.opacity(0.12), in: Capsule())
                    }
                    Button(action: save) {
                        Text("Save")
                            .font(.inter(16, .heavy))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .background(.white, in: Capsule())
                    }
                }
                .buttonStyle(Pressable(scale: 0.96))
                .disabled(!valid || testing)
                .opacity(valid ? 1 : 0.4)
                .padding(.top, 6)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(.white)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(white: 0.07))
        .darkSheet()
        .onAppear {
            isNew = !ProxyHub.shared.entries.contains { $0.id == entry.id }
            if !isNew { password = ProxyHub.shared.password(of: entry.id) }
        }
        .onChange(of: pasted) { _, text in fill(text) }
    }

    private func block<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var line: some View { Rectangle().fill(.white.opacity(0.08)).frame(height: 1).padding(.leading, 52) }

    private func field(_ icon: String, _ prompt: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 22).opacity(0.6)
            TextField("", text: text, prompt: Text(prompt).foregroundColor(.white.opacity(0.4)))
                .font(.inter(16, .medium))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
        }
        .padding(.horizontal, 16)
        .frame(height: 54)
    }

    private func fill(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // many providers hand out host:port:name:password
        let parts = clean.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        if !clean.contains("://"), !clean.contains("@"), parts.count == 4, UInt16(parts[1]) != nil {
            entry.address = "\(parts[0]):\(parts[1])"
            entry.user = parts[2]
            password = parts[3]
        } else if clean.contains("://") || clean.contains("@"), let link = AppProxy.link(clean) {
            entry.address = link.address
            if let kind = link.kind { entry.kind = kind }
            if let user = link.user { entry.user = user }
            if let secret = link.password { password = secret }
        } else {
            return
        }
        pasted = ""
        result = nil
        Haptics.success()
    }

    private func test() {
        guard let spot = AppProxy.parse(entry.address) else { return }
        testing = true
        result = nil
        let config = AppProxy.Config(host: spot.host, port: spot.port, kind: entry.kind, user: entry.user, password: password)
        Task {
            let outcome = await AppProxy.check(config)
            let country = await AppProxy.country(of: config)
            testing = false
            switch outcome {
            case .success(let ms):
                worked = true
                let place = country.map { ", from \(ProxyMood.country($0))" } ?? ""
                result = "It works\(place). \(ms) ms\(ms > 1300 ? ", which is slow" : "")"
                Haptics.success()
            case .failure(let error):
                worked = false
                result = error.localizedDescription
                Haptics.thud()
            }
        }
    }

    private func save() {
        entry.name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.address = entry.address.trimmingCharacters(in: .whitespacesAndNewlines)
        if entry.name.isEmpty { entry.name = "Proxy \(ProxyHub.shared.entries.count + (isNew ? 1 : 0))" }
        ProxyHub.shared.save(entry, password: password)
        Haptics.success()
        dismiss()
    }
}
