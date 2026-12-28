import AppKit
import SwiftUI
import TouchControlsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor var reopenHandler: (() -> Void)?
    @MainActor var terminateHandler: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationWillTerminate(_ notification: Notification) {
        terminateHandler?()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        if !flag {
            reopenHandler?()
        }
        sender.windows.first(where: { $0.identifier?.rawValue.contains("settings") == true || $0.title == "TouchControls" })?
            .makeKeyAndOrderFront(nil)
        return true
    }
}

private struct WindowChromeConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            if let window = view.window {
                configure(window)
            }
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private func configure(_ window: NSWindow) {
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
    }
}

private struct RootSettingsHostView: View {
    @Bindable var coordinator: AppCoordinator
    let appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        MainSettingsView(coordinator: coordinator)
            .background(WindowChromeConfigurator())
            .onAppear {
                appDelegate.reopenHandler = { [openWindow] in
                    openWindow(id: "settings")
                }
                appDelegate.terminateHandler = { [coordinator] in
                    coordinator.flushPendingState()
                }
            }
    }
}

@main
struct TouchControlsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var coordinator = AppCoordinator()

    var body: some Scene {
        Window("TouchControls", id: "settings") {
            RootSettingsHostView(coordinator: coordinator, appDelegate: appDelegate)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 900, height: 640)
        .windowResizability(.contentMinSize)
    }
}
