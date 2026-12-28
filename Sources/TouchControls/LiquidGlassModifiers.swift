import SwiftUI

enum DesignTokens {
    static let radiusWindowCard: CGFloat = 24
    static let radiusHeroIcon: CGFloat = 22
    static let radiusTrackpad: CGFloat = 20
    static let radiusShell: CGFloat = 16
    static let radiusHeader: CGFloat = 14
    static let radiusZone: CGFloat = 12
    static let radiusRow: CGFloat = 10
    static let radiusFeatureIcon: CGFloat = 8
    static let radiusBadge: CGFloat = 6

    static let sidebarWidth: CGFloat = 228
    static let headerHeight: CGFloat = 44
    static let shellPadding: CGFloat = 10
}

enum TouchControlsPalette {
    /// Accessible Apple Blue used for primary CTA buttons and active controls so contrast
    /// stays WCAG AA+ even when the user's macOS System Accent Color is Graphite.
    static let primaryAccent = Color(red: 0.0, green: 0.443, blue: 0.890) // #0071E3
    static let primaryAccentHover = Color(red: 0.04, green: 0.50, blue: 0.96)
    static let primaryAccentPressed = Color(red: 0.0, green: 0.37, blue: 0.76)
}

/// Guaranteed high-contrast prominent button style (white label on accessible blue fill).
/// Fixes macOS 26/27 Graphite dark mode rendering black text on dark gray `.borderedProminent` buttons.
struct ProminentActionButtonStyle: ButtonStyle {
    enum Size {
        case small
        case regular
        case large
    }

    var size: Size = .regular
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(isEnabled ? Color.white : Color.white.opacity(0.6))
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(backgroundColor(isPressed: configuration.isPressed))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(configuration.isPressed ? 0.08 : 0.16), lineWidth: 0.75)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .opacity(isEnabled ? 1.0 : 0.55)
            .onHover { isHovered = $0 }
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        if isPressed { return TouchControlsPalette.primaryAccentPressed }
        if isHovered { return TouchControlsPalette.primaryAccentHover }
        return TouchControlsPalette.primaryAccent
    }

    private var font: Font {
        switch size {
        case .small: return .system(size: 11.5, weight: .medium)
        case .regular: return .system(size: 12.5, weight: .medium)
        case .large: return .system(size: 13, weight: .semibold)
        }
    }

    private var horizontalPadding: CGFloat {
        switch size {
        case .small: return 10
        case .regular: return 13
        case .large: return 16
        }
    }

    private var verticalPadding: CGFloat {
        switch size {
        case .small: return 3.5
        case .regular: return 5
        case .large: return 7
        }
    }

    private var cornerRadius: CGFloat {
        switch size {
        case .small: return DesignTokens.radiusBadge
        case .regular: return DesignTokens.radiusFeatureIcon
        case .large: return 9
        }
    }
}

extension View {
    func prominentActionButtonStyle(size: ProminentActionButtonStyle.Size = .regular) -> some View {
        self.buttonStyle(ProminentActionButtonStyle(size: size))
    }

    @ViewBuilder
    func adaptiveGlassSurface(
        cornerRadius: CGFloat = DesignTokens.radiusHeader,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
            } else {
                self.glassEffect(.regular.interactive(interactive), in: shape)
            }
        } else {
            self
                .background(shape.fill(.ultraThinMaterial))
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.24), .white.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                )
                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        }
    }

    @ViewBuilder
    func adaptiveGlassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(interactive), in: Capsule())
            } else {
                self.glassEffect(.regular.interactive(interactive), in: Capsule())
            }
        } else {
            self
                .background(Capsule().fill(.ultraThinMaterial))
                .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        }
    }
}
