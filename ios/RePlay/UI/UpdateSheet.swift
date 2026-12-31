import SwiftUI

/// "A new Re:Play is out": what's new, and the app that installs it.
struct UpdateSheet: View {
    @Environment(\.dismiss) private var dismiss
    private var update: AppUpdate { AppUpdate.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "arrow.down.app.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.top, 30)
            Text("Re:Play \(update.found?.version ?? "") is out")
                .font(.inter(26, .heavy))
                .tracking(-0.8)
                .foregroundStyle(Theme.ink)
                .padding(.top, 14)
            ScrollView {
                Text(update.found?.notes ?? "")
                    .font(.inter(15, .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 14)
            }
            VStack(spacing: 10) {
                ForEach(AppUpdate.Store.allCases, id: \.self) { store in
                    choice("Update with \(store.name)", strong: store == .sidestore) { update.install(with: store) }
                }
                choice("Download the file", strong: false) { update.download() }
                Text("Installs over the app you have, so your songs and playlists stay.")
                    .font(.inter(12, .medium))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                Button("Later") { dismiss() }
                    .font(.inter(15, .semibold))
                    .foregroundStyle(Theme.muted)
                    .padding(.vertical, 8)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 10)
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .top) { ToastView() }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func choice(_ title: String, strong: Bool, _ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Text(title)
                .font(.inter(16, .bold))
                .foregroundStyle(strong ? Theme.background : Theme.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(strong ? Theme.ink : Theme.surfaceStrong))
        }
        .buttonStyle(Pressable(scale: 0.97))
    }
}
