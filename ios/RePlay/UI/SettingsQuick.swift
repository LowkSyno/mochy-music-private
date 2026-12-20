import SwiftUI

/// Settings → Quick controls: the switches people flip most, as Control Center style tiles right on the first page
struct SettingsQuickControls: View {
    @AppStorage(SmoothMode.key) private var smooth = false
    @AppStorage(YouTube.bestQualityKey) private var best = true
    @AppStorage(LiveLyrics.settingKey) private var liveLyrics = false
    @AppStorage(AppProxy.onKey) private var proxyOn = false
    @AppStorage(AppProxy.addressKey) private var proxyAddress = ""

    private var proxyReady: Bool { AppProxy.parse(proxyAddress) != nil }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            tile(icon: "sparkles", title: "Best quality", detail: best ? "Highest bitrate" : "Saves data", on: best) {
                best.toggle()
            }
            tile(icon: "network", title: "Proxy",
                 detail: proxyReady ? (proxyOn ? AppProxy.mode.label : "Off") : "Not set up",
                 on: proxyOn && proxyReady) {
                guard proxyReady else {
                    Toaster.shared.show("Set up your proxy first", detail: "Audio stuff → Where you listen → Proxy", icon: "network")
                    return
                }
                proxyOn.toggle()
                AppProxy.changed()
            }
            tile(icon: "music.note.list", title: "Live lyrics", detail: liveLyrics ? "On the Lock Screen" : "Off", on: liveLyrics) {
                liveLyrics.toggle()
                LiveLyrics.shared.settingChanged()
            }
            tile(icon: "tortoise.fill", title: "Smooth mode", detail: smooth ? "Fewer effects" : "Every effect on", on: smooth) {
                smooth.toggle()
            }
        }
    }

    private func tile(icon: String, title: String, detail: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tick()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { action() }
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(on ? Theme.background : Theme.ink)
                    .frame(width: 40, height: 40)
                    .background(on ? Theme.ink : SettingsLook.iconCircle, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.inter(15, .bold))
                        .tracking(-0.4)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Text(detail)
                        .font(.inter(12, .medium))
                        .foregroundStyle(SettingsLook.path)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(SettingsLook.tile))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Theme.ink.opacity(on ? 0.35 : 0), lineWidth: 1.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(Pressable(scale: 0.96))
        .accessibilityValue(on ? "On" : "Off")
    }
}
