import SwiftUI

/// Home's "describe a vibe" pill, styled like Mochy's search field: tap it to make a playlist from words.
struct VibeBar: View {
    @State private var open = false

    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Text("Describe a vibe…")
                    .font(.inter(15, .medium))
                    .tracking(-0.3)
                    .foregroundStyle(Color(red: 0x77 / 255, green: 0x77 / 255, blue: 0x7D / 255))
                Spacer(minLength: 6)
                if OnDeviceAI.isReady {
                    AlbumChip(text: "Apple Intelligence", icon: "apple.intelligence")
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(Capsule().fill(Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x16 / 255)))
            .contentShape(Capsule())
        }
        .buttonStyle(Pressable(scale: 0.98))
        .accessibilityLabel("Make a playlist from a vibe")
        .sheet(isPresented: $open) {
            VibeSheet()
                .presentationDetents([.medium, .large])
                .presentationBackground(Theme.background)
                .presentationCornerRadius(32)
        }
    }
}

/// Type a mood, get a playlist: Apple Intelligence picks songs you have and songs it knows, then the
/// DJ introduces it. Without Apple Intelligence it's made from search.
struct VibeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var ask = ""
    @State private var making = false
    @State private var problem: String?
    @FocusState private var focused: Bool

    private static let ideas = [
        "sad drive at 2am", "gym hype", "sunday morning coffee", "main character walk",
        "rainy day study", "summer night with friends", "getting ready to go out", "heartbreak but make it dance",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(Color.white.opacity(0.25)).frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
            Text("Describe a vibe")
                .font(.inter(30, .bold))
                .tracking(-1.8)
                .padding(.top, 22)
            Text(OnDeviceAI.isReady
                 ? "Your DJ makes a playlist for it, with songs you have and ones you'll love. Made on your iPhone."
                 : "Your DJ makes a playlist for it from YouTube Music.")
                .font(.inter(13, .medium))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.top, 6)

            field.padding(.top, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Self.ideas, id: \.self) { idea in
                        Button {
                            ask = idea
                            Haptics.tap()
                        } label: {
                            Text(idea)
                                .font(.inter(13, .semibold))
                                .tracking(-0.26)
                                .foregroundStyle(.white.opacity(ask == idea ? 1 : 0.75))
                                .padding(.horizontal, 13)
                                .frame(height: 34)
                                .background(Capsule().fill(Color.white.opacity(ask == idea ? 0.18 : 0.08)))
                                .overlay(Capsule().stroke(Color.white.opacity(0.10), lineWidth: 1))
                        }
                        .buttonStyle(Pressable())
                    }
                }
            }
            .scrollClipDisabled()
            .padding(.top, 14)

            if let problem {
                Text(problem)
                    .font(.inter(13, .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.top, 16)
                    .transition(.opacity)
            }

            Spacer(minLength: 20)
            makeButton
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
        .animation(.easeOut(duration: 0.2), value: problem)
        .onAppear { focused = true }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            TextField("", text: $ask, prompt: Text("sad drive at 2am…").foregroundStyle(Color(red: 0x77 / 255, green: 0x77 / 255, blue: 0x7D / 255)))
                .font(.inter(15, .medium))
                .tracking(-0.3)
                .submitLabel(.go)
                .focused($focused)
                .onSubmit { make() }
            if !ask.isEmpty {
                Button { ask = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 50)
        .background(Capsule().fill(focused ? Color(red: 0x1E / 255, green: 0x1E / 255, blue: 0x21 / 255) : Color(red: 0x14 / 255, green: 0x14 / 255, blue: 0x16 / 255)))
        .animation(.easeOut(duration: 0.2), value: focused)
    }

    private var makeButton: some View {
        let ready = !ask.trimmingCharacters(in: .whitespaces).isEmpty && !making
        return Button(action: make) {
            HStack(spacing: 8) {
                if making {
                    ProgressView().tint(Theme.pillInk)
                    Text("Your DJ is digging…")
                } else {
                    Image(systemName: "play.fill").font(.system(size: 15, weight: .semibold))
                    Text("Make it")
                }
            }
            .font(.inter(16, .bold))
            .tracking(-0.8)
            .foregroundStyle(Theme.pillInk)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Capsule().fill(Theme.pillFill.opacity(ready || making ? 1 : 0.45)))
        }
        .buttonStyle(Pressable(scale: 0.97))
        .disabled(!ready)
    }

    private func make() {
        let words = ask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, !making else { return }
        focused = false
        making = true
        problem = nil
        Task {
            defer { making = false }
            do {
                let library = Library.shared
                var mine: [Song] = []
                var seen = Set<String>()
                for song in library.liked + library.recent where seen.insert(song.id).inserted { mine.append(song) }
                let vibe = try await OnDeviceAI.vibe(words, from: mine)
                DJ.shared.startVibe(vibe)
                Toaster.shared.show(vibe.name, detail: "\(vibe.songs.count) songs for \(words)", icon: "sparkles")
                dismiss()
            } catch {
                Haptics.tap()
                problem = error.localizedDescription
            }
        }
    }
}
