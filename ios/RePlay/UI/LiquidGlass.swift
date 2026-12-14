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

extension View {
    /// glass behind a field, a pill or a row sitting on the page (the search fields, the Library
    /// pills); before iOS 26 the flat colour it always had. Never squishy, so taps and typing on a
    /// scrolling page always land.
    @ViewBuilder
    func glassFill<S: Shape>(_ shape: S, fallback: Color, lift: Double = 0.05) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.tint(Color.white.opacity(lift)), in: shape)
        } else {
            background(shape.fill(fallback))
        }
    }
}

/// true on iOS 26 and newer, where the glass is real
enum LiquidGlass {
    static let isOn: Bool = {
        if #available(iOS 26.0, *) { return true }
        return false
    }()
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
