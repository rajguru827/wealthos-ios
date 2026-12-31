import SwiftUI

/// Adaptive, softly blurred background that gives translucent Liquid Glass surfaces
/// something colourful to refract in both light and dark mode.
struct LiquidBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)

            GeometryReader { proxy in
                Circle()
                    .fill(Color.indigo.opacity(colorScheme == .dark ? 0.34 : 0.22))
                    .frame(width: 420, height: 420)
                    .blur(radius: 95)
                    .offset(
                        x: -proxy.size.width * 0.40,
                        y: -proxy.size.height * 0.24
                    )

                Circle()
                    .fill(Color.cyan.opacity(colorScheme == .dark ? 0.18 : 0.20))
                    .frame(width: 340, height: 340)
                    .blur(radius: 95)
                    .offset(
                        x: proxy.size.width * 0.46,
                        y: -proxy.size.height * 0.10
                    )

                Circle()
                    .fill(Color.purple.opacity(colorScheme == .dark ? 0.24 : 0.16))
                    .frame(width: 380, height: 380)
                    .blur(radius: 105)
                    .offset(
                        x: proxy.size.width * 0.34,
                        y: proxy.size.height * 0.58
                    )
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

@available(iOS 26.0, *)
private func makeLiquidGlass(tint: Color?, interactive: Bool) -> Glass {
    var glass = Glass.regular
    if let tint {
        glass = glass.tint(tint)
    }
    if interactive {
        glass = glass.interactive()
    }
    return glass
}

extension View {
    /// Applies native iOS 26 Liquid Glass with a material fallback on older iOS.
    @ViewBuilder
    func liquidGlass<S: InsettableShape>(
        in shape: S,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(makeLiquidGlass(tint: tint, interactive: interactive), in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.55),
                                Color.white.opacity(0.10),
                                Color.black.opacity(0.06)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                )
                .shadow(color: Color.black.opacity(0.10), radius: 16, y: 6)
        }
    }

    @ViewBuilder
    func liquidGlass(
        cornerRadius: CGFloat = 24,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        liquidGlass(
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous),
            tint: tint,
            interactive: interactive
        )
    }

    /// Native prominent glass button on iOS 26, bordered prominent fallback earlier.
    @ViewBuilder
    func liquidProminentButton() -> some View {
        if #available(iOS 26.0, *) {
            self
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
        } else {
            self
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
    }

    /// Native standard glass button on iOS 26, bordered fallback earlier.
    @ViewBuilder
    func liquidGlassButton() -> some View {
        if #available(iOS 26.0, *) {
            self
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
        } else {
            self
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
    }

    /// Compact circular glass icon button (month arrows, etc.).
    @ViewBuilder
    func liquidIconButton() -> some View {
        if #available(iOS 26.0, *) {
            self
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.regular)
        } else {
            self
                .buttonStyle(.bordered)
                .buttonBorderShape(.circle)
                .controlSize(.small)
        }
    }
}

extension InsettableShape {
    /// Specular edge highlight used on bold gradient cards to match the Liquid Glass finish.
    func liquidSpecularStroke(lineWidth: CGFloat = 1) -> some View {
        strokeBorder(
            LinearGradient(
                colors: [
                    Color.white.opacity(0.70),
                    Color.white.opacity(0.16),
                    Color.white.opacity(0.04)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: lineWidth
        )
    }
}
