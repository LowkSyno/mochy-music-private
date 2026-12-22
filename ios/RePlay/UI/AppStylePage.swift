import SwiftUI

/// Settings → Customisation → App style: the two looks side by side to take one whole, then a switch for each part.
struct AppStylePage: View {
    private var style: AppStyle { AppStyle.shared }

    static var summary: String {
        switch AppStyle.shared.whole {
        case .some(true): return "Simple"
        case .some(false): return "Re:Play"
        case .none: return "A mix of both"
        }
    }

    var body: some View {
        SettingsPage(title: "App style", highlight: nil) {
            SettingsSearchable(words: ["App style", "Simple", "Re:Play"]) {
                VStack(spacing: 14) {
                    HStack(alignment: .top, spacing: 16) {
                        choice(simple: false)
                        choice(simple: true)
                    }
                    if style.whole == nil {
                        Text("A mix of both: some parts are simple, some aren't")
                            .font(.inter(13, .medium))
                            .foregroundStyle(SettingsLook.path)
                    }
                }
                .padding(.bottom, 26)
            }
            SettingsGroupCard(label: "Simple for each part") {
                ForEach(AppStyle.Area.allCases) { area in
                    SettingsToggleRow(icon: area.icon, title: area.title, detail: area.note, isOn: binding(area))
                }
            }
        }
    }

    private func binding(_ area: AppStyle.Area) -> Binding<Bool> {
        Binding(get: { AppStyle.shared.isSimple(area) },
                set: { on in withAnimation(.easeInOut(duration: 0.25)) { AppStyle.shared.set(area, simple: on) } })
    }

    private func choice(simple: Bool) -> some View {
        let on = style.whole == simple
        return Button {
            Haptics.thud()
            withAnimation(.easeInOut(duration: 0.3)) { AppStyle.shared.setAll(simple: simple) }
        } label: {
            VStack(spacing: 10) {
                LookPhone(simple: simple)
                    .frame(maxWidth: 132)
                    .padding(6)
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .strokeBorder(Theme.ink.opacity(on ? 0.9 : 0), lineWidth: 2)
                    }
                HStack(spacing: 6) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 15, weight: .semibold))
                    Text(simple ? "Simple" : "Re:Play").font(.inter(16, .bold))
                }
                .foregroundStyle(Theme.ink)
                Text(simple ? "Plain, flat and quick to read" : "Big cards, moving colours and glass")
                    .font(.inter(12, .medium))
                    .foregroundStyle(SettingsLook.path)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(Pressable(scale: 0.97))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(simple ? "Simple" : "Re:Play")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
