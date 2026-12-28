import SwiftUI
import TouchControlsCore

struct GestureEditorView: View {
    @Bindable var coordinator: AppCoordinator
    @Binding var gesture: GestureConfig
    let globalEdgeWidth: Double
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    @State private var showAdvanced = false

    var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    TrackpadPreviewView(
                        highlightedEdge: gesture.edge,
                        direction: gesture.direction,
                        fingerCount: gesture.fingerCount,
                        edgeWidth: gesture.edgeWidthOverride ?? globalEdgeWidth,
                        spanStart: gesture.spanStart,
                        spanEnd: gesture.spanEnd
                    )
                    .frame(maxWidth: 280)
                    .padding(.vertical, 8)
                    Spacer()
                }
            }

            Section("Gesture") {
                TextField("Name", text: $gesture.name)
                Toggle("Enabled", isOn: $gesture.isEnabled)

                Picker("Edge", selection: $gesture.edge) {
                    ForEach(TrackpadEdge.allCases) { edge in
                        Label(edge.displayName, systemImage: edge.sfSymbol).tag(edge)
                    }
                }
                .onChange(of: gesture.edge) { _, newEdge in
                    if !newEdge.validDirections.contains(gesture.direction) {
                        gesture.direction = newEdge.normalizedDirectionDefault
                    }
                }

                Picker("Direction", selection: $gesture.direction) {
                    ForEach(gesture.edge.validDirections) { dir in
                        Text(dir.displayName).tag(dir)
                    }
                }

                Picker("Fingers", selection: $gesture.fingerCount) {
                    ForEach(FingerCount.allCases) { count in
                        Text(count.displayName).tag(count)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Action") {
                ActionPickerRow(
                    label: gesture.direction == .bidirectional && !gesture.action.isContinuous
                        ? gesture.edge.positiveDirectionLabel
                        : "Perform",
                    action: Binding(
                        get: { gesture.action },
                        set: { newAction in
                            gesture.action = newAction
                            if !newAction.isContinuous && gesture.direction == .bidirectional && gesture.secondaryAction == nil {
                                gesture.secondaryAction = newAction.naturalReverseAction ?? newAction
                            } else if newAction.isContinuous {
                                gesture.secondaryAction = nil
                            }
                        }
                    )
                )

                if gesture.direction == .bidirectional && !gesture.action.isContinuous {
                    ActionPickerRow(
                        label: gesture.edge.negativeDirectionLabel,
                        action: Binding(
                            get: { gesture.secondaryAction ?? gesture.action },
                            set: { gesture.secondaryAction = $0 }
                        )
                    )
                }

                if case .customShortcut(let shortcut) = gesture.action {
                    ShortcutRecorderView(shortcut: Binding(
                        get: { shortcut },
                        set: { gesture.action = .customShortcut($0) }
                    ))
                }

                if case .shellCommand(let cmd) = gesture.action {
                    TextField("Command", text: Binding(
                        get: { cmd },
                        set: { gesture.action = .shellCommand($0) }
                    ), prompt: Text("open -a Music"))
                    .font(.system(.body, design: .monospaced))
                }

                if !gesture.action.isContinuous {
                    LabeledContent("Test") {
                        HStack(spacing: 8) {
                            Button("Run Action") {
                                if let hud = coordinator.actionExecutor.testAction(gesture.action, globalSettings: coordinator.store.settings) {
                                    coordinator.hudController.show(hud)
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            if gesture.direction == .bidirectional, let secondary = gesture.secondaryAction {
                                Button("Run Reverse") {
                                    if let hud = coordinator.actionExecutor.testAction(secondary, globalSettings: coordinator.store.settings) {
                                        coordinator.hudController.show(hud)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }
                }
            }

            Section("Response") {
                LabeledContent("Sensitivity") {
                    HStack(spacing: 10) {
                        Slider(value: $gesture.sensitivity, in: 0.25...3.0, step: 0.05)
                            .frame(maxWidth: 220)
                            .accessibilityLabel("Sensitivity")
                        Text(String(format: "%.2fx", gesture.sensitivity))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }

                LabeledContent("Deadzone") {
                    HStack(spacing: 10) {
                        Slider(value: $gesture.deadzone, in: 0.01...0.18, step: 0.005)
                            .frame(maxWidth: 220)
                            .accessibilityLabel("Deadzone")
                        Text("\(Int((gesture.deadzone * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                    }
                }
            }

            Section {
                DisclosureGroup("Advanced", isExpanded: $showAdvanced) {
                    Picker("Modifier Key", selection: $gesture.modifier) {
                        ForEach(ModifierRequirement.allCases) { mod in
                            Text(mod.displayName).tag(mod)
                        }
                    }

                    Toggle("Custom Edge Width", isOn: Binding(
                        get: { gesture.edgeWidthOverride != nil },
                        set: { gesture.edgeWidthOverride = $0 ? globalEdgeWidth : nil }
                    ))

                    if let overrideWidth = gesture.edgeWidthOverride {
                        LabeledContent("Edge Width") {
                            HStack(spacing: 10) {
                                Slider(
                                    value: Binding(
                                        get: { overrideWidth },
                                        set: { gesture.edgeWidthOverride = $0 }
                                    ),
                                    in: 0.06...0.35,
                                    step: 0.01
                                )
                                .frame(maxWidth: 200)
                                .accessibilityLabel("Custom Edge Width")
                                Text("\(Int((overrideWidth * 100).rounded()))%")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 40, alignment: .trailing)
                            }
                        }
                    }

                    LabeledContent("Span Start") {
                        HStack(spacing: 10) {
                            Slider(value: $gesture.spanStart, in: 0.0...0.45, step: 0.02)
                                .frame(maxWidth: 200)
                                .accessibilityLabel("Span Start")
                            Text("\(Int((gesture.spanStart * 100).rounded()))%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 40, alignment: .trailing)
                        }
                    }

                    LabeledContent("Span End") {
                        HStack(spacing: 10) {
                            Slider(value: $gesture.spanEnd, in: 0.55...1.0, step: 0.02)
                                .frame(maxWidth: 200)
                                .accessibilityLabel("Span End")
                            Text("\(Int((gesture.spanEnd * 100).rounded()))%")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 40, alignment: .trailing)
                        }
                    }

                    Toggle("Invert Direction", isOn: $gesture.invertDirection)
                    Toggle("Haptic Feedback", isOn: $gesture.hapticFeedback)
                    Toggle("Show On-Screen HUD", isOn: $gesture.showHUD)
                }
            }

            Section {
                HStack {
                    Button("Duplicate", action: onDuplicate)
                        .buttonStyle(.bordered)
                    Spacer()
                    Button("Delete Gesture", role: .destructive, action: onDelete)
                        .buttonStyle(.bordered)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .tint(TouchControlsPalette.primaryAccent)
    }
}

private struct ActionPickerRow: View {
    let label: String
    @Binding var action: GestureAction

    var body: some View {
        Picker(label, selection: Binding(
            get: { action.pickerTag },
            set: { tag in
                if let match = GestureAction.standardCases.first(where: { $0.pickerTag == tag }) {
                    action = match
                }
            }
        )) {
            ForEach(GestureActionCategory.allCases) { category in
                Section(category.rawValue) {
                    ForEach(GestureAction.cases(in: category), id: \.pickerTag) { item in
                        Label(item.displayName, systemImage: item.sfSymbol)
                            .tag(item.pickerTag)
                    }
                }
            }
        }
    }
}
