import AppKit
import CoreGraphics
import Foundation
import ObjectiveC

public final class BrightnessController: @unchecked Sendable {
    private typealias DisplayGetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias DisplaySetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private typealias KBGetBrightnessIMP = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias KBSetBrightnessIMP = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

    private var displayGetFn: DisplayGetBrightnessFn?
    private var displaySetFn: DisplaySetBrightnessFn?

    private var kbClient: AnyObject?
    private var kbGetSelector: Selector?
    private var kbSetSelector: Selector?
    private var kbGetIMP: KBGetBrightnessIMP?
    private var kbSetIMP: KBSetBrightnessIMP?

    private var displayStepAccumulator: Double = 0
    private var keyboardStepAccumulator: Double = 0
    private let keyboardID: UInt64 = 1

    public init() {
        loadDisplayServices()
        loadCoreBrightness()
    }

    private func loadDisplayServices() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        guard let handle = dlopen(path, RTLD_LAZY) else { return }

        if let getSym = dlsym(handle, "DisplayServicesGetBrightness") {
            displayGetFn = unsafeBitCast(getSym, to: DisplayGetBrightnessFn.self)
        }
        if let setSym = dlsym(handle, "DisplayServicesSetBrightness") {
            displaySetFn = unsafeBitCast(setSym, to: DisplaySetBrightnessFn.self)
        }
    }

    private func loadCoreBrightness() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
        guard dlopen(path, RTLD_LAZY) != nil else { return }
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return }

        let client = cls.init()
        let getSel = NSSelectorFromString("brightnessForKeyboard:")
        let setSel = NSSelectorFromString("setBrightness:forKeyboard:")

        guard
            let getMethod = class_getInstanceMethod(cls, getSel),
            let setMethod = class_getInstanceMethod(cls, setSel)
        else { return }

        kbClient = client
        kbGetSelector = getSel
        kbSetSelector = setSel
        kbGetIMP = unsafeBitCast(method_getImplementation(getMethod), to: KBGetBrightnessIMP.self)
        kbSetIMP = unsafeBitCast(method_getImplementation(setMethod), to: KBSetBrightnessIMP.self)
    }

    // MARK: - Display Brightness

    public var supportsDirectDisplayBrightness: Bool {
        displayGetFn != nil && displaySetFn != nil
    }

    public func getDisplayBrightness() -> Float? {
        guard let fn = displayGetFn else { return nil }
        var value: Float = 0
        guard fn(CGMainDisplayID(), &value) == 0 else { return nil }
        return max(0, min(1, value))
    }

    @discardableResult
    public func setDisplayBrightness(_ value: Float) -> Float? {
        guard let setFn = displaySetFn else { return nil }
        let target = max(0, min(1, value))
        return setFn(CGMainDisplayID(), target) == 0 ? target : nil
    }

    @discardableResult
    public func adjustDisplayBrightness(by delta: Float) -> Float? {
        if let current = getDisplayBrightness(), let updated = setDisplayBrightness(current + delta) {
            return updated
        }

        // Fallback to media keys (step every ~0.0625)
        displayStepAccumulator += Double(delta)
        let stepThreshold = 0.0625
        while abs(displayStepAccumulator) >= stepThreshold {
            let up = displayStepAccumulator > 0
            MediaKeySender.postSystemKey(up ? MediaKeySender.brightnessUp : MediaKeySender.brightnessDown)
            displayStepAccumulator += up ? -stepThreshold : stepThreshold
        }
        return nil
    }

    // MARK: - Keyboard Backlight

    public var supportsDirectKeyboardBacklight: Bool {
        kbClient != nil && kbGetIMP != nil && kbSetIMP != nil
    }

    public func getKeyboardBacklight() -> Float? {
        guard let client = kbClient, let sel = kbGetSelector, let imp = kbGetIMP else { return nil }
        let value = imp(client, sel, keyboardID)
        return max(0, min(1, value))
    }

    @discardableResult
    public func setKeyboardBacklight(_ value: Float) -> Float? {
        guard let client = kbClient, let setSel = kbSetSelector, let setIMP = kbSetIMP else { return nil }
        let target = max(0, min(1, value))
        return setIMP(client, setSel, target, keyboardID) ? target : nil
    }

    @discardableResult
    public func adjustKeyboardBacklight(by delta: Float) -> Float? {
        if let current = getKeyboardBacklight(), let updated = setKeyboardBacklight(current + delta) {
            return updated
        }

        // Fallback to media keys
        keyboardStepAccumulator += Double(delta)
        let stepThreshold = 0.0625
        while abs(keyboardStepAccumulator) >= stepThreshold {
            let up = keyboardStepAccumulator > 0
            MediaKeySender.postSystemKey(up ? MediaKeySender.illuminationUp : MediaKeySender.illuminationDown)
            keyboardStepAccumulator += up ? -stepThreshold : stepThreshold
        }
        return nil
    }
}

public enum MediaKeySender {
    public static let brightnessUp: Int32 = 2
    public static let brightnessDown: Int32 = 3
    public static let play: Int32 = 16
    public static let next: Int32 = 17
    public static let previous: Int32 = 18
    public static let illuminationUp: Int32 = 21
    public static let illuminationDown: Int32 = 22

    public static func postSystemKey(_ key: Int32) {
        postSystemKeyEvent(key: key, down: true)
        postSystemKeyEvent(key: key, down: false)
    }

    private static func postSystemKeyEvent(key: Int32, down: Bool) {
        let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
        let data1 = Int((key << 16) | ((down ? 0xa : 0xb) << 8))
        guard let event = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: flags,
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: data1,
            data2: -1
        ) else { return }

        event.cgEvent?.post(tap: .cghidEventTap)
    }
}
