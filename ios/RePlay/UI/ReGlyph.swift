import SwiftUI

// Act 2 on iPhone, like Android's ReGlyph.kt: a drawn icon with a gradient tint and a little life in it, used where
// the app used to show a big emoji. Reaction emojis and share text stay emoji on purpose.

struct ReGlyph: View {
    let systemName: String
    var colors: [Color] = [Color(red: 1, green: 0.42, blue: 0.55), Color(red: 1, green: 0.69, blue: 0.24)]
    var size: CGFloat = 34

    @AppStorage(SmoothMode.key) private var smoothMode = false
    @State private var up = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size * 1.9, height: size * 1.9)
            .background(
                Circle().fill(LinearGradient(colors: colors.map { $0.opacity(0.16) }, startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            // a slow bob so it doesn't sit there dead; smooth mode keeps it still
            .offset(y: up ? -3 : 3)
            .animation(smoothMode ? nil : .easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: up)
            .onAppear { if !smoothMode { up = true } }
            .accessibilityHidden(true)
    }
}
