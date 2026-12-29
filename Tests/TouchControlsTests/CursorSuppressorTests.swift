import CoreGraphics
import Testing
@testable import TouchControlsCore

@Suite("CursorSuppressor Tests")
struct CursorSuppressorTests {
    @Test("Suppressed event mask includes gesture and swipe events")
    func eventMaskIncludesGestureAndSwipe() {
        let mask = CursorSuppressor.suppressedEventMask
        #expect((mask & (1 << CursorSuppressor.gestureEventTypeRaw)) != 0)
        #expect((mask & (1 << CursorSuppressor.swipeEventTypeRaw)) != 0)
        #expect((mask & (1 << CGEventType.scrollWheel.rawValue)) != 0)
        #expect((mask & (1 << CGEventType.mouseMoved.rawValue)) != 0)
    }

    @Test("Suppresses swipe, gesture, scroll, and pointer events while active")
    func suppressesWhileActive() {
        let gestureType = CGEventType(rawValue: CursorSuppressor.gestureEventTypeRaw)!
        let swipeType = CGEventType(rawValue: CursorSuppressor.swipeEventTypeRaw)!

        #expect(CursorSuppressor.shouldSuppressEvent(type: swipeType, isSynthetic: false, isActive: true, suppressScrollUntil: 0, now: 10.0) == true)
        #expect(CursorSuppressor.shouldSuppressEvent(type: gestureType, isSynthetic: false, isActive: true, suppressScrollUntil: 0, now: 10.0) == true)
        #expect(CursorSuppressor.shouldSuppressEvent(type: .scrollWheel, isSynthetic: false, isActive: true, suppressScrollUntil: 0, now: 10.0) == true)
        #expect(CursorSuppressor.shouldSuppressEvent(type: .mouseMoved, isSynthetic: false, isActive: true, suppressScrollUntil: 0, now: 10.0) == true)
        #expect(CursorSuppressor.shouldSuppressEvent(type: .keyDown, isSynthetic: false, isActive: true, suppressScrollUntil: 0, now: 10.0) == false)
    }

    @Test("Never suppresses synthetic events even while active")
    func allowsSyntheticEvents() {
        let swipeType = CGEventType(rawValue: CursorSuppressor.swipeEventTypeRaw)!
        #expect(CursorSuppressor.shouldSuppressEvent(type: .scrollWheel, isSynthetic: true, isActive: true, suppressScrollUntil: 20.0, now: 10.0) == false)
        #expect(CursorSuppressor.shouldSuppressEvent(type: swipeType, isSynthetic: true, isActive: true, suppressScrollUntil: 20.0, now: 10.0) == false)
    }

    @Test("Tail window suppresses residual scroll, gesture, and swipe events but allows pointer movement")
    func tailWindowSuppressesInertiaEvents() {
        let gestureType = CGEventType(rawValue: CursorSuppressor.gestureEventTypeRaw)!
        let swipeType = CGEventType(rawValue: CursorSuppressor.swipeEventTypeRaw)!

        #expect(CursorSuppressor.shouldSuppressEvent(type: .scrollWheel, isSynthetic: false, isActive: false, suppressScrollUntil: 10.2, now: 10.1) == true)
        #expect(CursorSuppressor.shouldSuppressEvent(type: gestureType, isSynthetic: false, isActive: false, suppressScrollUntil: 10.2, now: 10.1) == true)
        #expect(CursorSuppressor.shouldSuppressEvent(type: swipeType, isSynthetic: false, isActive: false, suppressScrollUntil: 10.2, now: 10.1) == true)
        #expect(CursorSuppressor.shouldSuppressEvent(type: .mouseMoved, isSynthetic: false, isActive: false, suppressScrollUntil: 10.2, now: 10.1) == false)
        #expect(CursorSuppressor.shouldSuppressEvent(type: swipeType, isSynthetic: false, isActive: false, suppressScrollUntil: 10.2, now: 10.3) == false)
    }
}
