import SwiftUI
import UIKit
import WebKit

/// Settings → Integrations → Apple Music: sign in to bring your library over, or sign out.
struct AppleMusicLinkCard: View {
    @State private var signingIn = false
    @State private var importing = false
    @State private var confirmSignOut = false

    private var link: AppleMusicLink { AppleMusicLink.shared }
    private var trial: AppleMusicTry { AppleMusicTry.shared }

    var body: some View {
        SettingsGroupCard(label: "Apple Music", note: link.signedIn
                          ? "Re:Play keeps only Apple Music's pass, in the Keychain on this phone, and only reads your playlists and songs. Signing out wipes it."
                          : "Optional. Sign in to bring your Apple Music playlists and library over. Songs still play from YouTube Music, since Apple doesn't let other apps play its files.") {
            if link.signedIn {
                SettingsValueRow(icon: "person.crop.circle", title: "Signed in", value: link.region ?? "Apple Music")
                SettingsButtonRow(icon: "square.and.arrow.down", title: "Bring my playlists over", detail: "Pick as many as you want",
                                  action: { importing = true }) {
                    SettingsChevron()
                }
                SettingsButtonRow(icon: "rectangle.portrait.and.arrow.right", title: "Sign out of Apple Music", tint: .red,
                                  action: { confirmSignOut = true })
            } else {
                SettingsButtonRow(icon: "person.badge.key", title: "Sign in to Apple Music", detail: "To bring your library over",
                                  action: { signingIn = true }) {
                    SettingsChevron()
                }
            }
            SettingsButtonRow(icon: "waveform", title: trial.running ? "Trying…" : "Test Apple Music playback",
                              detail: trial.answer ?? "Needs your own subscription. Plays a few seconds of one song, to see if lossless can come to Re:Play",
                              action: { Task { await trial.run() } })
                .disabled(trial.running)
        }
        .sheet(isPresented: $signingIn) { AppleMusicSignInSheet().darkSheet() }
        .sheet(isPresented: $importing) { PlaylistImportSheet(start: .appleMusic).darkSheet() }
        .confirmationDialog("Sign out of Apple Music?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                link.signOut()
                Toaster.shared.show("Signed out of Apple Music", icon: "checkmark.circle.fill")
            }
        } message: {
            Text("Playlists you already brought over stay in your library.")
        }
    }
}

/// Apple Music's own page, inside the app, with a button that opens Apple's sign-in straight away
struct AppleMusicSignInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var page = AppleMusicSignInModel()

    var body: some View {
        NavigationStack {
            ZStack {
                AppleMusicSignInPage(model: page)
                    .ignoresSafeArea(edges: .bottom)
                if page.finishing {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().tint(.white)
                        Text("Linking Apple Music…")
                            .font(.inter(15, .semibold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !page.popupOpen, !page.finishing { signInBar }
            }
            .navigationTitle("Sign in to Apple Music")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(page.popupOpen ? "Back" : "Cancel") {
                        if page.popupOpen { page.closePopup() } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { page.reload() } label: { Image(systemName: "arrow.clockwise") }
                        .accessibilityLabel("Load the page again")
                }
            }
        }
        .onChange(of: page.linked) { _, linked in
            guard linked else { return }
            Toaster.shared.show("Apple Music is linked", icon: "checkmark.circle.fill")
            dismiss()
        }
    }

    private var signInBar: some View {
        VStack(spacing: 8) {
            Button {
                Haptics.tap()
                page.openSignIn()
            } label: {
                Text("Open Apple's sign-in")
                    .font(.inter(16, .bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(Pressable(scale: 0.97))
            Text(page.hint ?? "Or tap Sign In on Apple's page above. This closes by itself once you're in.")
                .font(.inter(12, .medium))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .background(Theme.night.ignoresSafeArea())
    }
}

/// Runs the page: opens Apple's sign-in window over it, and looks every moment whether Apple has handed out a pass.
@MainActor @Observable
final class AppleMusicSignInModel: NSObject, WKNavigationDelegate, WKUIDelegate {
    private(set) var finishing = false
    private(set) var linked = false
    private(set) var popupOpen = false
    private(set) var hint: String?

    @ObservationIgnored private weak var stage: UIView?
    @ObservationIgnored private var web: WKWebView?
    @ObservationIgnored private var popup: WKWebView?
    @ObservationIgnored private var watch: Task<Void, Never>?
    /// a pass Apple didn't accept isn't tried over and over
    @ObservationIgnored private var refused = Set<String>()

    private static let home = URL(string: "https://music.apple.com/")!
    /// the full web player; Apple shows an iPhone a page that only offers its own app
    private static let desktop = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Safari/605.1.15"
    /// the pass, from the page's own player once you're signed in
    private static let probe = "(function(){try{var m=window.MusicKit&&MusicKit.getInstance&&MusicKit.getInstance();return (m&&m.musicUserToken)?String(m.musicUserToken):'';}catch(e){return '';}})()"
    private static let authorize = "(function(){try{var m=window.MusicKit&&MusicKit.getInstance&&MusicKit.getInstance();if(!m)return false;var p=m.authorize();if(p&&p.catch)p.catch(function(){});return true;}catch(e){return false;}})()"

    func start(in stage: UIView) {
        guard web == nil else { return }
        self.stage = stage
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        let web = WKWebView(frame: UIScreen.main.bounds, configuration: config)
        web.customUserAgent = Self.desktop
        web.allowsBackForwardNavigationGestures = true
        place(web)
        self.web = web
        web.load(URLRequest(url: Self.home))
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1200))
                guard let self, !self.linked else { return }
                await self.look()
            }
        }
    }

    func stop() {
        watch?.cancel()
        watch = nil
        popup?.stopLoading()
        popup = nil
        web?.stopLoading()
        web = nil
    }

    func reload() {
        closePopup()
        hint = nil
        web?.load(URLRequest(url: Self.home))
    }

    func openSignIn() {
        Task {
            let opened = (try? await web?.evaluateJavaScript(Self.authorize)) as? Bool ?? false
            hint = opened ? nil : "Apple's page is still loading. Give it a few seconds and tap again."
        }
    }

    func closePopup() {
        popup?.stopLoading()
        popup?.removeFromSuperview()
        popup = nil
        popupOpen = false
    }

    private func place(_ view: WKWebView) {
        guard let stage else { return }
        view.navigationDelegate = self
        view.uiDelegate = self
        view.frame = stage.bounds.isEmpty ? UIScreen.main.bounds : stage.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        stage.addSubview(view)
    }

    /// only Apple Music's own page is asked, never the sign-in window
    private func look() async {
        guard !finishing, let web, web.url?.host == "music.apple.com" else { return }
        var pass = (try? await web.evaluateJavaScript(Self.probe)) as? String ?? ""
        if pass.count < 20 {
            let cookies = await web.configuration.websiteDataStore.httpCookieStore.allCookies()
            pass = cookies.first { $0.name == "media-user-token" && $0.domain.hasSuffix("music.apple.com") }?.value ?? ""
            pass = pass.removingPercentEncoding ?? pass
        }
        guard pass.count >= 20, !refused.contains(pass) else { return }
        finishing = true
        let worked = await AppleMusicLink.shared.finishSignIn(pass: pass)
        finishing = false
        if worked {
            linked = true
        } else {
            refused.insert(pass)
            hint = "That sign-in didn't go through. Load the page again and try once more."
        }
    }

    // MARK: the web view's questions

    /// Apple's sign-in opens a window that reports back to the page, so it has to be a real second window on top
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        closePopup()
        let window = WKWebView(frame: webView.bounds, configuration: configuration)
        // the sign-in window itself fits a phone
        window.customUserAgent = SpotifyWeb.signInUserAgent
        place(window)
        popup = window
        popupOpen = true
        return window
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView === popup { closePopup() }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView === web { reload() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard webView === web, (error as NSError).code != NSURLErrorCancelled else { return }
        hint = "Couldn't reach Apple Music. Check your internet, then load the page again."
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        // stay on the web page instead of jumping to the Music app or the App Store
        let scheme = navigationAction.request.url?.scheme?.lowercased() ?? ""
        guard ["https", "about", "blob", "data"].contains(scheme) else { return .cancel }
        // "allow, but don't hand the link to another app"
        return WKNavigationActionPolicy(rawValue: WKNavigationActionPolicy.allow.rawValue + 2) ?? .allow
    }
}

/// the box the page and Apple's sign-in window sit in
private struct AppleMusicSignInPage: UIViewRepresentable {
    let model: AppleMusicSignInModel

    func makeCoordinator() -> AppleMusicSignInModel { model }

    func makeUIView(context: Context) -> UIView {
        let stage = UIView(frame: UIScreen.main.bounds)
        stage.backgroundColor = .white
        stage.overrideUserInterfaceStyle = .light
        model.start(in: stage)
        return stage
    }

    func updateUIView(_ stage: UIView, context: Context) {}

    static func dismantleUIView(_ stage: UIView, coordinator: AppleMusicSignInModel) {
        coordinator.stop()
    }
}
