import ApplicationServices
import CoreGraphics
import Foundation

private struct SuppressionState {
    var active: Bool = false
    var suppressScrollUntil: TimeInterval = 0
}

private final class TapState: @unchecked Sendable {
    let lock = NSLock()
    var state = SuppressionState()
    var eventTap: CFMachPort?
}

private let sharedTapState = TapState()
private let kGestureEventTypeRaw: UInt32 = 29 // NSEvent.EventType.gesture
private let kSwipeEventTypeRaw: UInt32 = 31 // NSEvent.EventType.swipe

private let cursorTapCallback: CGEventTapCallBack = { _, type, event, _ in
    // Re-enable tap automatically if macOS disables it due to timeout or user input
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        sharedTapState.lock.lock()
        let tap = sharedTapState.eventTap
        sharedTapState.lock.unlock()
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passUnretained(event)
    }

    let isSynthetic = event.getIntegerValueField(.eventSourceUserData) == CursorSuppressor.syntheticEventMarker

    sharedTapState.lock.lock()
    let current = sharedTapState.state
    sharedTapState.lock.unlock()

    let shouldBlock = CursorSuppressor.shouldSuppressEvent(
        type: type,
        isSynthetic: isSynthetic,
        isActive: current.active,
        suppressScrollUntil: current.suppressScrollUntil,
        now: ProcessInfo.processInfo.systemUptime
    )
    return shouldBlock ? nil : Unmanaged.passUnretained(event)
}

public final class CursorSuppressor: @unchecked Sendable {
    /// Marker attached to TouchControls' own synthetic scroll events so they bypass suppression.
    public static let syntheticEventMarker: Int64 = 0x5443_4843 // "TCHC"
    public static let gestureEventTypeRaw: UInt32 = kGestureEventTypeRaw
    public static let swipeEventTypeRaw: UInt32 = kSwipeEventTypeRaw

    public static let suppressedEventMask: CGEventMask = (1 << CGEventType.mouseMoved.rawValue)
        | (1 << CGEventType.leftMouseDragged.rawValue)
        | (1 << CGEventType.rightMouseDragged.rawValue)
        | (1 << CGEventType.otherMouseDragged.rawValue)
        | (1 << CGEventType.scrollWheel.rawValue)
        | (1 << kGestureEventTypeRaw)
        | (1 << kSwipeEventTypeRaw)

    public static func shouldSuppressEvent(
        type: CGEventType,
        isSynthetic: Bool,
        isActive: Bool,
        suppressScrollUntil: TimeInterval,
        now: TimeInterval
    ) -> Bool {
        // Never block TouchControls' own synthetic events (e.g. scroll actions)
        if isSynthetic {
            return false
        }

        let isPointer = type == .mouseMoved
            || type == .leftMouseDragged
            || type == .rightMouseDragged
            || type == .otherMouseDragged
        let isScroll = type == .scrollWheel
        let isGesture = type.rawValue == kGestureEventTypeRaw || type.rawValue == kSwipeEventTypeRaw

        if isActive && (isPointer || isScroll || isGesture) {
            return true
        }

        if (isScroll || isGesture) && suppressScrollUntil > 0 && now < suppressScrollUntil {
            return true
        }

        return false
    }

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    public private(set) var isActive: Bool = false

    public init() {}

    deinit {
        stop()
    }

    public static var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    public static func requestAccessibilityPermission() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    /// Updates trackpad input suppression. When `preserveScrollTail` is true, residual
    /// scrollWheel inertia events are also blocked for 200ms after a multi-finger gesture ends.
    public func setSuppressionState(active: Bool, preserveScrollTail: Bool) {
        sharedTapState.lock.lock()
        let wasActive = sharedTapState.state.active
        sharedTapState.state.active = active
        if active {
            sharedTapState.state.suppressScrollUntil = 0
        } else if wasActive && preserveScrollTail {
            sharedTapState.state.suppressScrollUntil = ProcessInfo.processInfo.systemUptime + 0.20
        }
        sharedTapState.lock.unlock()
    }

    public func start() {
        guard !isActive, Self.hasAccessibilityPermission else { return }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: Self.suppressedEventMask,
            callback: cursorTapCallback,
            userInfo: nil
        ) else {
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        sharedTapState.lock.lock()
        sharedTapState.eventTap = tap
        sharedTapState.lock.unlock()
        isActive = true
    }

    public func stop() {
        setSuppressionState(active: false, preserveScrollTail: false)
        sharedTapState.lock.lock()
        sharedTapState.eventTap = nil
        sharedTapState.lock.unlock()

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isActive = false
    }

    public func restart() {
        stop()
        start()
    }
}
