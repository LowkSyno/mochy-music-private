import SwiftUI
import WebKit

/// Settings → Integrations → YouTube Music: sign in so YouTube stops the "not a bot" check, or sign out.
struct YouTubeAccountCard: View {
    @State private var signingIn = false
    @State private var confirmSignOut = false

    private var account: YouTubeAccount { YouTubeAccount.shared }

    var body: some View {
        SettingsGroupCard(label: "YouTube Music", note: account.signedIn
                          ? "Re:Play keeps only YouTube's sign-in cookies, in the Keychain on this phone, and only uses them when YouTube asks to confirm you're not a bot. Signing out wipes them."
                          : "Optional. Sign in if songs keep failing with \"confirm you're not a bot\". Heads up: Google doesn't love sign-ins from other apps, so use a spare account if you're worried.") {
            if account.signedIn {
                SettingsValueRow(icon: "person.crop.circle", title: "Signed in", value: account.name ?? "YouTube Music")
                SettingsButtonRow(icon: "rectangle.portrait.and.arrow.right", title: "Sign out of YouTube Music", tint: .red,
                                  action: { confirmSignOut = true })
            } else {
                SettingsButtonRow(icon: "person.badge.key", title: "Sign in to YouTube Music", detail: "Fixes the bot check",
                                  action: { signingIn = true }) {
                    SettingsChevron()
                }
            }
        }
        .sheet(isPresented: $signingIn) { YouTubeSignInSheet().darkSheet() }
        .confirmationDialog("Sign out of YouTube Music?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) {
                account.signOut()
                Toaster.shared.show("Signed out of YouTube Music", icon: "checkmark.circle.fill")
            }
        } message: {
            Text("Songs keep playing signed out, like before.")
        }
    }
}

/// Google's own sign-in page, inside the app
struct YouTubeSignInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var finishing = false

    var body: some View {
        NavigationStack {
            ZStack {
                YouTubeSignInPage(finishing: $finishing) { worked in
                    if worked {
                        Toaster.shared.show("YouTube Music is linked", icon: "checkmark.circle.fill")
                        dismiss()
                    } else {
                        Toaster.shared.show("That sign-in didn't work", detail: "Try again", icon: "exclamationmark.circle.fill")
                    }
                }
                .ignoresSafeArea(edges: .bottom)
                if finishing {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().tint(.white)
                        Text("Linking YouTube Music…")
                            .font(.inter(15, .semibold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .navigationTitle("Sign in to YouTube Music")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

/// The web page itself. It keeps nothing on disk: once Google sends you back to music.youtube.com signed in, the
/// youtube.com cookies go to the Keychain and the page closes.
struct YouTubeSignInPage: UIViewRepresentable {
    @Binding var finishing: Bool
    let done: (Bool) -> Void

    static let signIn = URL(string: "https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmusic.youtube.com")!
    /// plain iPhone Safari; Google turns away sign-ins from pages that don't look like a browser
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"

    /// which signed-in account the page is on, from YouTube Music's own page settings
    private static let sessionIndex = "(function(){try{var v=window.ytcfg&&ytcfg.get?ytcfg.get('SESSION_INDEX'):null;return v===undefined||v===null?'':String(v);}catch(e){return '';}})()"

    func makeCoordinator() -> Coordinator { Coordinator(page: self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.mediaTypesRequiringUserActionForPlayback = .all
        let web = WKWebView(frame: .zero, configuration: config)
        web.customUserAgent = Self.userAgent
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        context.coordinator.web = web
        web.load(URLRequest(url: Self.signIn))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.page = self
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.stopLoading()
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var page: YouTubeSignInPage
        weak var web: WKWebView?
        private var busy = false
        private var finished = false

        init(page: YouTubeSignInPage) {
            self.page = page
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard webView.url?.host == "music.youtube.com" else { return }
            finish()
        }

        // sign-in buttons that open a new window load in this page instead
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
            return nil
        }

        private func finish() {
            guard !busy, !finished, let web else { return }
            let store = web.configuration.websiteDataStore
            busy = true
            Task {
                let cookie = YouTubeAuth.cookieHeader(from: await store.httpCookieStore.allCookies())
                guard YouTubeAuth.sapisid(in: cookie) != nil else {
                    // on YouTube Music but not signed in yet
                    busy = false
                    return
                }
                let index = (try? await web.evaluateJavaScript(YouTubeSignInPage.sessionIndex)) as? String
                let authUser = index.flatMap { $0.isEmpty || !$0.allSatisfy(\.isNumber) ? nil : $0 }
                page.finishing = true
                let worked = await YouTubeAccount.shared.finishSignIn(cookie: cookie, authUser: authUser)
                page.finishing = false
                busy = false
                finished = worked
                page.done(worked)
            }
        }
    }
}
