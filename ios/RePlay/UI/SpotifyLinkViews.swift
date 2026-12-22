import SwiftUI
import WebKit

/// Settings → Integrations → Spotify: sign in for Spotify Canvas, switch it off, or sign out.
struct SpotifyLinkCard: View {
    @State private var signingIn = false
    @State private var importing = false
    @State private var confirmSignOut = false

    private var link: SpotifyLink { SpotifyLink.shared }

    var body: some View {
        SettingsGroupCard(label: "Spotify", note: link.signedIn
                          ? "Re:Play keeps only Spotify's sign-in cookie, in the Keychain on this phone. It's used for Canvas loops and for reading the playlists you bring over, nothing else. Signing out wipes it."
                          : "Optional. Sign in to bring your playlists and Liked Songs over, and for Spotify Canvas, the looping videos behind songs. A free account works. No keys or developer account needed.") {
            if link.signedIn {
                SettingsValueRow(icon: "person.crop.circle", title: "Signed in", value: link.name ?? "Spotify")
                SettingsToggleRow(icon: "play.rectangle.on.rectangle", title: "Spotify Canvas", detail: "Looping videos in the player",
                                  isOn: Binding(get: { link.canvasOn }, set: { link.setCanvas($0) }))
                SettingsButtonRow(icon: "square.and.arrow.down", title: "Bring my playlists over", detail: "Pick as many as you want",
                                  action: { importing = true }) {
                    SettingsChevron()
                }
                SettingsButtonRow(icon: "rectangle.portrait.and.arrow.right", title: "Sign out of Spotify", tint: .red,
                                  action: { confirmSignOut = true })
            } else {
                SettingsButtonRow(icon: "person.badge.key", title: "Sign in to Spotify", detail: "For your playlists and Canvas",
                                  action: { signingIn = true }) {
                    SettingsChevron()
                }
            }
        }
        .sheet(isPresented: $signingIn) { SpotifySignInSheet().darkSheet() }
        .sheet(isPresented: $importing) { PlaylistImportSheet(start: .spotify).darkSheet() }
        .confirmationDialog("Sign out of Spotify?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                link.signOut()
                Toaster.shared.show("Signed out of Spotify", icon: "checkmark.circle.fill")
            }
        } message: {
            Text("Spotify Canvas stops until you sign in again. Playlists you brought over stay.")
        }
    }
}

/// Spotify's own sign-in page, inside the app
struct SpotifySignInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var finishing = false
    /// the page starts over as the desktop site, for when the phone one stays blank
    @State private var desktop = false
    @State private var round = 0

    var body: some View {
        NavigationStack {
            ZStack {
                SpotifySignInPage(finishing: $finishing, desktop: desktop) { worked in
                    if worked {
                        Toaster.shared.show("Spotify is linked", detail: "Your playlists and Canvas are ready", icon: "checkmark.circle.fill")
                        dismiss()
                    } else {
                        Toaster.shared.show("That sign-in didn't work", detail: "Try again, with email or phone", icon: "exclamationmark.circle.fill")
                    }
                }
                .id(round)
                .ignoresSafeArea(edges: .bottom)
                if finishing {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().tint(.white)
                        Text("Linking Spotify…")
                            .font(.inter(15, .semibold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .navigationTitle("Sign in to Spotify")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Load it again", systemImage: "arrow.clockwise") { round += 1 }
                        Button(desktop ? "Use the phone page" : "Use the desktop page", systemImage: desktop ? "iphone" : "desktopcomputer") {
                            desktop.toggle()
                            round += 1
                        }
                    } label: {
                        Text("Blank?")
                    }
                    .disabled(finishing)
                }
            }
        }
    }
}

/// The web page itself. It keeps nothing on disk: once Spotify hands the page a signed-in pass, the sign-in cookie goes to
/// the Keychain and the page closes.
struct SpotifySignInPage: UIViewRepresentable {
    @Binding var finishing: Bool
    var desktop = false
    let done: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(page: self) }

    func makeUIView(context: Context) -> WKWebView {
        let store = WKWebsiteDataStore.nonPersistent()
        // sized from the start: Spotify's page lays itself out once, and at zero height it stays blank
        let web = WKWebView(frame: UIScreen.main.bounds, configuration: SpotifyWeb.configuration(store: store, handler: context.coordinator))
        web.customUserAgent = desktop ? SpotifyWeb.userAgent : SpotifyWeb.signInUserAgent
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        context.coordinator.web = web
        web.load(URLRequest(url: SpotifyWeb.signIn))
        context.coordinator.keepLooking()
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.page = self
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        coordinator.stopLooking()
        web.stopLoading()
        web.configuration.userContentController.removeScriptMessageHandler(forName: SpotifyWeb.messageName)
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
        var page: SpotifySignInPage
        weak var web: WKWebView?
        private var busy = false
        private var finished = false

        init(page: SpotifySignInPage) {
            self.page = page
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let session = SpotifyWeb.session(from: message), !session.anonymous else { return }
            finish(with: session)
        }

        private var watch: Task<Void, Never>?
        private var arrived: Date?
        /// a cookie Spotify didn't accept isn't tried over and over
        private var refused: String?

        /// Spotify can finish a sign-in on its account page, or without loading a new page at all, so the page is looked
        /// at every moment instead of waiting for one certain page
        func keepLooking() {
            watch = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(1200))
                    guard let self, !self.finished else { return }
                    guard SpotifyWeb.afterSignIn(self.web?.url) else {
                        self.arrived = nil
                        continue
                    }
                    // a few seconds for the web player to hand over its pass, else the cookie is checked without it
                    let since = self.arrived ?? Date()
                    self.arrived = since
                    if Date().timeIntervalSince(since) > 5 { self.finish(with: nil) }
                }
            }
        }

        func stopLooking() { watch?.cancel() }

        private var reloads = 0

        /// a page that loads but shows nothing gets one more go, so a blank white sheet doesn't just sit there
        private func reloadIfBlank(_ webView: WKWebView) {
            Task { [weak self, weak webView] in
                try? await Task.sleep(for: .seconds(5))
                guard let self, let webView, !self.finished, self.reloads < 2 else { return }
                let text = try? await webView.evaluateJavaScript("document.body ? document.body.innerText.length : 0")
                if (text as? Int ?? 0) == 0 {
                    self.reloads += 1
                    AppLog.note("spotify sign-in: page came up blank, loading it again")
                    webView.load(URLRequest(url: SpotifyWeb.signIn))
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            reloadIfBlank(webView)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            reloadIfBlank(webView)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.load(URLRequest(url: SpotifyWeb.signIn))
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if webView.url?.host == "accounts.spotify.com" { reloadIfBlank(webView) }
        }

        // sign-in buttons that open a new window load in this page instead
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
            return nil
        }

        private func finish(with session: SpotifyWeb.Session?) {
            guard !busy, !finished, let store = web?.configuration.websiteDataStore else { return }
            busy = true
            Task {
                let cookies = await store.httpCookieStore.allCookies()
                let cookie = cookies.first { $0.name == "sp_dc" && $0.domain.hasSuffix("spotify.com") }?.value
                guard let cookie, !cookie.isEmpty, cookie != refused else {
                    // not signed in yet (still on the sign-in page, or Spotify's pass came before the cookie)
                    busy = false
                    return
                }
                page.finishing = true
                let worked = await SpotifyLink.shared.finishSignIn(cookie: cookie, session: session)
                page.finishing = false
                busy = false
                finished = worked
                if !worked { refused = cookie }
                page.done(worked)
            }
        }
    }
}
