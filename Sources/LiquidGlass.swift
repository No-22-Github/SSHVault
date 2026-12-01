import SwiftUI

// MARK: - macOS 26+ Liquid Glass Helpers (with macOS 13–15 fallback)

extension View {
    /// Applies interactive Liquid Glass in a capsule shape on macOS 26+, falling back to a flat rounded rect on older macOS.
    @ViewBuilder
    func glassCapsuleControl(
        tint: Color? = nil,
        fallbackFill: Color,
        fallbackStroke: Color,
        fallbackRadius: CGFloat = 7
    ) -> some View {
        if #available(macOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
            } else {
                self.glassEffect(.regular.interactive(), in: .capsule)
            }
        } else {
            self
                .background(RoundedRectangle(cornerRadius: fallbackRadius).fill(fallbackFill))
                .overlay(RoundedRectangle(cornerRadius: fallbackRadius).strokeBorder(fallbackStroke, lineWidth: 0.5))
        }
    }

    /// Applies interactive Liquid Glass in a circle shape on macOS 26+, falling back to a flat rounded rect on older macOS.
    @ViewBuilder
    func glassCircleControl(
        tint: Color? = nil,
        fallbackFill: Color,
        fallbackStroke: Color = .clear,
        fallbackRadius: CGFloat = 7
    ) -> some View {
        if #available(macOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: .circle)
            } else {
                self.glassEffect(.regular.interactive(), in: .circle)
            }
        } else {
            self
                .background(RoundedRectangle(cornerRadius: fallbackRadius).fill(fallbackFill))
                .overlay(RoundedRectangle(cornerRadius: fallbackRadius).strokeBorder(fallbackStroke, lineWidth: 0.5))
        }
    }

    /// Applies interactive Liquid Glass in a rounded rect on macOS 26+, falling back to a flat rounded rect on older macOS.
    @ViewBuilder
    func glassRoundedControl(
        cornerRadius: CGFloat = 9,
        tint: Color? = nil,
        fallbackFill: Color,
        fallbackStroke: Color = .clear
    ) -> some View {
        if #available(macOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(), in: .rect(cornerRadius: cornerRadius))
            } else {
                self.glassEffect(.regular.interactive(), in: .rect(cornerRadius: cornerRadius))
            }
        } else {
            self
                .background(RoundedRectangle(cornerRadius: cornerRadius).fill(fallbackFill))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(fallbackStroke, lineWidth: 0.5))
        }
    }

    /// Paints the macOS window and titlebar seamlessly with the active theme background on macOS 15+.
    @ViewBuilder
    func adaptiveWindowBackground(_ color: Color) -> some View {
        if #available(macOS 15.0, *) {
            self
                .containerBackground(color, for: .window)
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            self
        }
    }

    /// Uses native Liquid Glass button styles on macOS 26+, falling back to bordered styles on older macOS.
    @ViewBuilder
    func adaptiveActionButtonStyle(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }
}

/// Wraps grouped controls in `GlassEffectContainer` on macOS 26+ for smooth Liquid Glass morphing.
struct AdaptiveGlassContainer<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 8, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}
