import SwiftUI
import TouchControlsCore

struct SidebarView: View {
    @Bindable var coordinator: AppCoordinator
    @Binding var selection: SidebarDestination?
    let onHideSidebar: () -> Void
    let onAddGesture: () -> Void
    let onDuplicateGesture: (UUID) -> Void
    let onDeleteGesture: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Spacer()
                Button(action: onHideSidebar) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Hide Sidebar")
                .accessibilityLabel("Hide Sidebar")
            }
            .padding(.top, 9)
            .padding(.trailing, 10)
            .padding(.bottom, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text("Gestures")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)

                            Spacer()

                            Button(action: onAddGesture) {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20, height: 20)
                                    .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .help("Add Gesture")
                            .accessibilityLabel("Add Gesture")
                        }
                        .padding(.horizontal, 10)
                        .padding(.bottom, 2)

                        ForEach(coordinator.store.settings.gestures) { gesture in
                            SidebarGestureRow(
                                gesture: gesture,
                                isSelected: selection == .gesture(gesture.id)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: DesignTokens.radiusRow, style: .continuous))
                            .onTapGesture {
                                selection = .gesture(gesture.id)
                            }
                            .contextMenu {
                                Button(gesture.isEnabled ? "Disable" : "Enable") {
                                    coordinator.store.toggleGesture(gesture.id)
                                }
                                Button("Duplicate") {
                                    onDuplicateGesture(gesture.id)
                                }
                                Divider()
                                Button("Delete", role: .destructive) {
                                    onDeleteGesture(gesture.id)
                                }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Workspace")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.bottom, 2)

                        SidebarItemRow(
                            title: "Live Trackpad",
                            symbol: "rectangle.dashed",
                            isSelected: selection == .liveTrackpad
                        )
                        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.radiusRow, style: .continuous))
                        .onTapGesture {
                            selection = .liveTrackpad
                        }

                        SidebarItemRow(
                            title: "Settings",
                            symbol: "gearshape",
                            isSelected: selection == .settings
                        )
                        .contentShape(RoundedRectangle(cornerRadius: DesignTokens.radiusRow, style: .continuous))
                        .onTapGesture {
                            selection = .settings
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 2)
                .padding(.bottom, 12)
            }
        }
        .frame(maxHeight: .infinity)
        .adaptiveGlassSurface(cornerRadius: DesignTokens.radiusShell)
    }
}

private struct SidebarGestureRow: View {
    let gesture: GestureConfig
    let isSelected: Bool
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: gesture.action.sfSymbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.radiusBadge, style: .continuous)
                        .fill(iconBackground)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(gesture.name)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(gesture.isEnabled ? .primary : .secondary)
                    .lineLimit(1)
                Text(gesture.summarySubtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if !gesture.isEnabled {
                Text("Off")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.radiusRow, style: .continuous)
                .fill(isSelected ? Color.primary.opacity(0.11) : (isHovered ? Color.primary.opacity(0.05) : Color.clear))
        )
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(gesture.isEnabled ? "Enabled" : "Disabled")
    }

    private var iconColor: Color {
        if !gesture.isEnabled { return .secondary }
        return isSelected ? TouchControlsPalette.primaryAccent : Color.primary.opacity(0.85)
    }

    private var iconBackground: Color {
        if isSelected && gesture.isEnabled {
            return TouchControlsPalette.primaryAccent.opacity(0.16)
        }
        return Color.primary.opacity(gesture.isEnabled ? 0.06 : 0.035)
    }
}

private struct SidebarItemRow: View {
    let title: String
    let symbol: String
    let isSelected: Bool
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(isSelected ? TouchControlsPalette.primaryAccent : .secondary)
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)

            Text(title)
                .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.88))
                .lineLimit(1)

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.radiusRow, style: .continuous)
                .fill(isSelected ? Color.primary.opacity(0.11) : (isHovered ? Color.primary.opacity(0.05) : Color.clear))
        )
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
