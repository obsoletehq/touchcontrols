import Foundation

public struct TouchPoint: Sendable, Equatable, Identifiable {
    public let id: Int32
    /// Normalized X position on trackpad: 0.0 (left) ... 1.0 (right)
    public let x: Double
    /// Normalized Y position on trackpad: 0.0 (bottom) ... 1.0 (top)
    public let y: Double
    /// Raw MultitouchSupport state (3 = break/touching begin, 4 = touching)
    public let state: Int32
    /// Contact major axis size in mm (0 when omitted in synthetic tests)
    public let size: Double

    public init(id: Int32, x: Double, y: Double, state: Int32 = 4, size: Double = 0) {
        self.id = id
        self.x = x
        self.y = y
        self.state = state
        self.size = size
    }

    public var isValid: Bool {
        x.isFinite && y.isFinite && x >= -0.05 && x <= 1.05 && y >= -0.05 && y <= 1.05
    }

    public var isLikelyPalm: Bool {
        size > 22.0
    }

    public var isTouching: Bool {
        (state == 3 || state == 4) && isValid && !isLikelyPalm
    }
}

public struct TouchFrame: Sendable, Equatable {
    public let touches: [TouchPoint]
    public let timestamp: Double
    public let modifiers: ModifierFlagsSnapshot

    public init(
        touches: [TouchPoint],
        timestamp: Double = 0,
        modifiers: ModifierFlagsSnapshot = .none
    ) {
        self.touches = touches
        self.timestamp = timestamp
        self.modifiers = modifiers
    }

    public var activeTouches: [TouchPoint] {
        touches.filter(\.isTouching)
    }
}
