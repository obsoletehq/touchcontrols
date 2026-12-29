import Foundation

public enum GestureEvent: Equatable, Sendable {
    case continuous(config: GestureConfig, delta: Double)
    case discrete(config: GestureConfig, action: GestureAction, isPositiveDirection: Bool)
    case gestureEnded(config: GestureConfig)
}

public final class GestureEngine: @unchecked Sendable {
    private struct ActiveSession {
        var gesture: GestureConfig
        var fingerCount: Int
        var startTimestamp: Double
        var lastTouchTimestamp: Double
        var startX: Double
        var startY: Double
        var lastX: Double
        var lastY: Double
        var isLocked: Bool
        var isAxisClaimed: Bool
        var discreteFired: Bool
        var candidateGestureIDs: [UUID]
        var lockedTouchIDs: Set<Int32>
        var wasInDropout: Bool
    }

    private var session: ActiveSession?
    private var knownTouchIDs: Set<Int32> = []
    private var rejectedTouchIDs: Set<Int32> = []
    private var waitingForAllFingersUp: Bool = false

    private let multiFingerUpgradeWindow: Double = 0.06
    private let singleFingerSettleDelay: Double = 0.035
    private let rimDropoutGraceSeconds: Double = 0.03
    private let maxResumeDistance: Double = 0.12
    private let axisClaimDeadzoneCap: Double = 0.02

    public init() {}

    public var isGestureLocked: Bool {
        session?.isLocked ?? false
    }

    public var shouldSuppressSystemInput: Bool {
        guard let session else { return false }
        return session.isLocked || session.isAxisClaimed
    }

    public var isTrackingCandidate: Bool {
        session != nil
    }

    public var activeFingerCount: Int {
        session?.fingerCount ?? 0
    }

    public var activeGestureID: UUID? {
        session?.isLocked == true ? session?.gesture.id : nil
    }

    public func reset() {
        session = nil
        knownTouchIDs.removeAll()
        rejectedTouchIDs.removeAll()
        waitingForAllFingersUp = false
    }

    public func process(frame: TouchFrame, settings: AppSettings) -> [GestureEvent] {
        guard settings.isEnabled else {
            let ended = endSessionIfNeeded()
            clearTouchTracking()
            return ended
        }

        let active = frame.activeTouches
        guard !active.isEmpty else {
            // Rim dropout tolerance: if a gesture is already locked and timestamps are real (> 0),
            // hold the session briefly across a 1-2 frame dropout at the extreme edge.
            if var current = session,
               current.isLocked,
               frame.timestamp > 0,
               current.lastTouchTimestamp > 0,
               (frame.timestamp - current.lastTouchTimestamp) < rimDropoutGraceSeconds {
                current.wasInDropout = true
                session = current
                return []
            }

            let ended = endSessionIfNeeded()
            clearTouchTracking()
            return ended
        }

        // If resuming from a brief empty-frame dropout, verify the returning touch actually belongs
        // to the same locked slide (same touch ID or close to lastX/lastY) so rapid lift-and-tap
        // elsewhere doesn't jump volume/brightness.
        if var current = session, current.isLocked, current.wasInDropout {
            let cx = active.reduce(0.0) { $0 + $1.x } / Double(active.count)
            let cy = active.reduce(0.0) { $0 + $1.y } / Double(active.count)
            let distance = hypot(cx - current.lastX, cy - current.lastY)
            let sharesTouchID = active.contains { current.lockedTouchIDs.contains($0.id) }
            if sharesTouchID || distance <= maxResumeDistance {
                current.wasInDropout = false
                session = current
            } else {
                let ended = endSessionIfNeeded()
                clearTouchTracking()
                return ended + process(frame: frame, settings: settings)
            }
        }

        // Track newly appearing touch IDs and reject any touch that begins outside all enabled edge zones.
        for touch in active where !knownTouchIDs.contains(touch.id) {
            knownTouchIDs.insert(touch.id)
            if !isTouchInsideAnyEnabledEdge(touch, settings: settings, activeCount: active.count) {
                rejectedTouchIDs.insert(touch.id)
            }
        }

        // If any active touch began in the middle/palm area, never start a new gesture.
        let hasRejectedTouch = active.contains { rejectedTouchIDs.contains($0.id) }

        if waitingForAllFingersUp {
            return []
        }

        let centroidX = active.reduce(0.0) { $0 + $1.x } / Double(active.count)
        let centroidY = active.reduce(0.0) { $0 + $1.y } / Double(active.count)

        // Handle finger count changes cleanly
        if var current = session, current.fingerCount != active.count {
            if current.isLocked {
                // Locked gesture ended because fingers lifted/changed — prevent remaining fingers from
                // falsely triggering a lower-finger-count gesture until all fingers leave the trackpad.
                let ended = endSessionIfNeeded()
                waitingForAllFingersUp = true
                return ended
            }

            let isUpgrade = active.count > current.fingerCount
            let withinUpgradeWindow = (frame.timestamp == 0 || current.startTimestamp == 0)
                || (frame.timestamp - current.startTimestamp) <= multiFingerUpgradeWindow

            if isUpgrade && withinUpgradeWindow {
                // Re-evaluate as a multi-finger gesture. Since an added finger might sit slightly
                // wider than edgeWidth while the first finger landed inside the edge zone, allow
                // multi-finger hit-testing to check centroid + wider per-finger tolerance.
                let addedTouchIDs = active.map(\.id)
                let stillOutsideAll = addedTouchIDs.contains { id in
                    guard let touch = active.first(where: { $0.id == id }) else { return false }
                    return !isTouchInsideAnyEnabledEdge(touch, settings: settings, activeCount: active.count)
                }
                if !stillOutsideAll {
                    // Clear any optimistic rejection from the upgrade finger if it actually fits the multi-finger zone
                    for id in addedTouchIDs {
                        rejectedTouchIDs.remove(id)
                    }
                    session = nil
                    return startOrIgnoreSession(
                        activeTouches: active,
                        centroidX: centroidX,
                        centroidY: centroidY,
                        timestamp: frame.timestamp,
                        modifiers: frame.modifiers,
                        settings: settings
                    )
                }
            }

            current.fingerCount = active.count
            session = nil
            waitingForAllFingersUp = true
            return []
        }

        // No active session yet — only start if all active touches originated inside an edge zone
        if session == nil {
            guard !hasRejectedTouch else { return [] }
            return startOrIgnoreSession(
                activeTouches: active,
                centroidX: centroidX,
                centroidY: centroidY,
                timestamp: frame.timestamp,
                modifiers: frame.modifiers,
                settings: settings
            )
        }

        // Existing session — refresh config in case user edited settings mid-run
        guard var current = session else { return [] }
        current.lastTouchTimestamp = frame.timestamp
        if let latest = settings.gestures.first(where: { $0.id == current.gesture.id && $0.isEnabled }) {
            current.gesture = latest
        }

        let totalX = centroidX - current.startX
        let totalY = centroidY - current.startY
        var events: [GestureEvent] = []
        var justLocked = false

        // Before locking, pick the best candidate matching axis motion
        if !current.isLocked {
            // Check for inward drag rejection first so drags from edge toward center don't stay armed
            if shouldRejectAsInwardDrag(candidateIDs: current.candidateGestureIDs, totalX: totalX, totalY: totalY, settings: settings) {
                session = nil
                waitingForAllFingersUp = true
                return []
            }

            // If this edge also has a higher-finger-count gesture enabled, wait briefly for a 2nd/3rd finger
            // (only when real timestamps > 0 are provided; synthetic unit tests with timestamp == 0 lock immediately).
            let needsSettle = frame.timestamp > 0
                && current.startTimestamp > 0
                && (frame.timestamp - current.startTimestamp) < singleFingerSettleDelay
                && hasHigherFingerCountGesture(near: current.candidateGestureIDs, fingerCount: current.fingerCount, settings: settings)

            if needsSettle {
                current.lastX = centroidX
                current.lastY = centroidY
                session = current
                return []
            }

            if let matched = matchCandidate(
                candidateIDs: current.candidateGestureIDs,
                totalX: totalX,
                totalY: totalY,
                settings: settings
            ) {
                current.gesture = matched
                current.isLocked = true
                current.isAxisClaimed = true
                current.lockedTouchIDs = Set(active.map(\.id))
                justLocked = true
                // Start smoothly from slightly before current position to avoid a big initial jump
                current.lastX = current.startX
                current.lastY = current.startY
            } else {
                // Suppress other apps early once motion clearly aligns with a candidate's edge axis,
                // so discrete gestures with larger deadzones (e.g. horizontal bottom-edge swipes) don't
                // leak initial scroll or swipe events before locking.
                if !current.isAxisClaimed, hasAxisAlignedCandidate(
                    candidateIDs: current.candidateGestureIDs,
                    totalX: totalX,
                    totalY: totalY,
                    settings: settings
                ) {
                    current.isAxisClaimed = true
                }
                current.lastX = centroidX
                current.lastY = centroidY
                session = current
                return []
            }
        }

        let gesture = current.gesture
        let rawAxisDelta = gesture.edge.isVertical ? (centroidY - current.lastY) : (centroidX - current.lastX)
        let totalAxisDelta = gesture.edge.isVertical ? totalY : totalX
        let signedTotal = gesture.invertDirection ? -totalAxisDelta : totalAxisDelta
        var signedDelta = gesture.invertDirection ? -rawAxisDelta : rawAxisDelta

        if justLocked && gesture.action.isContinuous {
            // Clamp initial burst on lock so slow deadzone crossings feel silky smooth
            let maxInitial = max(0.04, gesture.deadzone * 2.5)
            signedDelta = max(-maxInitial, min(maxInitial, signedDelta))
        }

        current.lastX = centroidX
        current.lastY = centroidY

        if gesture.action.isContinuous {
            if abs(signedDelta) > 0.0001 {
                if gesture.direction == .bidirectional || gesture.direction.allows(delta: signedDelta, for: gesture.edge) {
                    let scaled = signedDelta * gesture.sensitivity
                    events.append(.continuous(config: gesture, delta: scaled))
                }
            }
        } else {
            // Discrete trigger fires once per swipe once past deadzone
            if !current.discreteFired, abs(signedTotal) >= max(0.02, gesture.deadzone) {
                let isPositive = signedTotal > 0
                if gesture.direction == .bidirectional {
                    let chosenAction = isPositive
                        ? gesture.action
                        : (gesture.secondaryAction ?? gesture.action)
                    events.append(.discrete(config: gesture, action: chosenAction, isPositiveDirection: isPositive))
                    current.discreteFired = true
                } else if gesture.direction.allows(delta: signedTotal, for: gesture.edge) {
                    events.append(.discrete(config: gesture, action: gesture.action, isPositiveDirection: isPositive))
                    current.discreteFired = true
                }
            }
        }

        session = current
        return events
    }

    private func startOrIgnoreSession(
        activeTouches: [TouchPoint],
        centroidX: Double,
        centroidY: Double,
        timestamp: Double,
        modifiers: ModifierFlagsSnapshot,
        settings: AppSettings
    ) -> [GestureEvent] {
        let matching = settings.gestures.filter { config in
            guard config.isEnabled else { return false }
            guard config.fingerCount.rawValue == activeTouches.count else { return false }
            guard config.modifier.matches(modifiers) else { return false }

            let width = config.edgeWidthOverride ?? settings.globalEdgeWidth
            return Self.areTouches(
                activeTouches,
                centroidX: centroidX,
                centroidY: centroidY,
                inside: config.edge,
                width: width,
                spanStart: config.spanStart,
                spanEnd: config.spanEnd
            )
        }

        guard let first = matching.first else {
            return []
        }

        session = ActiveSession(
            gesture: first,
            fingerCount: activeTouches.count,
            startTimestamp: timestamp,
            lastTouchTimestamp: timestamp,
            startX: centroidX,
            startY: centroidY,
            lastX: centroidX,
            lastY: centroidY,
            isLocked: false,
            isAxisClaimed: false,
            discreteFired: false,
            candidateGestureIDs: matching.map(\.id),
            lockedTouchIDs: Set(activeTouches.map(\.id)),
            wasInDropout: false
        )
        return []
    }

    private func isTouchInsideAnyEnabledEdge(
        _ touch: TouchPoint,
        settings: AppSettings,
        activeCount: Int
    ) -> Bool {
        let toleranceBoost = activeCount >= 2 ? 0.14 : 0.0
        return settings.gestures.contains { config in
            guard config.isEnabled else { return false }
            let width = (config.edgeWidthOverride ?? settings.globalEdgeWidth) + toleranceBoost
            return Self.isTouch(
                touch,
                inside: config.edge,
                width: width,
                spanStart: config.spanStart,
                spanEnd: config.spanEnd
            )
        }
    }

    private func hasHigherFingerCountGesture(
        near candidateIDs: [UUID],
        fingerCount: Int,
        settings: AppSettings
    ) -> Bool {
        let edges = Set(
            candidateIDs.compactMap { id in
                settings.gestures.first(where: { $0.id == id })?.edge
            }
        )
        return settings.gestures.contains { config in
            config.isEnabled && edges.contains(config.edge) && config.fingerCount.rawValue > fingerCount
        }
    }

    private func shouldRejectAsInwardDrag(
        candidateIDs: [UUID],
        totalX: Double,
        totalY: Double,
        settings: AppSettings
    ) -> Bool {
        let candidates = candidateIDs.compactMap { id in
            settings.gestures.first { $0.id == id && $0.isEnabled }
        }
        guard !candidates.isEmpty else { return true }

        return candidates.allSatisfy { candidate in
            let axisDistance = candidate.edge.isVertical ? abs(totalY) : abs(totalX)
            let crossDistance = candidate.edge.isVertical ? abs(totalX) : abs(totalY)
            return crossDistance > max(0.04, candidate.deadzone) && crossDistance > axisDistance * 1.2
        }
    }

    private func hasAxisAlignedCandidate(
        candidateIDs: [UUID],
        totalX: Double,
        totalY: Double,
        settings: AppSettings
    ) -> Bool {
        let candidates = candidateIDs.compactMap { id in
            settings.gestures.first { $0.id == id && $0.isEnabled }
        }
        return candidates.contains { candidate in
            let axisDistance = candidate.edge.isVertical ? abs(totalY) : abs(totalX)
            let crossDistance = candidate.edge.isVertical ? abs(totalX) : abs(totalY)
            let signedTotal = candidate.edge.isVertical ? totalY : totalX
            let effectiveTotal = candidate.invertDirection ? -signedTotal : signedTotal
            let threshold = min(candidate.deadzone, axisClaimDeadzoneCap)

            guard axisDistance >= threshold else { return false }
            guard axisDistance >= crossDistance * 1.15 else { return false }
            return candidate.direction == .bidirectional || candidate.direction.allows(delta: effectiveTotal, for: candidate.edge)
        }
    }

    private func matchCandidate(
        candidateIDs: [UUID],
        totalX: Double,
        totalY: Double,
        settings: AppSettings
    ) -> GestureConfig? {
        let candidates = candidateIDs.compactMap { id in
            settings.gestures.first { $0.id == id && $0.isEnabled }
        }

        for candidate in candidates {
            let axisDistance = candidate.edge.isVertical ? abs(totalY) : abs(totalX)
            let crossDistance = candidate.edge.isVertical ? abs(totalX) : abs(totalY)
            let signedTotal = candidate.edge.isVertical ? totalY : totalX
            let effectiveTotal = candidate.invertDirection ? -signedTotal : signedTotal

            guard axisDistance >= candidate.deadzone else { continue }
            guard axisDistance >= crossDistance * 1.15 else { continue }

            if candidate.direction == .bidirectional || candidate.direction.allows(delta: effectiveTotal, for: candidate.edge) {
                return candidate
            }
        }

        return nil
    }

    private func endSessionIfNeeded() -> [GestureEvent] {
        guard let current = session else { return [] }
        session = nil
        if current.isLocked {
            return [.gestureEnded(config: current.gesture)]
        }
        return []
    }

    private func clearTouchTracking() {
        knownTouchIDs.removeAll()
        rejectedTouchIDs.removeAll()
        waitingForAllFingersUp = false
    }

    public static func areTouches(
        _ touches: [TouchPoint],
        centroidX: Double,
        centroidY: Double,
        inside edge: TrackpadEdge,
        width: Double,
        spanStart: Double,
        spanEnd: Double
    ) -> Bool {
        if touches.count <= 1 {
            return touches.allSatisfy {
                isTouch($0, inside: edge, width: width, spanStart: spanStart, spanEnd: spanEnd)
            }
        }

        // For 2+ finger gestures, require centroid near the edge (slightly more forgiving)
        // and each finger within a wider band so natural finger spread doesn't miss gestures.
        let centroidPoint = TouchPoint(id: -1, x: centroidX, y: centroidY)
        guard isTouch(centroidPoint, inside: edge, width: width + 0.05, spanStart: spanStart, spanEnd: spanEnd) else {
            return false
        }
        return touches.allSatisfy {
            isTouch($0, inside: edge, width: width + 0.14, spanStart: spanStart, spanEnd: spanEnd)
        }
    }

    public static func isTouch(
        _ touch: TouchPoint,
        inside edge: TrackpadEdge,
        width: Double,
        spanStart: Double,
        spanEnd: Double
    ) -> Bool {
        let clampedWidth = max(0.04, min(0.55, width))
        let lo = min(spanStart, spanEnd)
        let hi = max(spanStart, spanEnd)

        switch edge {
        case .right:
            return touch.x >= (1.0 - clampedWidth) && touch.y >= lo && touch.y <= hi
        case .left:
            return touch.x <= clampedWidth && touch.y >= lo && touch.y <= hi
        case .top:
            return touch.y >= (1.0 - clampedWidth) && touch.x >= lo && touch.x <= hi
        case .bottom:
            return touch.y <= clampedWidth && touch.x >= lo && touch.x <= hi
        }
    }
}
