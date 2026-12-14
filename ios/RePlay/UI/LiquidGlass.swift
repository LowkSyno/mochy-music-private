import SwiftUI

// Apple's Liquid Glass (iOS 26 and newer): real glass that bends and refracts whatever is behind
// it and squishes under your finger. iPhones on an older iOS keep the frosted look the app had
// before, so nothing changes for them.

extension View {
    /// a small glass circle or pill behind a button (the player's ♡, your picture)
    @ViewBuilder
    /// `interactive: false` for a button over a scrolling page: the squishy glass can keep the tap from reaching the button there
    func glassBubble<S: Shape>(_ shape: S, fallback: Color = Color.white.opacity(0.14), interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            background(shape.fill(fallback))
        }
    }

    /// glass behind a label or a card that floats over things (toasts, the DJ's words, the room tag)
    @ViewBuilder
    func glassPanel<S: Shape>(_ shape: S, stroke: Color? = nil) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
                .overlay {
                    if let stroke { shape.stroke(stroke, lineWidth: 1) }
                }
        }
    }
}

/// Puts glass pieces in one group so iOS 26 draws them as one sheet of glass and lets them melt
/// into each other as they move (the mini player rising off the tab bar). Does nothing before 26.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat? = nil
    @ViewBuilder var content: Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}
