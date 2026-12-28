import AppKit
import SwiftUI
import TouchControlsCore

final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@Observable
@MainActor
final class HUDViewModel {
    var feedback: HUDFeedback?
    var isVisible: Bool = false
}

struct HUDView: View {
    let viewModel: HUDViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let feedback = viewModel.feedback {
                HStack(spacing: 12) {
                    Image(systemName: feedback.icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 24)
                        .contentTransition(.symbolEffect(.replace))

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(feedback.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)

                            if let detail = feedback.detail {
                                Text(detail)
                                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if let value = feedback.value {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(.primary.opacity(0.16))
                                    Capsule()
                                        .fill(.primary.opacity(0.88))
                                        .frame(width: max(4, geo.size.width * CGFloat(max(0, min(1, value)))))
                                }
                            }
                            .frame(width: 150, height: 6)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .adaptiveGlassCapsule()
                .opacity(viewModel.isVisible ? 1 : 0)
                .scaleEffect(reduceMotion ? 1 : (viewModel.isVisible ? 1 : 0.92))
                .animation(reduceMotion ? .easeOut(duration: 0.14) : .spring(duration: 0.22, bounce: 0.18), value: viewModel.isVisible)
            }
        }
        .padding(12)
        .frame(minWidth: 220, minHeight: 64)
    }
}

@MainActor
final class HUDWindowController {
    private var panel: HUDPanel?
    private let viewModel = HUDViewModel()
    private var hideWorkItem: DispatchWorkItem?
    private var orderOutWorkItem: DispatchWorkItem?
    private var lastUpdateTime: TimeInterval = 0
    private let minUpdateInterval: TimeInterval = 0.033 // ~30Hz max

    func show(_ feedback: HUDFeedback) {
        ensurePanel()

        let now = ProcessInfo.processInfo.systemUptime
        let isContentTypeChange = viewModel.feedback?.title != feedback.title
            || viewModel.feedback?.icon != feedback.icon
        let wasHidden = !viewModel.isVisible

        if wasHidden || isContentTypeChange || (now - lastUpdateTime) >= minUpdateInterval {
            lastUpdateTime = now
            viewModel.feedback = feedback
        }

        if wasHidden {
            orderOutWorkItem?.cancel()
            orderOutWorkItem = nil
            viewModel.isVisible = true
            positionPanel()
            panel?.orderFrontRegardless()
        }

        // Reuse DispatchWorkItem instead of spawning/cancelling Swift Tasks at 240Hz
        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.viewModel.isVisible = false
            let outWork = DispatchWorkItem { [weak self] in
                guard let self, !self.viewModel.isVisible else { return }
                self.panel?.orderOut(nil)
            }
            self.orderOutWorkItem = outWork
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26, execute: outWork)
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15, execute: work)
    }

    private func ensurePanel() {
        if panel != nil { return }

        let size = NSSize(width: 300, height: 92)
        let panel = HUDPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let hostingView = NSHostingView(rootView: HUDView(viewModel: viewModel))
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.frame = NSRect(origin: .zero, size: size)

        panel.contentView = hostingView
        self.panel = panel
    }

    private func positionPanel() {
        guard let panel, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let x = visible.midX - (panel.frame.width / 2)
        let y = visible.minY + 72
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
