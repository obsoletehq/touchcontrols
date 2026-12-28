import AppKit
import CoreGraphics
import Foundation

public struct HUDFeedback: Equatable, Sendable {
    public let icon: String
    public let title: String
    public let value: Double?
    public let detail: String?

    public init(icon: String, title: String, value: Double? = nil, detail: String? = nil) {
        self.icon = icon
        self.title = title
        self.value = value
        self.detail = detail
    }
}

private typealias CoreDockSendNotificationFn = @convention(c) (CFString, UnsafeMutableRawPointer?) -> Int32
private typealias SACLockScreenImmediateFn = @convention(c) () -> Void

private enum PrivateSystemBridge {
    static let coreDockSendNotification: CoreDockSendNotificationFn? = {
        let path = "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        guard let handle = dlopen(path, RTLD_LAZY),
              let sym = dlsym(handle, "CoreDockSendNotification") else { return nil }
        return unsafeBitCast(sym, to: CoreDockSendNotificationFn.self)
    }()

    static let lockScreenImmediate: SACLockScreenImmediateFn? = {
        let path = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
        guard let handle = dlopen(path, RTLD_LAZY),
              let sym = dlsym(handle, "SACLockScreenImmediate") else { return nil }
        return unsafeBitCast(sym, to: SACLockScreenImmediateFn.self)
    }()
}

@MainActor
public final class SystemActionExecutor {
    public let audioController = AudioController()
    public let brightnessController = BrightnessController()

    private let ioQueue = DispatchQueue(label: "com.touchcontrols.systemio", qos: .userInteractive)

    // Cached continuous levels during an active slide (eliminates get+set IPC on every frame)
    private var cachedVolume: Float?
    private var cachedDisplayBrightness: Float?
    private var cachedKeyboardBacklight: Float?
    private var cacheTimestamp: TimeInterval = 0
    private let cacheTTL: TimeInterval = 0.6

    // Coalescing timers so 240Hz HID streams emit smooth ~40Hz hardware writes
    private var pendingVolumeTarget: Float?
    private var pendingDisplayTarget: Float?
    private var pendingKeyboardTarget: Float?
    private var lastVolumeWriteTime: TimeInterval = 0
    private var lastDisplayWriteTime: TimeInterval = 0
    private var lastKeyboardWriteTime: TimeInterval = 0
    private let minWriteInterval: TimeInterval = 0.025

    private var lastHapticStep: Int = -1
    private var lastHapticTime: TimeInterval = 0

    public init() {}

    public func execute(event: GestureEvent, globalSettings: AppSettings) -> HUDFeedback? {
        switch event {
        case .continuous(let config, let delta):
            return handleContinuous(config: config, delta: delta, globalSettings: globalSettings)
        case .discrete(let config, let action, _):
            return handleDiscrete(
                action: action,
                wantsHaptics: globalSettings.hapticFeedback && config.hapticFeedback,
                wantsHUD: globalSettings.showHUD && config.showHUD
            )
        case .gestureEnded:
            flushPendingWrites()
            invalidateCaches()
            lastHapticStep = -1
            return nil
        }
    }

    /// Flushes any coalesced volume/brightness writes immediately (called on pause/shutdown).
    public func flushPendingWrites() {
        if let vol = pendingVolumeTarget {
            pendingVolumeTarget = nil
            let audio = audioController
            ioQueue.async { audio.setVolume(vol) }
        }
        if let disp = pendingDisplayTarget {
            pendingDisplayTarget = nil
            let brightness = brightnessController
            ioQueue.async { _ = brightness.setDisplayBrightness(disp) }
        }
        if let kb = pendingKeyboardTarget {
            pendingKeyboardTarget = nil
            let brightness = brightnessController
            ioQueue.async { _ = brightness.setKeyboardBacklight(kb) }
        }
    }

    /// Clears cached hardware levels so the next slide reads fresh state (e.g. after sleep/wake).
    public func resetCaches() {
        flushPendingWrites()
        invalidateCaches()
        lastHapticStep = -1
    }

    /// Triggers any action immediately (used by the "Test Action" button in Settings).
    @discardableResult
    public func testAction(_ action: GestureAction, globalSettings: AppSettings) -> HUDFeedback? {
        if action.isContinuous {
            let dummy = GestureConfig(name: "Test", edge: .right, action: action)
            return handleContinuous(config: dummy, delta: 0.06, globalSettings: globalSettings)
        }
        return handleDiscrete(
            action: action,
            wantsHaptics: globalSettings.hapticFeedback,
            wantsHUD: globalSettings.showHUD
        )
    }

    private func invalidateCaches() {
        cachedVolume = nil
        cachedDisplayBrightness = nil
        cachedKeyboardBacklight = nil
        cacheTimestamp = 0
    }

    private func refreshCacheExpiry() {
        let now = ProcessInfo.processInfo.systemUptime
        if (now - cacheTimestamp) > cacheTTL {
            invalidateCaches()
        }
        cacheTimestamp = now
    }

    private func handleContinuous(
        config: GestureConfig,
        delta: Double,
        globalSettings: AppSettings
    ) -> HUDFeedback? {
        refreshCacheExpiry()
        let wantsHaptics = globalSettings.hapticFeedback && config.hapticFeedback
        let wantsHUD = globalSettings.showHUD && config.showHUD
        let now = ProcessInfo.processInfo.systemUptime

        switch config.action {
        case .systemVolume:
            let base = cachedVolume ?? audioController.getVolume() ?? 0.5
            let target = max(0, min(1, base + Float(delta)))
            cachedVolume = target
            pendingVolumeTarget = target

            if (now - lastVolumeWriteTime) >= minWriteInterval {
                lastVolumeWriteTime = now
                let valueToWrite = target
                pendingVolumeTarget = nil
                let audio = audioController
                ioQueue.async { audio.setVolume(valueToWrite) }
            }

            if wantsHaptics {
                emitSteppedHaptic(for: Double(target))
            }
            let icon = volumeIcon(for: target)
            return wantsHUD ? HUDFeedback(
                icon: icon,
                title: "Volume",
                value: Double(target),
                detail: "\(Int((target * 100).rounded()))%"
            ) : nil

        case .displayBrightness:
            if brightnessController.supportsDirectDisplayBrightness {
                let base = cachedDisplayBrightness ?? brightnessController.getDisplayBrightness() ?? 0.5
                let target = max(0, min(1, base + Float(delta)))
                cachedDisplayBrightness = target
                pendingDisplayTarget = target

                if (now - lastDisplayWriteTime) >= minWriteInterval {
                    lastDisplayWriteTime = now
                    let valueToWrite = target
                    pendingDisplayTarget = nil
                    let brightness = brightnessController
                    ioQueue.async { _ = brightness.setDisplayBrightness(valueToWrite) }
                }

                if wantsHaptics {
                    emitSteppedHaptic(for: Double(target))
                }
                let icon = target < 0.35 ? "sun.min.fill" : "sun.max.fill"
                return wantsHUD ? HUDFeedback(
                    icon: icon,
                    title: "Display Brightness",
                    value: Double(target),
                    detail: "\(Int((target * 100).rounded()))%"
                ) : nil
            } else {
                let d = Float(delta)
                let brightness = brightnessController
                ioQueue.async { _ = brightness.adjustDisplayBrightness(by: d) }
                return wantsHUD ? HUDFeedback(icon: "sun.max.fill", title: "Display Brightness") : nil
            }

        case .keyboardBacklight:
            if brightnessController.supportsDirectKeyboardBacklight {
                let base = cachedKeyboardBacklight ?? brightnessController.getKeyboardBacklight() ?? 0.5
                let target = max(0, min(1, base + Float(delta)))
                cachedKeyboardBacklight = target
                pendingKeyboardTarget = target

                if (now - lastKeyboardWriteTime) >= minWriteInterval {
                    lastKeyboardWriteTime = now
                    let valueToWrite = target
                    pendingKeyboardTarget = nil
                    let brightness = brightnessController
                    ioQueue.async { _ = brightness.setKeyboardBacklight(valueToWrite) }
                }

                if wantsHaptics {
                    emitSteppedHaptic(for: Double(target))
                }
                let icon = target <= 0.01 ? "light.min" : "light.max"
                return wantsHUD ? HUDFeedback(
                    icon: icon,
                    title: "Keyboard Backlight",
                    value: Double(target),
                    detail: "\(Int((target * 100).rounded()))%"
                ) : nil
            } else {
                let d = Float(delta)
                let brightness = brightnessController
                ioQueue.async { _ = brightness.adjustKeyboardBacklight(by: d) }
                return wantsHUD ? HUDFeedback(icon: "light.max", title: "Keyboard Backlight") : nil
            }

        case .scrollVertical:
            postScroll(dx: 0, dy: Int32((delta * 180).rounded()))
            return nil

        case .scrollHorizontal:
            postScroll(dx: Int32((delta * 180).rounded()), dy: 0)
            return nil

        default:
            return nil
        }
    }

    private func handleDiscrete(
        action: GestureAction,
        wantsHaptics: Bool,
        wantsHUD: Bool
    ) -> HUDFeedback? {
        if wantsHaptics {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }

        switch action {
        case .playPause:
            MediaKeySender.postSystemKey(MediaKeySender.play)
            return wantsHUD ? HUDFeedback(icon: "playpause.fill", title: "Play / Pause") : nil

        case .nextTrack:
            MediaKeySender.postSystemKey(MediaKeySender.next)
            return wantsHUD ? HUDFeedback(icon: "forward.fill", title: "Next Track") : nil

        case .previousTrack:
            MediaKeySender.postSystemKey(MediaKeySender.previous)
            return wantsHUD ? HUDFeedback(icon: "backward.fill", title: "Previous Track") : nil

        case .toggleMute:
            // Drop any queued volume write so mute isn't immediately undone by auto-unmute
            pendingVolumeTarget = nil
            invalidateCaches()
            let nextMuted = !(audioController.isMuted() ?? false)
            let audio = audioController
            ioQueue.async { audio.setMuted(nextMuted) }
            return wantsHUD ? HUDFeedback(
                icon: nextMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                title: nextMuted ? "Muted" : "Unmuted"
            ) : nil

        case .missionControl:
            if let send = PrivateSystemBridge.coreDockSendNotification {
                _ = send("com.apple.expose.awake" as CFString, nil)
            } else {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
            }
            return wantsHUD ? HUDFeedback(icon: "squares.leading.rectangle", title: "Mission Control") : nil

        case .appExpose:
            if let send = PrivateSystemBridge.coreDockSendNotification {
                _ = send("com.apple.expose.front.awake" as CFString, nil)
            } else {
                postKeyCombo(keyCode: 125, flags: [.maskControl, .maskSecondaryFn])
            }
            return wantsHUD ? HUDFeedback(icon: "rectangle.3.group", title: "App Exposé") : nil

        case .showDesktop:
            if let send = PrivateSystemBridge.coreDockSendNotification {
                _ = send("com.apple.showdesktop.awake" as CFString, nil)
            } else {
                postKeyCombo(keyCode: 103, flags: [])
            }
            return wantsHUD ? HUDFeedback(icon: "menubar.dock.rectangle", title: "Show Desktop") : nil

        case .switchSpaceLeft:
            postKeyCombo(keyCode: 123, flags: [.maskControl, .maskSecondaryFn])
            return wantsHUD ? HUDFeedback(icon: "arrow.left.square", title: "Previous Space") : nil

        case .switchSpaceRight:
            postKeyCombo(keyCode: 124, flags: [.maskControl, .maskSecondaryFn])
            return wantsHUD ? HUDFeedback(icon: "arrow.right.square", title: "Next Space") : nil

        case .navigateBack:
            postKeyCombo(keyCode: 33, flags: .maskCommand) // Cmd + [
            return wantsHUD ? HUDFeedback(icon: "chevron.left.circle", title: "Back") : nil

        case .navigateForward:
            postKeyCombo(keyCode: 30, flags: .maskCommand) // Cmd + ]
            return wantsHUD ? HUDFeedback(icon: "chevron.right.circle", title: "Forward") : nil

        case .zoomIn:
            postKeyCombo(keyCode: 24, flags: .maskCommand) // Cmd + =
            return wantsHUD ? HUDFeedback(icon: "plus.magnifyingglass", title: "Zoom In") : nil

        case .zoomOut:
            postKeyCombo(keyCode: 27, flags: .maskCommand) // Cmd + -
            return wantsHUD ? HUDFeedback(icon: "minus.magnifyingglass", title: "Zoom Out") : nil

        case .lockScreen:
            if let lock = PrivateSystemBridge.lockScreenImmediate {
                lock()
            } else {
                postKeyCombo(keyCode: 12, flags: [.maskCommand, .maskControl])
            }
            return wantsHUD ? HUDFeedback(icon: "lock.fill", title: "Lock Screen") : nil

        case .sleepDisplay:
            runShell("/usr/bin/pmset displaysleepnow")
            return wantsHUD ? HUDFeedback(icon: "moon.fill", title: "Sleep Display") : nil

        case .customShortcut(let shortcut):
            var flags: CGEventFlags = []
            if shortcut.command { flags.insert(.maskCommand) }
            if shortcut.option { flags.insert(.maskAlternate) }
            if shortcut.control { flags.insert(.maskControl) }
            if shortcut.shift { flags.insert(.maskShift) }
            postKeyCombo(keyCode: shortcut.keyCode, flags: flags)
            return wantsHUD ? HUDFeedback(icon: "command", title: shortcut.displayString) : nil

        case .shellCommand(let command):
            let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            runShell(trimmed)
            return wantsHUD ? HUDFeedback(icon: "terminal.fill", title: "Command Executed", detail: String(trimmed.prefix(24))) : nil

        default:
            return nil
        }
    }

    private func volumeIcon(for level: Float) -> String {
        if level <= 0.005 { return "speaker.slash.fill" }
        if level < 0.33 { return "speaker.wave.1.fill" }
        if level < 0.66 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    private func emitSteppedHaptic(for level: Double) {
        let step = Int((level * 16.0).rounded())
        let now = ProcessInfo.processInfo.systemUptime
        if step != lastHapticStep && (now - lastHapticTime) > 0.045 {
            lastHapticStep = step
            lastHapticTime = now
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    private func postKeyCombo(keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return }
        guard
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return }

        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private func postScroll(dx: Int32, dy: Int32) {
        guard let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: dy,
            wheel2: dx,
            wheel3: 0
        ) else { return }
        event.setIntegerValueField(.eventSourceUserData, value: CursorSuppressor.syntheticEventMarker)
        event.post(tap: .cghidEventTap)
    }

    private func runShell(_ command: String) {
        Task.detached(priority: .utility) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/zsh")
            process.arguments = ["-lc", command]
            try? process.run()
        }
    }
}
