import AppKit
import SwiftUI
import TouchControlsCore

struct SetupAdvisorView: View {
    @Bindable var coordinator: AppCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var step: Int

    private let totalSteps = 3

    init(coordinator: AppCoordinator, initialStep: Int = 0) {
        self.coordinator = coordinator
        _step = State(initialValue: initialStep)
    }

    private var canAdvanceFromCurrentStep: Bool {
        if step == 1 {
            return coordinator.hasAccessibility
        }
        return true
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0:
                    welcomeStep
                case 1:
                    permissionsStep
                default:
                    tryItStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 28)
            .padding(.top, 28)
            .padding(.bottom, 16)
            .animation(.smooth(duration: 0.22), value: step)

            Divider()
                .opacity(0.55)

            // ZStack keeps step dots at the exact center regardless of button widths
            ZStack {
                HStack(spacing: 7) {
                    ForEach(0..<totalSteps, id: \.self) { index in
                        Circle()
                            .fill(index == step ? Color.primary : Color.secondary.opacity(0.35))
                            .frame(width: 6.5, height: 6.5)
                            .animation(.smooth(duration: 0.18), value: step)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(step + 1) of \(totalSteps)")

                HStack {
                    if step > 0 {
                        Button("Back") {
                            step -= 1
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .accessibilityLabel("Previous step")
                    } else {
                        Button("Quit") {
                            NSApp.terminate(nil)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .accessibilityLabel("Quit TouchControls")
                    }

                    Spacer()

                    if step < totalSteps - 1 {
                        Button("Continue") {
                            guard canAdvanceFromCurrentStep else { return }
                            step += 1
                        }
                        .prominentActionButtonStyle(size: .large)
                        .disabled(!canAdvanceFromCurrentStep)
                        .keyboardShortcut(.defaultAction)
                        .accessibilityLabel("Continue to next step")
                        .accessibilityHint(step == 1 && !coordinator.hasAccessibility ? "Grant Accessibility permission to continue" : "")
                    } else {
                        Button("Get Started") {
                            guard coordinator.hasAccessibility else {
                                step = 1
                                return
                            }
                            completeOnboarding()
                        }
                        .prominentActionButtonStyle(size: .large)
                        .disabled(!coordinator.hasAccessibility)
                        .keyboardShortcut(.defaultAction)
                        .accessibilityLabel("Finish setup and get started")
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .frame(width: 520, height: 510)
        .interactiveDismissDisabled(true)
        .task(id: step) {
            coordinator.isVisualizerVisible = (step == 2)
            guard step == 1 else { return }
            coordinator.syncCursorSuppressor()
            coordinator.launchAtLogin.refreshStatus()
            while !Task.isCancelled && !coordinator.hasAccessibility {
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled else { return }
                coordinator.syncCursorSuppressor()
            }
        }
        .onDisappear {
            coordinator.isVisualizerVisible = false
        }
    }

    // MARK: - Step 1: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 4)

            Image(systemName: "hand.draw.fill")
                .font(.system(size: 36, weight: .medium))
                .foregroundStyle(TouchControlsPalette.primaryAccent)
                .frame(width: 80, height: 80)
                .adaptiveGlassSurface(
                    cornerRadius: DesignTokens.radiusHeroIcon,
                    tint: TouchControlsPalette.primaryAccent.opacity(0.14)
                )
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("Welcome to TouchControls")
                    .font(.title.weight(.semibold))
                Text("Turn your MacBook trackpad edges into smooth, customizable controls.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }

            VStack(alignment: .leading, spacing: 14) {
                FeatureRow(
                    symbol: "slider.horizontal.below.rectangle",
                    title: "Four Customizable Edges",
                    subtitle: "Volume, brightness, keyboard backlight, Mission Control, media, shortcuts, and more."
                )
                FeatureRow(
                    symbol: "hand.raised.circle",
                    title: "Isolated Edge Input",
                    subtitle: "Blocks scrolling and cursor movement in other apps while you slide."
                )
                FeatureRow(
                    symbol: "app.badge.checkmark",
                    title: "Silent in the Background",
                    subtitle: "No Dock icon and no menu bar clutter. Re-open the app anytime to customize."
                )
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            Spacer()
        }
    }

    // MARK: - Step 2: Required Permissions

    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Required Permission")
                    .font(.title2.weight(.semibold))
                Text("Accessibility access is required to isolate edge gestures from other apps and trigger system shortcuts.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Form {
                Section {
                    LabeledContent {
                        Label(
                            coordinator.multitouchBridge.isRunning ? "Connected" : "Not Detected",
                            systemImage: coordinator.multitouchBridge.isRunning ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(coordinator.multitouchBridge.isRunning ? .green : .orange)
                    } label: {
                        Label("Trackpad Hardware", systemImage: "rectangle.and.hand.point.up.left")
                    }

                    LabeledContent {
                        if coordinator.hasAccessibility {
                            Label("Granted", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        } else {
                            HStack(spacing: 6) {
                                Button("Grant…") {
                                    CursorSuppressor.requestAccessibilityPermission()
                                }
                                .prominentActionButtonStyle(size: .small)

                                Button("Open Settings") {
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                        NSWorkspace.shared.open(url)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Label("Accessibility", systemImage: "lock.shield")
                                if !coordinator.hasAccessibility {
                                    Text("Required")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(Color.orange.opacity(0.14)))
                                }
                            }
                            Text("Toggle TouchControls on in Privacy & Security → Accessibility.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { coordinator.launchAtLogin.isEnabled },
                        set: { coordinator.launchAtLogin.setEnabled($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Launch at Login", systemImage: "arrow.up.right.circle")
                            Text("Start automatically when you sign in.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .tint(TouchControlsPalette.primaryAccent)

            Spacer()
        }
    }

    // MARK: - Step 3: Try It Live

    private var tryItStep: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text("Try It on Your Trackpad")
                    .font(.title2.weight(.semibold))
                Text("Slide along any highlighted edge below to feel your controls in action.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            TrackpadPreviewView(
                edgeWidth: coordinator.store.settings.globalEdgeWidth,
                allGestures: coordinator.store.settings.gestures,
                liveTouches: coordinator.activeTouches,
                activeGestureID: coordinator.activeGestureID,
                showLabels: true
            )
            .frame(maxWidth: 360)
            .padding(16)
            .adaptiveGlassSurface(cornerRadius: DesignTokens.radiusTrackpad)

            HStack(spacing: 10) {
                Label(
                    "\(coordinator.activeTouches.count) finger\(coordinator.activeTouches.count == 1 ? "" : "s")",
                    systemImage: "hand.point.up.left"
                )
                .font(.system(size: 12, weight: .medium).monospacedDigit())

                Divider().frame(height: 12)

                Text(coordinator.lastTriggeredDescription)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .adaptiveGlassCapsule()

            Spacer()
        }
    }

    private func completeOnboarding() {
        guard coordinator.hasAccessibility else {
            step = 1
            return
        }
        coordinator.store.settings.hasCompletedOnboarding = true
        coordinator.isVisualizerVisible = false
        dismiss()
    }
}

private struct FeatureRow: View {
    let symbol: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(TouchControlsPalette.primaryAccent)
                .frame(width: 30, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.radiusFeatureIcon, style: .continuous)
                        .fill(TouchControlsPalette.primaryAccent.opacity(0.14))
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
