import AppKit
import SwiftUI
import TouchControlsCore

enum SidebarDestination: Hashable {
    case gesture(UUID)
    case liveTrackpad
    case settings
}

struct MainSettingsView: View {
    @Bindable var coordinator: AppCoordinator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selection: SidebarDestination?
    @State private var isSidebarVisible = true
    @State private var showSetupAdvisor = false
    @State private var importErrorMessage: String?
    @State private var showingImportAlert = false

    private var sidebarAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.12) : .smooth(duration: 0.24)
    }

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
                .ignoresSafeArea()

            HStack(spacing: 0) {
                if isSidebarVisible {
                    SidebarView(
                        coordinator: coordinator,
                        selection: $selection,
                        onHideSidebar: {
                            withAnimation(sidebarAnimation) {
                                isSidebarVisible = false
                            }
                        },
                        onAddGesture: addGesture,
                        onDuplicateGesture: duplicateGesture,
                        onDeleteGesture: deleteGesture
                    )
                    .frame(width: DesignTokens.sidebarWidth)
                    .padding(.leading, DesignTokens.shellPadding)
                    .padding(.top, DesignTokens.shellPadding)
                    .padding(.bottom, DesignTokens.shellPadding)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .move(edge: .leading).combined(with: .opacity)
                    )
                }

                detailContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        detailHeaderBar
                    }
                    .clipped()
            }
            .animation(sidebarAnimation, value: isSidebarVisible)
        }
        .frame(minWidth: 760, minHeight: 540)
        .onAppear {
            ensureValidSelection()
            coordinator.refreshSystemLevels()
            coordinator.syncCursorSuppressor()
            coordinator.launchAtLogin.refreshStatus()
            if !coordinator.store.settings.hasCompletedOnboarding || !coordinator.hasAccessibility {
                showSetupAdvisor = true
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            coordinator.syncCursorSuppressor()
            coordinator.launchAtLogin.refreshStatus()
        }
        .onChange(of: coordinator.hasAccessibility) { _, granted in
            if !granted {
                showSetupAdvisor = true
            }
        }
        .onChange(of: coordinator.store.settings.gestures.count) { _, _ in
            ensureValidSelection()
        }
        .sheet(isPresented: $showSetupAdvisor) {
            SetupAdvisorView(
                coordinator: coordinator,
                initialStep: coordinator.store.settings.hasCompletedOnboarding && !coordinator.hasAccessibility ? 1 : 0
            )
        }
        .alert("Import Failed", isPresented: $showingImportAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importErrorMessage ?? "Unknown error")
        }
    }

    private var detailHeaderBar: some View {
        HStack(spacing: 10) {
            if !isSidebarVisible {
                Button {
                    withAnimation(sidebarAnimation) {
                        isSidebarVisible = true
                    }
                } label: {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Show Sidebar")
                .accessibilityLabel("Show Sidebar")
            }

            Text(currentTitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Toggle("", isOn: Binding(
                get: { coordinator.store.settings.isEnabled },
                set: { _ in coordinator.toggleMasterEnabled() }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .tint(TouchControlsPalette.primaryAccent)
            .help(coordinator.store.settings.isEnabled ? "Pause TouchControls" : "Enable TouchControls")
            .accessibilityLabel("Enable TouchControls")
            .accessibilityValue(coordinator.store.settings.isEnabled ? "On" : "Off")
        }
        .padding(.horizontal, 14)
        .frame(height: DesignTokens.headerHeight)
        .adaptiveGlassSurface(cornerRadius: DesignTokens.radiusHeader)
        .padding(.horizontal, 12)
        .padding(.top, DesignTokens.shellPadding)
        .padding(.bottom, 4)
    }

    private var currentTitle: String {
        switch selection {
        case .gesture(let id):
            return coordinator.store.settings.gestures.first(where: { $0.id == id })?.name ?? "Gesture"
        case .liveTrackpad:
            return "Live Trackpad"
        case .settings:
            return "Settings"
        case nil:
            return "TouchControls"
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch selection {
        case .gesture(let id):
            if let index = coordinator.store.settings.gestures.firstIndex(where: { $0.id == id }) {
                GestureEditorView(
                    coordinator: coordinator,
                    gesture: $coordinator.store.settings.gestures[index],
                    globalEdgeWidth: coordinator.store.settings.globalEdgeWidth,
                    onDuplicate: { duplicateGesture(id) },
                    onDelete: { deleteGesture(id) }
                )
            } else {
                emptyGesturesView
            }
        case .liveTrackpad:
            LiveTrackpadView(coordinator: coordinator)
        case .settings:
            GeneralSettingsView(
                coordinator: coordinator,
                showSetupAdvisor: $showSetupAdvisor,
                importErrorMessage: $importErrorMessage,
                showingImportAlert: $showingImportAlert
            )
        case nil:
            emptyGesturesView
        }
    }

    private var emptyGesturesView: some View {
        ContentUnavailableView {
            Label("No Gestures", systemImage: "hand.point.up.left")
        } description: {
            Text("Add an edge gesture to control volume, brightness, Mission Control, and more.")
        } actions: {
            Button("Add Gesture", action: addGesture)
                .prominentActionButtonStyle()
        }
    }

    private func addGesture() {
        let newGesture = coordinator.store.addGesture(
            name: "New Gesture",
            edge: .right,
            fingerCount: .two,
            action: .systemVolume
        )
        selection = .gesture(newGesture.id)
    }

    private func duplicateGesture(_ id: UUID) {
        if let copy = coordinator.store.duplicateGesture(id) {
            selection = .gesture(copy.id)
        }
    }

    private func deleteGesture(_ id: UUID) {
        coordinator.store.deleteGesture(id)
        if case .gesture(let current) = selection, current == id {
            selection = coordinator.store.settings.gestures.first.map { .gesture($0.id) } ?? .settings
        }
    }

    private func ensureValidSelection() {
        if let selection {
            if case .gesture(let id) = selection,
               !coordinator.store.settings.gestures.contains(where: { $0.id == id }) {
                self.selection = coordinator.store.settings.gestures.first.map { .gesture($0.id) } ?? .settings
            }
            return
        }
        selection = coordinator.store.settings.gestures.first.map { .gesture($0.id) } ?? .settings
    }
}
