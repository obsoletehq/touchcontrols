import Foundation
import Observation
import ServiceManagement

@Observable
@MainActor
public final class LaunchAtLoginManager {
    public private(set) var isEnabled: Bool = false

    public init() {
        refreshStatus()
    }

    public func refreshStatus() {
        guard Bundle.main.bundlePath.hasSuffix(".app") else {
            isEnabled = false
            return
        }
        isEnabled = (SMAppService.mainApp.status == .enabled)
    }

    public func setEnabled(_ enabled: Bool) {
        guard Bundle.main.bundlePath.hasSuffix(".app") else {
            refreshStatus()
            return
        }

        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Keep UI synced with actual SMAppService status
        }
        refreshStatus()
    }
}
