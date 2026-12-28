import SwiftUI
import TouchControlsCore

struct TrackpadPreviewView: View {
    let highlightedEdge: TrackpadEdge?
    let direction: SlideDirection
    let fingerCount: FingerCount?
    let edgeWidth: Double
    let spanStart: Double
    let spanEnd: Double
    let allGestures: [GestureConfig]
    let liveTouches: [TouchPoint]
    let activeGestureID: UUID?
    let showLabels: Bool

    init(
        highlightedEdge: TrackpadEdge? = nil,
        direction: SlideDirection = .bidirectional,
        fingerCount: FingerCount? = nil,
        edgeWidth: Double = 0.14,
        spanStart: Double = 0.08,
        spanEnd: Double = 0.92,
        allGestures: [GestureConfig] = [],
        liveTouches: [TouchPoint] = [],
        activeGestureID: UUID? = nil,
        showLabels: Bool = true
    ) {
        self.highlightedEdge = highlightedEdge
        self.direction = direction
        self.fingerCount = fingerCount
        self.edgeWidth = edgeWidth
        self.spanStart = spanStart
        self.spanEnd = spanEnd
        self.allGestures = allGestures
        self.liveTouches = liveTouches
        self.activeGestureID = activeGestureID
        self.showLabels = showLabels
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                // Force Touch aluminum-glass body
                RoundedRectangle(cornerRadius: DesignTokens.radiusTrackpad, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.primary.opacity(0.055),
                                Color.primary.opacity(0.03)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DesignTokens.radiusTrackpad, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                    )
                    .overlay(
                        // Subtle top specular hairline
                        RoundedRectangle(cornerRadius: DesignTokens.radiusTrackpad - 1, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.28), .clear],
                                    startPoint: .top,
                                    endPoint: .center
                                ),
                                lineWidth: 0.75
                            )
                            .padding(0.5)
                    )

                // All enabled zones (Live Trackpad view)
                ForEach(allGestures.filter(\.isEnabled)) { gesture in
                    let isActive = gesture.id == activeGestureID
                    let gWidth = gesture.edgeWidthOverride ?? edgeWidth
                    let rect = zoneRect(
                        edge: gesture.edge,
                        widthRatio: gWidth,
                        spanStart: gesture.spanStart,
                        spanEnd: gesture.spanEnd,
                        in: CGSize(width: w, height: h)
                    )
                    let tint = mutedColor(for: gesture.edge)

                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(tint.opacity(isActive ? 0.30 : 0.10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(
                                    tint.opacity(isActive ? 0.85 : 0.28),
                                    lineWidth: isActive ? 1.5 : 0.75
                                )
                        )
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .animation(.easeOut(duration: 0.16), value: isActive)

                    if showLabels {
                        VStack(spacing: 2) {
                            Image(systemName: gesture.action.sfSymbol)
                                .font(.system(size: 11, weight: .medium))
                            Text(gesture.fingerCount.shortLabel)
                                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                .opacity(0.75)
                        }
                        .foregroundStyle(isActive ? tint : Color.secondary)
                        .position(x: rect.midX, y: rect.midY)
                    }
                }

                // Single highlighted edge zone (Editor preview)
                if let edge = highlightedEdge {
                    let rect = zoneRect(
                        edge: edge,
                        widthRatio: edgeWidth,
                        spanStart: spanStart,
                        spanEnd: spanEnd,
                        in: CGSize(width: w, height: h)
                    )

                    RoundedRectangle(cornerRadius: DesignTokens.radiusZone, style: .continuous)
                        .fill(TouchControlsPalette.primaryAccent.opacity(0.18))
                        .overlay(
                            RoundedRectangle(cornerRadius: DesignTokens.radiusZone, style: .continuous)
                                .strokeBorder(TouchControlsPalette.primaryAccent.opacity(0.75), lineWidth: 1.25)
                        )
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .animation(.smooth(duration: 0.2), value: edge)
                        .animation(.smooth(duration: 0.2), value: edgeWidth)

                    VStack(spacing: 4) {
                        Image(systemName: direction.sfSymbol(for: edge))
                            .font(.system(size: 15, weight: .medium))
                        if let fingerCount {
                            Text(fingerCount.shortLabel)
                                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(TouchControlsPalette.primaryAccent.opacity(0.20)))
                        }
                    }
                    .foregroundStyle(TouchControlsPalette.primaryAccent)
                    .position(x: rect.midX, y: rect.midY)
                }

                // Live finger contact dots
                ForEach(liveTouches) { touch in
                    let px = CGFloat(max(0, min(1, touch.x))) * w
                    let py = CGFloat(max(0, min(1, 1.0 - touch.y))) * h

                    ZStack {
                        Circle()
                            .fill(TouchControlsPalette.primaryAccent.opacity(0.24))
                            .frame(width: 30, height: 30)
                        Circle()
                            .fill(TouchControlsPalette.primaryAccent.opacity(0.95))
                            .frame(width: 16, height: 16)
                            .overlay(
                                Circle()
                                    .strokeBorder(.white.opacity(0.95), lineWidth: 1.75)
                            )
                            .shadow(color: TouchControlsPalette.primaryAccent.opacity(0.35), radius: 6, y: 1)
                    }
                    .position(x: px, y: py)
                }

                // Quiet centered label for single-gesture preview
                if liveTouches.isEmpty && allGestures.isEmpty, let edge = highlightedEdge {
                    VStack(spacing: 2) {
                        Text(edge.displayName)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(direction.displayName)
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
        .aspectRatio(1.6, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        if let edge = highlightedEdge {
            let fingers = fingerCount?.displayName ?? ""
            return "Trackpad preview showing \(edge.displayName), \(direction.displayName)\(fingers.isEmpty ? "" : ", \(fingers)")"
        }
        let count = allGestures.filter(\.isEnabled).count
        return "Live trackpad visualizer with \(count) active gesture zone\(count == 1 ? "" : "s") and \(liveTouches.count) detected finger\(liveTouches.count == 1 ? "" : "s")"
    }

    private func zoneRect(
        edge: TrackpadEdge,
        widthRatio: Double,
        spanStart: Double,
        spanEnd: Double,
        in size: CGSize
    ) -> CGRect {
        let clampedW = CGFloat(max(0.06, min(0.45, widthRatio)))
        let lo = CGFloat(max(0, min(1, min(spanStart, spanEnd))))
        let hi = CGFloat(max(0, min(1, max(spanStart, spanEnd))))
        let pad: CGFloat = 7

        switch edge {
        case .right:
            let rw = size.width * clampedW
            let yTop = size.height * (1.0 - hi)
            let rh = max(24, size.height * (hi - lo))
            return CGRect(x: size.width - rw - pad, y: yTop, width: rw, height: rh)
        case .left:
            let rw = size.width * clampedW
            let yTop = size.height * (1.0 - hi)
            let rh = max(24, size.height * (hi - lo))
            return CGRect(x: pad, y: yTop, width: rw, height: rh)
        case .top:
            let rh = size.height * clampedW
            let xLeft = size.width * lo
            let rw = max(24, size.width * (hi - lo))
            return CGRect(x: xLeft, y: pad, width: rw, height: rh)
        case .bottom:
            let rh = size.height * clampedW
            let xLeft = size.width * lo
            let rw = max(24, size.width * (hi - lo))
            return CGRect(x: xLeft, y: size.height - rh - pad, width: rw, height: rh)
        }
    }

    private func mutedColor(for edge: TrackpadEdge) -> Color {
        switch edge {
        case .right: return .blue
        case .left: return .orange
        case .top: return .indigo
        case .bottom: return .teal
        }
    }
}
