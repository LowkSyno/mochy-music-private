import SwiftUI

/// The Mochy-logo tab, laid out like the Android app's profile page: a greeting and your ID card,
/// your listening time, "What you want to do?" tiles, then the app's version and where it comes from.
struct ProfileView: View {
    @State private var greeting = ProfileView.greetings.randomElement() ?? "Hello again"
    @State private var showReport = false
    @State private var showAbout = false

    private var social: Social { Social.shared }
    private var library: Library { Library.shared }

    static let greetings = ["Hello again", "Hey", "Welcome back", "Good to see you"]

    /// Mochy's card grey, #131313
    static let card = Color(red: 0x13 / 255, green: 0x13 / 255, blue: 0x13 / 255)

    private var name: String { social.me?.name ?? "there" }

    // TEMP, goes with the screenshot hook below
    @State private var tempOpenSettings = UserDefaults.standard.string(forKey: "rpTab") == "friends"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                VStack(alignment: .leading, spacing: 0) {
                    NavigationLink { StatsView() } label: { listeningCard }
                        .buttonStyle(Pressable(scale: 0.98))
                        .padding(.top, 22)

                    SectionHeading(text: "What you want to do?")
                    HStack(spacing: 12) {
                        NavigationLink { SettingsView() } label: {
                            ActionTile(label: "Open settings", icon: "gearshape.fill")
                        }
                        NavigationLink { StatsView() } label: {
                            ActionTile(label: "Listening stats", icon: "chart.bar.fill")
                        }
                    }
                    .buttonStyle(Pressable(scale: 0.96))

                    SectionHeading(text: "mochy stuff")
                    VStack(spacing: 12) {
                        VersionCard()
                        Button { showAbout = true } label: { creditsCard }
                            .buttonStyle(Pressable(scale: 0.98))
                        HStack(spacing: 12) {
                            Link(destination: URL(string: "https://github.com/realidkroo/mochy-music")!) {
                                ShapeTile(label: "Support the\nproject", shape: .star, tint: Color(red: 0x3A / 255, green: 0x35 / 255, blue: 0x22 / 255))
                            }
                            Button { showReport = true } label: {
                                ShapeTile(label: "Send the dev\na note", shape: .triangle, tint: Color(red: 0x28 / 255, green: 0x2F / 255, blue: 0x37 / 255))
                            }
                        }
                        .buttonStyle(Pressable(scale: 0.96))
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .scrollIndicators(.hidden)
        .contentMargins(.bottom, 20, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showReport) { ReportSheet() }
        .sheet(isPresented: $showAbout) { AboutSheet() }
        // TEMP screenshot check of the new Settings page: the friends shot opens it
        .navigationDestination(isPresented: $tempOpenSettings) { SettingsView() }
    }

    // MARK: - the top: logo, settings, greeting and the ID card on a darker sheet

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image("navLogo")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .foregroundStyle(.white)
                Spacer()
            }
            .padding(.top, 8)

            Text("\(greeting), \(name)!")
                .font(.inter(23, .bold))
                .tracking(-0.6)
                .foregroundStyle(.white)
                .lineLimit(2)
                .padding(.top, 24)

            NavigationLink { SettingsGroupPage(group: .profile) } label: {
                IdCard(name: name, id: profileId, joined: Self.joinedText)
            }
            .buttonStyle(Pressable(scale: 0.98))
            .padding(.top, 20)

            Image(systemName: "chevron.down")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white.opacity(0.35))
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
                .padding(.bottom, 14)
        }
        .padding(.horizontal, 20)
        .background(alignment: .top) {
            ZStack(alignment: .topTrailing) {
                UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous)
                    .fill(Color(white: 0.085))
                // a giant faint word down the side, like the Android sheet's watermark
                Text("RE:PLAY")
                    .font(.inter(150, .black))
                    .tracking(-8)
                    .foregroundStyle(.white.opacity(0.04))
                    .fixedSize()
                    .rotationEffect(.degrees(90))
                    .frame(width: 170)
                    .offset(x: 40, y: 120)
            }
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous))
            .ignoresSafeArea(edges: .top)
        }
    }

    /// the friend code once you've signed in, otherwise a number made for this phone
    private var profileId: String {
        if let code = social.me?.friendCode { return code.replacingOccurrences(of: "RP-", with: "") }
        let key = "rp.localProfileId"
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let fresh = String((0..<11).map { _ in "0123456789".randomElement()! })
        UserDefaults.standard.set(fresh, forKey: key)
        return fresh
    }

    /// the day you first opened this page, like Android's "joined at"
    private static var joinedText: String {
        let key = "rp.joinedAt"
        let date: Date
        if let saved = UserDefaults.standard.object(forKey: key) as? Date {
            date = saved
        } else {
            date = Date()
            UserDefaults.standard.set(date, forKey: key)
        }
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    // MARK: - listening time

    private var totalMinutes: Int { (0..<6).reduce(0) { $0 + library.minutes(weeksAgo: $1) } }

    private var listeningCard: some View {
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                bigFigure("\(hours)", unit: "h")
                Rectangle()
                    .fill(Color.white.opacity(0.25))
                    .frame(width: 1.5, height: 46)
                    .padding(.horizontal, 16)
                bigFigure(String(format: "%02d", minutes), unit: "m")
                Spacer(minLength: 8)
                Text("Total Listening\ntime")
                    .font(.system(size: 13, weight: .regular, design: .monospaced))
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(.white.opacity(0.7))
            }
            Rectangle()
                .fill(Color.white.opacity(0.1))
                .frame(height: 1)
                .padding(.vertical, 16)
            Text("View Stats  >")
                .font(.inter(14, .semibold))
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Self.card))
    }

    private func bigFigure(_ number: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(number).font(.inter(52, .bold)).tracking(-2.4)
            Text(unit).font(.inter(22, .bold))
        }
        .foregroundStyle(.white)
    }

    // MARK: - credits

    private var creditsCard: some View {
        HStack(spacing: 14) {
            ZStack(alignment: .leading) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(Color(white: 0.22 + Double(i) * 0.08))
                        .overlay(Image(systemName: "person.fill").font(.system(size: 13)).foregroundStyle(.white.opacity(0.8)))
                        .overlay(Circle().strokeBorder(Self.card, lineWidth: 1.5))
                        .frame(width: 30, height: 30)
                        .offset(x: CGFloat(i) * 13)
                }
            }
            .frame(width: 56, height: 30, alignment: .leading)
            Text("App info & cool contributors")
                .font(.inter(15, .bold))
                .tracking(-0.4)
                .foregroundStyle(.white)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Self.card))
    }
}

/// "What you want to do?", "mochy stuff"
private struct SectionHeading: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.inter(20, .bold))
            .tracking(-0.5)
            .foregroundStyle(Color(red: 0xD6 / 255, green: 0xD6 / 255, blue: 0xD6 / 255))
            .padding(.leading, 2)
            .padding(.top, 28)
            .padding(.bottom, 14)
    }
}

/// a 114pt tile with an icon at the top and a label at the bottom
private struct ActionTile: View {
    let label: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Color(red: 0xD8 / 255, green: 0xD8 / 255, blue: 0xD8 / 255))
            Spacer(minLength: 0)
            Text(label)
                .font(.inter(16, .semibold))
                .tracking(-0.3)
                .foregroundStyle(Color(red: 0xEA / 255, green: 0xEA / 255, blue: 0xEA / 255))
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 114, maxHeight: 114, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(ProfileView.card))
    }
}

/// a 112pt tile with a big soft shape behind its label
private struct ShapeTile: View {
    enum Kind { case star, triangle }
    let label: String
    let shape: Kind
    let tint: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            ProfileView.card
            Group {
                switch shape {
                case .star:
                    Image(systemName: "star.fill").font(.system(size: 120))
                case .triangle:
                    Image(systemName: "triangle.fill").font(.system(size: 110))
                }
            }
            .foregroundStyle(tint)
            .rotationEffect(.degrees(shape == .star ? 14 : -12))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .offset(x: 30, y: 34)
            Text(label)
                .font(.inter(16, .bold))
                .tracking(-0.3)
                .foregroundStyle(Color(red: 0xEA / 255, green: 0xEA / 255, blue: 0xEA / 255))
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
        }
        .frame(maxWidth: .infinity, minHeight: 112, maxHeight: 112)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// the version as a big number, with its first digit as a giant faint watermark
private struct VersionCard: View {
    private var short: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0" }
    private var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1" }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ProfileView.card
            Text(String(short.prefix(1)))
                .font(.inter(190, .black))
                .tracking(-10)
                .foregroundStyle(.white.opacity(0.055))
                .fixedSize()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .offset(x: -10, y: 20)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Image("navLogo")
                        .renderingMode(.template)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 16, height: 17.5)
                    Text("version").font(.inter(15, .semibold)).tracking(-0.2)
                }
                .foregroundStyle(Color(red: 0xA0 / 255, green: 0xA0 / 255, blue: 0xA0 / 255))
                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text(short)
                        .font(.inter(44, .heavy))
                        .tracking(-1.9)
                        .foregroundStyle(.white)
                    Text("/\(short).\(build)")
                        .font(.system(size: 12.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(Color(red: 0xB0 / 255, green: 0xB0 / 255, blue: 0xB0 / 255))
                }
                .padding(.top, 18)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
        }
        .frame(height: 140)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// the profile ID card: your picture, name and the day you joined, with the card's owner down the side
private struct IdCard: View {
    let name: String
    let id: String
    let joined: String

    private var social: Social { Social.shared }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(white: 0.16))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.white.opacity(0.06), lineWidth: 1))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text("PROFILE USR#\(id)")
                    Image(systemName: "pencil")
                }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 12)
                HStack(spacing: 16) {
                    if let me = social.me {
                        Avatar(name: me.name, data: social.avatars[me.id], size: 78)
                    } else {
                        Circle().fill(Color(white: 0.3)).frame(width: 78, height: 78)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ID CARD OF")
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.5))
                        HStack(spacing: 6) {
                            Text(name).font(.inter(22, .bold)).tracking(-0.8).lineLimit(1)
                            Image(systemName: "pencil").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                        }
                        Text("joined at \(joined)")
                            .font(.inter(11, .medium))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .foregroundStyle(.white)
                }
                Spacer(minLength: 12)
            }
            .padding(18)
            .padding(.trailing, 28)
            // "<name>'s CARD" running down the right edge
            Text("\(name.uppercased())'S CARD")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .tracking(2)
                .foregroundStyle(.white.opacity(0.45))
                .lineLimit(1)
                .fixedSize()
                .rotationEffect(.degrees(90))
                .frame(width: 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, 12)
        }
        // Android's card is 1.89 times as wide as it is tall
        .aspectRatio(1.89, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// App info and credits. Re:Play is a fork of Mochy Music, so its credit always stays here.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VersionCard()
                    ReplayCredits()
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(ProfileView.card))
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("App info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
