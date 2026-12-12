import SwiftUI

/// Friends tab: start a listen together room, join one with a code, or see the room you're in.
struct ListenTogetherCard: View {
    @State private var askingCode = false
    @State private var code = ""

    private var room: ListenTogether { ListenTogether.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let session = room.session {
                if session.hosting {
                    hosting(session)
                } else {
                    guest(session)
                }
            } else {
                idle
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [Theme.accent.opacity(0.22), Theme.accent2.opacity(0.10)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.accent.opacity(0.25)))
        .padding(.horizontal, 20)
        .alert("Join a room", isPresented: $askingCode) {
            TextField("Room code", text: $code)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Join") { join(code) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Type the code your friend sees on their screen.")
        }
    }

    private var idle: some View {
        VStack(alignment: .leading, spacing: 14) {
            header(icon: "person.2.wave.2.fill", title: "Listen together", detail: "Start a room and everyone who joins hears what you play, at the same moment. Works with Android friends too.")
            HStack(spacing: 10) {
                Button {
                    Task { await room.host() }
                } label: {
                    Pill(title: "Start a room", icon: "dot.radiowaves.left.and.right", iconColor: .black, filled: true)
                }
                Button {
                    code = ""
                    askingCode = true
                } label: {
                    Pill(title: "Join with a code", icon: "number")
                }
            }
            .buttonStyle(Pressable())
            .disabled(room.busy)
        }
    }

    private func hosting(_ session: ListenTogether.Session) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            header(icon: "dot.radiowaves.left.and.right", title: "You're hosting",
                   detail: session.listeners == 0 ? "Share the code, friends hear what you play" : "\(session.listeners) listening with you")
            Text(session.code)
                .font(.system(size: 34, weight: .heavy, design: .rounded).monospaced())
                .tracking(4)
                .foregroundStyle(Theme.gradient)
                .textSelection(.enabled)
            HStack(spacing: 10) {
                ShareLink(item: "Listen with me on Re:Play 🎧 room code \(session.code)\nreplay://jam/\(session.code)") {
                    Pill(title: "Share", icon: "square.and.arrow.up", iconColor: .black, filled: true)
                }
                Button { room.leave() } label: {
                    Pill(title: "End room", icon: "xmark")
                }
            }
            .buttonStyle(Pressable())
        }
    }

    private func guest(_ session: ListenTogether.Session) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            header(icon: "headphones", title: session.hostName.isEmpty ? "In room \(session.code)" : "Listening with \(session.hostName)",
                   detail: session.nowPlaying.map { "\($0.title) · \($0.artist)" } ?? "Waiting for the host to play something")
            Button { room.leave() } label: {
                Pill(title: "Leave room", icon: "rectangle.portrait.and.arrow.right")
            }
            .buttonStyle(Pressable())
        }
    }

    private func header(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.inter(.headline))
                .foregroundStyle(.black.opacity(0.8))
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.gradient))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.inter(.headline))
                Text(detail).font(.inter(.subheadline)).foregroundStyle(Theme.muted).lineLimit(2)
            }
        }
    }

    private func join(_ input: String) {
        Task {
            if let problem = await room.join(input) {
                Toaster.shared.show("Couldn't join", detail: problem, icon: "person.2.slash")
            }
        }
    }
}

/// "Join" on a friend who's hosting a room.
struct JoinRoomButton: View {
    let code: String

    var body: some View {
        Button {
            Task {
                if let problem = await ListenTogether.shared.join(code) {
                    Toaster.shared.show("Couldn't join", detail: problem, icon: "person.2.slash")
                }
            }
        } label: {
            Label("Join", systemImage: "person.2.wave.2.fill")
                .font(.inter(.footnote, .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Theme.gradient, in: Capsule())
                .foregroundStyle(.black)
        }
        .buttonStyle(Pressable(scale: 0.9))
    }
}
