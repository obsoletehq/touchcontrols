import SwiftUI
import TouchControlsCore

struct LiveTrackpadView: View {
    @Bindable var coordinator: AppCoordinator

    var body: some View {
        VStack(spacing: 24) {
            TrackpadPreviewView(
                edgeWidth: coordinator.store.settings.globalEdgeWidth,
                allGestures: coordinator.store.settings.gestures,
                liveTouches: coordinator.activeTouches,
                activeGestureID: coordinator.activeGestureID,
                showLabels: true
            )
            .frame(maxWidth: 480)
            .padding(22)
            .adaptiveGlassSurface(cornerRadius: DesignTokens.radiusWindowCard)

            HStack(spacing: 14) {
                Label(
                    "\(coordinator.activeTouches.count) finger\(coordinator.activeTouches.count == 1 ? "" : "s")",
                    systemImage: "hand.point.up.left"
                )
                .font(.caption.weight(.medium).monospacedDigit())

                Divider().frame(height: 12)

                Text(coordinator.lastTriggeredDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .adaptiveGlassCapsule()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            coordinator.isVisualizerVisible = true
        }
        .onDisappear {
            coordinator.isVisualizerVisible = false
        }
    }
}
