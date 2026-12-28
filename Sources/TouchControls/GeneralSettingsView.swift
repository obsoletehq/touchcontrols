import AppKit
import SwiftUI
import TouchControlsCore
import UniformTypeIdentifiers

struct GeneralSettingsView: View {
    @Bindable var coordinator: AppCoordinator
    @Binding var showSetupAdvisor: Bool
    @Binding var importErrorMessage: String?
    @Binding var showingImportAlert: Bool

    @State private var pendingImportSettings: AppSettings?
    @State private var pendingShellCommands: [String] = []
    @State private var showingShellImportWarning = false

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at Login", isOn: Binding(
                    get: { coordinator.launchAtLogin.isEnabled },
                    set: { coordinator.launchAtLogin.setEnabled($0) }
                ))

                LabeledContent("Edge Zone Width") {
                    HStack(spacing: 10) {
                        Slider(value: $coordinator.store.settings.globalEdgeWidth, in: 0.06...0.30, step: 0.01)
                            .frame(maxWidth: 220)
                            .accessibilityLabel("Global Edge Zone Width")
                        Text("\(Int((coordinator.store.settings.globalEdgeWidth * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }

                LabeledContent("Setup Guide") {
                    Button("Run Setup Assistant…") {
                        showSetupAdvisor = true
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Section("Input Isolation") {
                Toggle("Isolate Edge Gestures from Other Apps", isOn: Binding(
                    get: { coordinator.store.settings.suppressCursorDuringEdgeGesture },
                    set: { newValue in
                        coordinator.store.settings.suppressCursorDuringEdgeGesture = newValue
                        coordinator.syncCursorSuppressor()
                    }
                ))

                LabeledContent("Accessibility Permission") {
                    HStack(spacing: 8) {
                        Label(
                            coordinator.hasAccessibility ? "Granted" : "Required",
                            systemImage: coordinator.hasAccessibility ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
                        )
                        .foregroundStyle(coordinator.hasAccessibility ? .green : .orange)

                        if !coordinator.hasAccessibility {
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
                }
            }

            Section("Feedback") {
                Toggle("Show On-Screen HUD", isOn: $coordinator.store.settings.showHUD)
                Toggle("Haptic Feedback", isOn: $coordinator.store.settings.hapticFeedback)
                LabeledContent("Preview") {
                    Button("Show Sample HUD") {
                        coordinator.testHUD()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Section("Backup & Reset") {
                HStack(spacing: 10) {
                    Button("Export…") { exportConfig() }
                        .buttonStyle(.bordered)
                    Button("Import…") { importConfig() }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button("Reset to Defaults", role: .destructive) {
                        coordinator.store.resetToDefaults()
                    }
                    .buttonStyle(.bordered)
                }
            }

            Section {
                HStack {
                    Text("TouchControls runs in the background when this window is closed.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Quit TouchControls", role: .destructive) {
                        NSApp.terminate(nil)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .tint(TouchControlsPalette.primaryAccent)
        .alert("Imported Config Contains Shell Commands", isPresented: $showingShellImportWarning) {
            Button("Import Without Commands") {
                if let pending = pendingImportSettings {
                    coordinator.store.applyImportedSettings(pending, stripShellCommands: true)
                }
                pendingImportSettings = nil
                pendingShellCommands = []
            }
            Button("Allow Commands", role: .destructive) {
                if let pending = pendingImportSettings {
                    coordinator.store.applyImportedSettings(pending, stripShellCommands: false)
                }
                pendingImportSettings = nil
                pendingShellCommands = []
            }
            Button("Cancel", role: .cancel) {
                pendingImportSettings = nil
                pendingShellCommands = []
            }
        } message: {
            Text("This file includes shell commands that run when triggered:\n\n\(pendingShellCommands.prefix(5).joined(separator: "\n"))")
        }
    }

    private func exportConfig() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "TouchControls-Config.json"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try coordinator.store.exportJSON()
                try data.write(to: url, options: .atomic)
            } catch {
                importErrorMessage = error.localizedDescription
                showingImportAlert = true
            }
        }
    }

    private func importConfig() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                let decoded = try coordinator.store.decodeImportedSettings(data)
                let commands = coordinator.store.shellCommands(in: decoded)
                if commands.isEmpty {
                    coordinator.store.applyImportedSettings(decoded)
                } else {
                    pendingImportSettings = decoded
                    pendingShellCommands = commands
                    showingShellImportWarning = true
                }
            } catch {
                importErrorMessage = error.localizedDescription
                showingImportAlert = true
            }
        }
    }
}
