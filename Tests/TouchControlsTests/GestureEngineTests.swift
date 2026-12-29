import Foundation
import Testing
@testable import TouchControlsCore

@Suite("GestureEngine Tests")
struct GestureEngineTests {
    @Test("Right edge 1-finger bottom-to-top adjusts volume continuously")
    func rightEdgeVolumeContinuous() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        // Begin touch on right edge (x = 0.94, y = 0.30)
        var events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.30)]),
            settings: settings
        )
        #expect(events.isEmpty)

        // Small movement below deadzone (0.025)
        events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.31)]),
            settings: settings
        )
        #expect(events.isEmpty)

        // Move past deadzone upward
        events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.40)]),
            settings: settings
        )
        #expect(events.count == 1)
        if case .continuous(let config, let delta) = events[0] {
            #expect(config.action == .systemVolume)
            #expect(delta > 0)
        } else {
            Issue.record("Expected continuous volume event")
        }

        // Lift finger ends session
        events = engine.process(frame: TouchFrame(touches: []), settings: settings)
        #expect(events.count == 1)
        if case .gestureEnded = events[0] {
            // ok
        } else {
            Issue.record("Expected gestureEnded event")
        }
    }

    @Test("Left edge 1-finger top-to-bottom produces negative brightness delta")
    func leftEdgeBrightnessDecrease() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.05, y: 0.70)]),
            settings: settings
        )
        let events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.05, y: 0.55)]),
            settings: settings
        )
        #expect(events.count == 1)
        if case .continuous(let config, let delta) = events[0] {
            #expect(config.action == .displayBrightness)
            #expect(delta < 0)
        } else {
            Issue.record("Expected continuous brightness event")
        }
    }

    @Test("Top edge 2-finger left-to-right adjusts keyboard backlight")
    func topEdgeKeyboardBacklight() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        _ = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.30, y: 0.94),
                TouchPoint(id: 2, x: 0.38, y: 0.93)
            ]),
            settings: settings
        )
        let events = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.45, y: 0.94),
                TouchPoint(id: 2, x: 0.53, y: 0.93)
            ]),
            settings: settings
        )
        #expect(events.count == 1)
        if case .continuous(let config, let delta) = events[0] {
            #expect(config.action == .keyboardBacklight)
            #expect(delta > 0)
        } else {
            Issue.record("Expected continuous keyboard backlight event")
        }
    }

    @Test("Bottom edge 2-finger bidirectional discrete fires once per swipe")
    func bottomEdgeDiscreteMediaSkip() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        // Swipe right -> Next Track
        _ = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.35, y: 0.06),
                TouchPoint(id: 2, x: 0.42, y: 0.06)
            ]),
            settings: settings
        )
        let first = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.50, y: 0.06),
                TouchPoint(id: 2, x: 0.57, y: 0.06)
            ]),
            settings: settings
        )
        #expect(first.count == 1)
        if case .discrete(_, let action, let isPositive) = first[0] {
            #expect(action == .nextTrack)
            #expect(isPositive == true)
        } else {
            Issue.record("Expected discrete nextTrack event")
        }

        // Continuing same swipe must NOT re-fire
        let repeated = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.65, y: 0.06),
                TouchPoint(id: 2, x: 0.72, y: 0.06)
            ]),
            settings: settings
        )
        #expect(repeated.isEmpty)

        // Lift off and swipe left -> Previous Track
        _ = engine.process(frame: TouchFrame(touches: []), settings: settings)
        _ = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.60, y: 0.06),
                TouchPoint(id: 2, x: 0.67, y: 0.06)
            ]),
            settings: settings
        )
        let second = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.45, y: 0.06),
                TouchPoint(id: 2, x: 0.52, y: 0.06)
            ]),
            settings: settings
        )
        #expect(second.count == 1)
        if case .discrete(_, let action, let isPositive) = second[0] {
            #expect(action == .previousTrack)
            #expect(isPositive == false)
        } else {
            Issue.record("Expected discrete previousTrack event")
        }
    }

    @Test("Invert direction flips continuous delta sign")
    func invertDirectionWorks() {
        let engine = GestureEngine()
        var settings = AppSettings.defaults
        settings.gestures[0].invertDirection = true

        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.30)]),
            settings: settings
        )
        let events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.45)]),
            settings: settings
        )
        #expect(events.count == 1)
        if case .continuous(_, let delta) = events[0] {
            #expect(delta < 0)
        } else {
            Issue.record("Expected inverted continuous event")
        }
    }

    @Test("Corner touches outside active span are ignored")
    func cornerSpanExclusion() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        // Right edge corner (y = 0.02 < spanStart 0.08)
        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.95, y: 0.02)]),
            settings: settings
        )
        let events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.95, y: 0.25)]),
            settings: settings
        )
        #expect(events.isEmpty)
    }

    @Test("Disabled global switch emits no events")
    func globalDisableBlocksGestures() {
        let engine = GestureEngine()
        var settings = AppSettings.defaults
        settings.isEnabled = false

        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.30)]),
            settings: settings
        )
        let events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.50)]),
            settings: settings
        )
        #expect(events.isEmpty)
    }

    @Test("Starting in center and drifting into right edge does NOT trigger volume")
    func centerToEdgeDoesNotMisdetect() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        // Finger starts in middle of trackpad
        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.50, y: 0.40)], timestamp: 1.00),
            settings: settings
        )
        // Drifts into right edge zone and slides up
        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.42)], timestamp: 1.02),
            settings: settings
        )
        let events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.65)], timestamp: 1.06),
            settings: settings
        )
        #expect(events.isEmpty)
    }

    @Test("Starting on right edge and dragging inward rejects until lift-off")
    func inwardDragRejects() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.50)], timestamp: 1.00),
            settings: settings
        )
        // Drag strongly inward toward center
        let inward = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.78, y: 0.51)], timestamp: 1.03),
            settings: settings
        )
        #expect(inward.isEmpty)

        // Even sliding vertically afterward must remain rejected until fingers lift
        let after = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.75)], timestamp: 1.08),
            settings: settings
        )
        #expect(after.isEmpty)
    }

    @Test("2-finger gesture upgrades cleanly when fingers land 20ms apart")
    func twoFingerStaggeredLandingUpgrades() {
        let engine = GestureEngine()
        var settings = AppSettings.defaults
        // Add a 1-finger top-edge gesture alongside the default 2-finger top-edge keyboard backlight
        settings.gestures.append(
            GestureConfig(
                name: "Top 1F",
                isEnabled: true,
                edge: .top,
                fingerCount: .one,
                direction: .bidirectional,
                action: .displayBrightness
            )
        )

        // Finger 1 lands at t = 1.000
        let f1 = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.35, y: 0.94)], timestamp: 1.000),
            settings: settings
        )
        #expect(f1.isEmpty)

        // Finger 2 lands 20ms later
        let f2 = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.36, y: 0.94),
                TouchPoint(id: 2, x: 0.43, y: 0.93)
            ], timestamp: 1.020),
            settings: settings
        )
        #expect(f2.isEmpty)

        // Both slide right -> must trigger 2-finger keyboardBacklight, NOT 1-finger displayBrightness
        let moved = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.52, y: 0.94),
                TouchPoint(id: 2, x: 0.59, y: 0.93)
            ], timestamp: 1.060),
            settings: settings
        )
        #expect(moved.count == 1)
        if case .continuous(let config, let delta) = moved[0] {
            #expect(config.action == .keyboardBacklight)
            #expect(delta > 0)
        } else {
            Issue.record("Expected 2-finger keyboardBacklight event")
        }
    }

    @Test("Lifting 1 finger early at end of 2-finger gesture does not trigger 1-finger gesture")
    func asynchronousLiftOffDoesNotMisdetect() {
        let engine = GestureEngine()
        var settings = AppSettings.defaults
        settings.gestures.append(
            GestureConfig(
                name: "Top 1F",
                isEnabled: true,
                edge: .top,
                fingerCount: .one,
                direction: .bidirectional,
                action: .systemVolume
            )
        )

        // Start & lock 2-finger gesture on top edge
        _ = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.30, y: 0.94),
                TouchPoint(id: 2, x: 0.38, y: 0.93)
            ], timestamp: 2.000),
            settings: settings
        )
        let active = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.45, y: 0.94),
                TouchPoint(id: 2, x: 0.53, y: 0.93)
            ], timestamp: 2.050),
            settings: settings
        )
        #expect(active.count == 1)

        // Lift finger 2, leaving finger 1 on top edge
        let ended = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.45, y: 0.94)], timestamp: 2.080),
            settings: settings
        )
        #expect(ended.count == 1)
        if case .gestureEnded = ended[0] {} else {
            Issue.record("Expected gestureEnded when lifting finger")
        }

        // Remaining finger moving must NOT trigger 1-finger volume until all fingers lift
        let suppressed = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.65, y: 0.94)], timestamp: 2.120),
            settings: settings
        )
        #expect(suppressed.isEmpty)
    }

    @Test("2-finger slide with second finger slightly wider than edgeWidth still detects")
    func wideTwoFingerSlideDetects() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults // top edgeWidth = 0.14 (y >= 0.86)

        // Finger 1 well inside top edge (0.95), finger 2 slightly lower (0.81), centroid = 0.88 (>= 0.81)
        _ = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.35, y: 0.95),
                TouchPoint(id: 2, x: 0.41, y: 0.81)
            ], timestamp: 3.000),
            settings: settings
        )
        let events = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.50, y: 0.95),
                TouchPoint(id: 2, x: 0.56, y: 0.81)
            ], timestamp: 3.050),
            settings: settings
        )
        #expect(events.count == 1)
        if case .continuous(let config, _) = events[0] {
            #expect(config.action == .keyboardBacklight)
        } else {
            Issue.record("Expected keyboardBacklight event for wide 2-finger slide")
        }
    }

    @Test("Palm touch (size > 22) is ignored")
    func palmTouchIgnored() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.30, size: 28.0)], timestamp: 4.00),
            settings: settings
        )
        let events = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.55, size: 28.0)], timestamp: 4.05),
            settings: settings
        )
        #expect(events.isEmpty)
    }

    @Test("Brief 10ms sensor dropout during locked slide does not end gesture")
    func briefRimDropoutTolerated() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.96, y: 0.30)], timestamp: 5.000),
            settings: settings
        )
        let first = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.96, y: 0.40)], timestamp: 5.020),
            settings: settings
        )
        #expect(first.count == 1)

        // 10ms empty dropout frame
        let dropout = engine.process(
            frame: TouchFrame(touches: [], timestamp: 5.030),
            settings: settings
        )
        #expect(dropout.isEmpty)
        #expect(engine.isGestureLocked == true)

        // Finger reappears and continues sliding smoothly
        let resumed = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.96, y: 0.48)], timestamp: 5.045),
            settings: settings
        )
        #expect(resumed.count == 1)
        if case .continuous(let config, let delta) = resumed[0] {
            #expect(config.action == .systemVolume)
            #expect(delta > 0)
        } else {
            Issue.record("Expected continuous volume event after brief dropout")
        }
    }

    @Test("Rapid lift and retap at a different location during dropout window does not hijack old gesture")
    func rapidLiftAndRetapElsewhereDoesNotHijack() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.96, y: 0.30)], timestamp: 6.000),
            settings: settings
        )
        let active = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.96, y: 0.40)], timestamp: 6.020),
            settings: settings
        )
        #expect(active.count == 1)

        // Empty frame within 30ms dropout window
        let gap = engine.process(
            frame: TouchFrame(touches: [], timestamp: 6.030),
            settings: settings
        )
        #expect(gap.isEmpty)

        // New touch ID far away in center of trackpad must end old gesture instead of jumping volume
        let retap = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 99, x: 0.45, y: 0.80)], timestamp: 6.040),
            settings: settings
        )
        #expect(retap.count == 1)
        if case .gestureEnded = retap[0] {} else {
            Issue.record("Expected gestureEnded when new touch appears elsewhere during dropout")
        }
        #expect(engine.isGestureLocked == false)
    }

    @Test("Modifier key requirement filters gestures accurately")
    func modifierKeyFiltering() {
        let engine = GestureEngine()
        var settings = AppSettings.defaults
        settings.gestures[0].modifier = .option

        // No modifier -> ignored
        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.30)], modifiers: .none),
            settings: settings
        )
        let ignored = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.50)], modifiers: .none),
            settings: settings
        )
        #expect(ignored.isEmpty)

        // Lift off and retry with Option modifier -> fires
        _ = engine.process(frame: TouchFrame(touches: []), settings: settings)
        let opt = ModifierFlagsSnapshot(option: true)
        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.30)], modifiers: opt),
            settings: settings
        )
        let fired = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.50)], modifiers: opt),
            settings: settings
        )
        #expect(fired.count == 1)
    }

    @Test("Single-direction gesture ignores opposite swipe direction")
    func singleDirectionIgnoresOpposite() {
        let engine = GestureEngine()
        var settings = AppSettings.defaults
        settings.gestures[0].direction = .bottomToTop

        // Moving downward (top-to-bottom) must emit nothing
        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.70)]),
            settings: settings
        )
        let down = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.45)]),
            settings: settings
        )
        #expect(down.isEmpty)

        // Moving upward (bottom-to-top) must emit continuous positive delta
        _ = engine.process(frame: TouchFrame(touches: []), settings: settings)
        _ = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.30)]),
            settings: settings
        )
        let up = engine.process(
            frame: TouchFrame(touches: [TouchPoint(id: 1, x: 0.94, y: 0.55)]),
            settings: settings
        )
        #expect(up.count == 1)
        if case .continuous(_, let delta) = up[0] {
            #expect(delta > 0)
        } else {
            Issue.record("Expected positive continuous event for bottomToTop gesture")
        }
    }

    @Test("Bottom edge horizontal gesture suppresses system input before reaching discrete deadzone and releases on lift")
    func horizontalBottomEdgeSuppressesEarlyAndReleases() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults // bottom edge: 2F discrete, deadzone 0.08

        _ = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.35, y: 0.06),
                TouchPoint(id: 2, x: 0.42, y: 0.06)
            ], timestamp: 7.000),
            settings: settings
        )
        #expect(engine.shouldSuppressSystemInput == false)

        // Move 0.03 horizontally: past 0.02 axis claim threshold, still below 0.08 discrete deadzone
        let claimed = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.38, y: 0.06),
                TouchPoint(id: 2, x: 0.45, y: 0.06)
            ], timestamp: 7.020),
            settings: settings
        )
        #expect(claimed.isEmpty)
        #expect(engine.isGestureLocked == false)
        #expect(engine.shouldSuppressSystemInput == true)

        // Lifting before discrete deadzone clears suppression cleanly
        let ended = engine.process(frame: TouchFrame(touches: [], timestamp: 7.040), settings: settings)
        #expect(ended.isEmpty)
        #expect(engine.shouldSuppressSystemInput == false)
    }

    @Test("Vertical 2-finger scroll near bottom edge does not suppress system input")
    func verticalScrollNearBottomEdgeNotSuppressed() {
        let engine = GestureEngine()
        let settings = AppSettings.defaults

        _ = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.40, y: 0.07),
                TouchPoint(id: 2, x: 0.47, y: 0.07)
            ], timestamp: 8.000),
            settings: settings
        )
        #expect(engine.shouldSuppressSystemInput == false)

        // Drag strongly upward (vertical scroll away from bottom edge)
        let moved = engine.process(
            frame: TouchFrame(touches: [
                TouchPoint(id: 1, x: 0.40, y: 0.16),
                TouchPoint(id: 2, x: 0.47, y: 0.16)
            ], timestamp: 8.020),
            settings: settings
        )
        #expect(moved.isEmpty)
        #expect(engine.shouldSuppressSystemInput == false)
    }
}
