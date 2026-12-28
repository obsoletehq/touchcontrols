import CoreGraphics
import Foundation

// Exact 64-bit MultitouchSupport struct layout
private struct MTPoint {
    var x: Float
    var y: Float
}

private struct MTVector {
    var position: MTPoint
    var velocity: MTPoint
}

private struct MTTouch {
    var frame: Int32
    var timestamp: Double
    var pathIndex: Int32
    var state: Int32
    var fingerID: Int32
    var handID: Int32
    var normalizedVector: MTVector
    var zTotal: Float
    var field9: Int32
    var angle: Float
    var majorAxis: Float
    var minorAxis: Float
    var absoluteVector: MTVector
    var field14: Int32
    var field15: Int32
    var zDensity: Float
}

private typealias MTDeviceRef = UnsafeMutableRawPointer
private typealias MTContactCallback = @convention(c) (
    MTDeviceRef?,
    UnsafeMutableRawPointer?,
    Int32,
    Double,
    Int32
) -> Int32

private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
private typealias MTRegisterContactFrameCallbackFn = @convention(c) (MTDeviceRef, MTContactCallback) -> Void
private typealias MTUnregisterContactFrameCallbackFn = @convention(c) (MTDeviceRef, MTContactCallback) -> Void
private typealias MTDeviceStartFn = @convention(c) (MTDeviceRef, Int32) -> Void
private typealias MTDeviceStopFn = @convention(c) (MTDeviceRef) -> Void

private struct RawTouchFrame {
    let touches: [TouchPoint]
    let timestamp: Double
}

/// Non-generic, tiny-stack-safe relay between `mt_ThreadedMTEntry` and a dedicated worker queue.
/// Never calls Swift `Task.init` or generic closure reabstraction thunks on the HID callback thread.
private final class FrameRelay: @unchecked Sendable {
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "com.touchcontrols.multitouch", qos: .userInteractive)
    private var handler: (@Sendable (TouchFrame) -> Void)?
    private var pendingFrames: [RawTouchFrame] = []
    private var isDrainScheduled = false
    private let maxBufferedFrames = 8

    func setHandler(_ newHandler: (@Sendable (TouchFrame) -> Void)?) {
        lock.lock()
        handler = newHandler
        if newHandler == nil {
            pendingFrames.removeAll()
        }
        lock.unlock()
    }

    func enqueue(touches: [TouchPoint], timestamp: Double) {
        lock.lock()
        guard handler != nil else {
            lock.unlock()
            return
        }
        if pendingFrames.count >= maxBufferedFrames {
            pendingFrames.removeFirst(pendingFrames.count - maxBufferedFrames + 1)
        }
        pendingFrames.append(RawTouchFrame(touches: touches, timestamp: timestamp))
        let shouldSchedule = !isDrainScheduled
        if shouldSchedule {
            isDrainScheduled = true
        }
        lock.unlock()

        if shouldSchedule {
            queue.async(execute: drain)
        }
    }

    private func drain() {
        while true {
            lock.lock()
            guard !pendingFrames.isEmpty, let activeHandler = handler else {
                isDrainScheduled = false
                lock.unlock()
                return
            }
            let batch = pendingFrames
            pendingFrames.removeAll(keepingCapacity: true)
            lock.unlock()

            for raw in batch {
                let modifiers: ModifierFlagsSnapshot
                if raw.touches.contains(where: \.isTouching) {
                    let flags = CGEventSource.flagsState(.hidSystemState)
                    modifiers = ModifierFlagsSnapshot(cgFlags: flags)
                } else {
                    modifiers = .none
                }
                let frame = TouchFrame(
                    touches: raw.touches,
                    timestamp: raw.timestamp,
                    modifiers: modifiers
                )
                activeHandler(frame)
            }
        }
    }
}

private let sharedRelay = FrameRelay()

private let contactFrameCallback: MTContactCallback = { _, touchesRawPtr, count, timestamp, _ in
    var points: [TouchPoint] = []
    if let rawPtr = touchesRawPtr, count > 0 {
        let clampedCount = min(Int(count), 16)
        let ptr = rawPtr.assumingMemoryBound(to: MTTouch.self)
        points.reserveCapacity(clampedCount)
        for i in 0..<clampedCount {
            let touch = ptr[i]
            let x = Double(touch.normalizedVector.position.x)
            let y = Double(touch.normalizedVector.position.y)
            guard x.isFinite, y.isFinite else { continue }
            let size = touch.majorAxis.isFinite ? Double(touch.majorAxis) : 0
            points.append(
                TouchPoint(
                    id: touch.fingerID,
                    x: x,
                    y: y,
                    state: touch.state,
                    size: size
                )
            )
        }
    }

    sharedRelay.enqueue(touches: points, timestamp: timestamp)
    return 0
}

public final class MultitouchBridge: @unchecked Sendable {
    public private(set) var isAvailable: Bool = false
    public private(set) var isRunning: Bool = false
    public private(set) var deviceCount: Int = 0
    public private(set) var statusMessage: String = "Not initialized"

    private var devices: [MTDeviceRef] = []
    private var retainedDevicesArray: CFArray?

    private var createListFn: MTDeviceCreateListFn?
    private var registerFn: MTRegisterContactFrameCallbackFn?
    private var unregisterFn: MTUnregisterContactFrameCallbackFn?
    private var startFn: MTDeviceStartFn?
    private var stopFn: MTDeviceStopFn?

    public init() {
        loadFramework()
    }

    deinit {
        stop()
    }

    private func loadFramework() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_LAZY) else {
            isAvailable = false
            statusMessage = "MultitouchSupport framework unavailable"
            return
        }

        guard
            let createListSym = dlsym(handle, "MTDeviceCreateList"),
            let registerSym = dlsym(handle, "MTRegisterContactFrameCallback"),
            let unregisterSym = dlsym(handle, "MTUnregisterContactFrameCallback"),
            let startSym = dlsym(handle, "MTDeviceStart"),
            let stopSym = dlsym(handle, "MTDeviceStop")
        else {
            isAvailable = false
            statusMessage = "Required MultitouchSupport symbols not found"
            return
        }

        createListFn = unsafeBitCast(createListSym, to: MTDeviceCreateListFn.self)
        registerFn = unsafeBitCast(registerSym, to: MTRegisterContactFrameCallbackFn.self)
        unregisterFn = unsafeBitCast(unregisterSym, to: MTUnregisterContactFrameCallbackFn.self)
        startFn = unsafeBitCast(startSym, to: MTDeviceStartFn.self)
        stopFn = unsafeBitCast(stopSym, to: MTDeviceStopFn.self)
        isAvailable = true
        statusMessage = "Ready"
    }

    public func start(onFrame: @escaping @Sendable (TouchFrame) -> Void) {
        guard isAvailable, !isRunning else { return }
        guard
            let createListFn,
            let registerFn,
            let startFn
        else { return }

        sharedRelay.setHandler(onFrame)

        guard let cfArray = createListFn()?.takeRetainedValue() else {
            sharedRelay.setHandler(nil)
            deviceCount = 0
            statusMessage = "No multitouch trackpad detected"
            return
        }

        let count = CFArrayGetCount(cfArray)
        var foundDevices: [MTDeviceRef] = []
        foundDevices.reserveCapacity(count)

        for i in 0..<count {
            if let raw = CFArrayGetValueAtIndex(cfArray, i) {
                let device = UnsafeMutableRawPointer(mutating: raw)
                foundDevices.append(device)
                registerFn(device, contactFrameCallback)
                startFn(device, 0)
            }
        }

        // Retain the CFArray so MTDeviceRef pointers stay valid until stop()
        retainedDevicesArray = foundDevices.isEmpty ? nil : cfArray
        devices = foundDevices
        deviceCount = foundDevices.count
        isRunning = !foundDevices.isEmpty
        if !isRunning {
            sharedRelay.setHandler(nil)
        }
        statusMessage = foundDevices.isEmpty
            ? "No multitouch trackpad detected"
            : "Monitoring \(foundDevices.count) trackpad\(foundDevices.count == 1 ? "" : "s")"
    }

    public func restart(onFrame: @escaping @Sendable (TouchFrame) -> Void) {
        stop()
        start(onFrame: onFrame)
    }

    public func stop() {
        guard isRunning || !devices.isEmpty || retainedDevicesArray != nil else { return }

        if let unregisterFn, let stopFn {
            for device in devices {
                unregisterFn(device, contactFrameCallback)
                stopFn(device)
            }
        }

        devices.removeAll()
        retainedDevicesArray = nil
        sharedRelay.setHandler(nil)
        isRunning = false
        statusMessage = "Paused"
    }
}
