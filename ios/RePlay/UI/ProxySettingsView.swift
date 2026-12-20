import SwiftUI

/// Settings → Playing → Proxy, like Android's: send YouTube through another server, for countries YouTube Music isn't
/// in and networks that block it. You bring your own proxy (HTTP or SOCKS5, with a login if it needs one).
struct ProxySettingsView: View {
    @AppStorage(AppProxy.onKey) private var on = false
    @AppStorage(AppProxy.addressKey) private var address = ""
    @AppStorage(AppProxy.kindKey) private var kindName = AppProxy.Kind.http.rawValue
    @AppStorage(AppProxy.userKey) private var user = ""
    @State private var mode = AppProxy.mode
    @State private var pasted = ""
    @State private var password = ProxyKeychain.read() ?? ""
    @State private var checking = false
    @State private var result: String?
    @State private var worked = false

    private var kind: Binding<AppProxy.Kind> {
        Binding(get: { AppProxy.Kind(rawValue: kindName) ?? .http }, set: { kindName = $0.rawValue })
    }

    private var modeNote: String {
        switch mode {
        case .smart: return "Best of both: search shows everything from the proxy's country, while songs play straight from YouTube at full speed. Only a song blocked where you live goes through the proxy."
        case .blocked: return "Fastest: everything comes straight from YouTube, and only a song that's blocked in your country goes through the proxy."
        case .all: return "Search, Home and every song go through the proxy. Use this only when YouTube Music doesn't open at all where you are. A slow proxy means slow songs."
        }
    }

    private var valid: Bool { AppProxy.parse(address) != nil }

    var body: some View {
        SettingsPage(title: "Proxy", searchable: false) {
            SettingsGroupCard(note: "Sends YouTube through another server, for when YouTube Music isn't in your country or your network blocks it. You need your own proxy: a paid one or your own server. Music videos skip it.") {
                SettingsToggleRow(icon: "network", title: "Use a proxy",
                                  detail: valid ? nil : "Add the address first",
                                  isOn: Binding(get: { on && valid }, set: { on = $0 && valid; AppProxy.changed() }))
            }
            SettingsGroupCard(label: "What goes through it", note: modeNote) {
                SettingsMenuRow(icon: "arrow.triangle.branch", title: "Use it for", selection: Binding(
                    get: { mode },
                    set: { mode = $0; UserDefaults.standard.set($0.rawValue, forKey: AppProxy.modeKey); AppProxy.changed() }
                ), options: AppProxy.Mode.allCases.map { SettingsOption(label: $0.label, value: $0) })
            }
            SettingsGroupCard(label: "Quick setup", note: "Paste the link your proxy gave you, like socks5://name:password@1.2.3.4:1080. The address, type and login fill in by themselves.") {
                fieldRow("Paste a link", text: $pasted, prompt: "socks5:// or http://", keyboard: .URL)
            }
            SettingsGroupCard(label: "Server") {
                field("Address", text: $address, prompt: "1.2.3.4:8080", keyboard: .URL)
                SettingsMenuRow(icon: "point.3.connected.trianglepath.dotted", title: "Type", selection: kind,
                                options: AppProxy.Kind.allCases.map { SettingsOption(label: $0.label, value: $0) })
            }
            SettingsGroupCard(label: "Login", note: "Only if your proxy asks for one. The password stays in this iPhone's Keychain.") {
                field("Username", text: $user, prompt: "Optional", keyboard: .default)
                secureField
            }
            SettingsGroupCard(note: result) {
                SettingsButtonRow(icon: "checkmark.shield", title: checking ? "Checking…" : "Check the proxy", action: check) {
                    if checking {
                        ProgressView().controlSize(.small)
                    } else if result != nil {
                        Image(systemName: worked ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(worked ? Color.green : Color.red)
                    }
                }
                .disabled(!valid || checking)
            }
        }
        .onChange(of: pasted) { _, text in
            guard let link = AppProxy.link(text) else { return }
            address = link.address
            if let kind = link.kind { kindName = kind.rawValue }
            if let name = link.user { user = name }
            if let secret = link.password { password = secret }
            pasted = ""
            Haptics.tap()
        }
        .onChange(of: address) { _, _ in saved() }
        .onChange(of: kindName) { _, _ in saved() }
        .onChange(of: user) { _, _ in saved() }
        .onChange(of: password) { _, new in
            ProxyKeychain.save(new)
            saved()
        }
    }

    /// any change: the app reconnects on its next request, and the last check no longer counts
    private func saved() {
        if !valid { on = false }
        AppProxy.changed()
        result = nil
    }

    private func check() {
        guard let config = AppProxy.saved() else { return }
        checking = true
        result = nil
        Task {
            let outcome = await AppProxy.check(config)
            checking = false
            switch outcome {
            case .success(let ms):
                worked = true
                result = ms < 400 ? "It works, and it's quick: \(ms) ms." : ms < 1200 ? "It works: \(ms) ms. Songs may take a moment longer to start." : "It works, but it's slow (\(ms) ms). Smart mode keeps songs fast."
            case .failure(let error):
                worked = false
                result = "That didn't work: \(error.localizedDescription)"
            }
        }
    }

    private func field(_ title: String, text: Binding<String>, prompt: String, keyboard: UIKeyboardType) -> some View {
        SettingsSearchable(words: [title]) { fieldRow(title, text: text, prompt: prompt, keyboard: keyboard) }
    }

    private func fieldRow(_ title: String, text: Binding<String>, prompt: String, keyboard: UIKeyboardType) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.inter(16, .semibold))
                .foregroundStyle(Theme.ink)
            TextField("", text: text, prompt: Text(prompt).foregroundColor(Theme.muted))
                .font(.inter(16))
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var secureField: some View {
        SettingsSearchable(words: ["Password"]) { secureRow }
    }

    private var secureRow: some View {
        HStack(spacing: 12) {
            Text("Password")
                .font(.inter(16, .semibold))
                .foregroundStyle(Theme.ink)
            SecureField("", text: $password, prompt: Text("Optional").foregroundColor(Theme.muted))
                .font(.inter(16))
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }
}
