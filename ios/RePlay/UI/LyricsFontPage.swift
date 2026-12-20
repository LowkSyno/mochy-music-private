import SwiftUI
import UniformTypeIdentifiers

// Act 2 on iPhone, like Android's LyricsFontSheet.kt: Settings → Playback → Lyrics font. The app's own font, the
// built-in title fonts, or one added from Files, each shown singing a line so you see it before you pick it.

struct LyricsFontPage: View {
    @AppStorage(LyricsFont.key) private var picked = ""
    @State private var importing = false

    private var fonts: ReFonts { ReFonts.shared }
    private static let sample = "I can hear the music in the dark"

    var body: some View {
        SettingsPage(title: "Lyrics font", searchable: false) {
            // the line as it'll be sung, in whatever is picked right now
            Text(Self.sample)
                .font(fonts.font(picked, size: 30) ?? .inter(30, .bold))
                .tracking(picked.isEmpty ? -1.2 : 0)
                .foregroundStyle(.white)
                .lineLimit(3)
                .frame(maxWidth: .infinity, minHeight: 130, alignment: .leading)
                .padding(22)
                .background(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.2, green: 0.12, blue: 0.3), Color(red: 0.08, green: 0.08, blue: 0.12)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .animation(.easeInOut(duration: 0.2), value: picked)
                .padding(.bottom, 20)

            SettingsGroupCard(label: "Built in") {
                row(key: "", name: "App", font: .inter(20, .bold))
                ForEach(TitleFont.allCases) { f in
                    row(key: f.rawValue, name: f.label, font: f.font(20))
                }
            }
            SettingsGroupCard(label: "Your fonts", note: "Add a .ttf or .otf from Files. Albums you dress up in the ReEditor can use it too.") {
                ForEach(fonts.added) { f in
                    row(key: f.key, name: f.name, font: .custom(f.postScript, size: 20))
                        .contextMenu {
                            Button(role: .destructive) {
                                if picked == f.key { picked = "" }
                                fonts.remove(f)
                            } label: { Label("Remove font", systemImage: "trash") }
                        }
                }
                Button {
                    importing = true
                } label: {
                    SettingsRowLayout(icon: "plus", title: "Add from Files") { EmptyView() }
                }
                .buttonStyle(SettingsRowPress())
            }
            Text("An album you dressed up with its own lyrics font sings in that one instead.")
                .font(.inter(13, .medium))
                .foregroundStyle(SettingsLook.path)
                .padding(.horizontal, 4)
                .padding(.bottom, 24)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.font, UTType(filenameExtension: "ttf") ?? .data, UTType(filenameExtension: "otf") ?? .data]) { result in
            guard case .success(let url) = result else { return }
            if let problem = fonts.add(from: url) {
                Toaster.shared.show("Font not added", detail: problem, icon: "textformat")
            } else {
                Toaster.shared.show("Font added", icon: "checkmark.circle.fill")
            }
        }
    }

    private func row(key: String, name: String, font: Font) -> some View {
        Button {
            Haptics.tap()
            picked = key
        } label: {
            HStack(spacing: 12) {
                Text("Aa")
                    .font(font)
                    .foregroundStyle(Theme.ink)
                    .frame(width: 52, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.ink.opacity(0.08)))
                Text(name)
                    .font(.inter(16, .semibold))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 0)
                if picked == key {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.ink)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(SettingsRowPress())
    }
}
