import SwiftUI

/// Settings → Lock Screen → Canvas check: why the Lock Screen cover is moving or not, in plain words
struct LockCanvasCheckView: View {
    private var canvas: LockCanvas { LockCanvas.shared }
    @State private var refresh = 0

    var body: some View {
        SettingsPage(title: "Canvas check", searchable: false) {
            VStack(alignment: .leading, spacing: 8) {
                let checks = canvas.checks
                let bad = checks.filter { !$0.ok }.count
                Image(systemName: bad == 0 ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(bad == 0 ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color.orange))
                    .symbolEffect(.bounce, value: refresh)
                Text(bad == 0 ? "All good" : "\(bad) thing\(bad == 1 ? "" : "s") stopping it")
                    .font(.inter(26, .bold))
                    .tracking(-1)
                    .foregroundStyle(Theme.ink)
                Text("Last song: \(canvas.lastNote)")
                    .font(.inter(14, .medium))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(Theme.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, 20)
            .id(refresh)
            SettingsGroupCard(note: "The Lock Screen only moves for songs with a canvas (an Apple Music moving cover, or a Spotify or Tidal canvas). iOS only lets Re:Play cut it to shape while the app is open, so the song playing when you lock the phone moves from the next song on if it wasn't ready.") {
                ForEach(canvas.checks) { check in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: check.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(check.ok ? Color.green : Color.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(check.title).font(.inter(15, .semibold)).foregroundStyle(Theme.ink)
                            Text(check.detail).font(.inter(13, .medium)).foregroundStyle(Theme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
            }
            SettingsGroupCard {
                SettingsButtonRow(icon: "arrow.clockwise", title: "Check again", action: { refresh += 1 })
            }
        }
    }
}
