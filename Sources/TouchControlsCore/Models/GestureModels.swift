import AppKit
import Foundation

public enum TrackpadEdge: String, CaseIterable, Codable, Identifiable, Sendable {
    case right
    case left
    case top
    case bottom

    public var id: String { rawValue }

    public var isVertical: Bool {
        self == .left || self == .right
    }

    public var displayName: String {
        switch self {
        case .right: return "Right Edge"
        case .left: return "Left Edge"
        case .top: return "Top Edge"
        case .bottom: return "Bottom Edge"
        }
    }

    public var shortName: String {
        switch self {
        case .right: return "Right"
        case .left: return "Left"
        case .top: return "Top"
        case .bottom: return "Bottom"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .right: return "rectangle.righthalf.inset.filled"
        case .left: return "rectangle.lefthalf.inset.filled"
        case .top: return "rectangle.tophalf.inset.filled"
        case .bottom: return "rectangle.bottomhalf.inset.filled"
        }
    }

    public var positiveDirectionLabel: String {
        isVertical ? "Bottom → Top" : "Left → Right"
    }

    public var negativeDirectionLabel: String {
        isVertical ? "Top → Bottom" : "Right → Left"
    }

    public var validDirections: [SlideDirection] {
        if isVertical {
            return [.bidirectional, .bottomToTop, .topToBottom]
        } else {
            return [.bidirectional, .leftToRight, .rightToLeft]
        }
    }

    public var normalizedDirectionDefault: SlideDirection {
        .bidirectional
    }
}

public enum SlideDirection: String, CaseIterable, Codable, Identifiable, Sendable {
    case bidirectional
    case bottomToTop
    case topToBottom
    case leftToRight
    case rightToLeft

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bidirectional: return "Both Directions"
        case .bottomToTop: return "Bottom → Top"
        case .topToBottom: return "Top → Bottom"
        case .leftToRight: return "Left → Right"
        case .rightToLeft: return "Right → Left"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .bidirectional: return "arrow.up.and.down"
        case .bottomToTop: return "arrow.up"
        case .topToBottom: return "arrow.down"
        case .leftToRight: return "arrow.right"
        case .rightToLeft: return "arrow.left"
        }
    }

    public func sfSymbol(for edge: TrackpadEdge) -> String {
        switch self {
        case .bidirectional:
            return edge.isVertical ? "arrow.up.and.down" : "arrow.left.and.right"
        default:
            return sfSymbol
        }
    }

    public func allows(delta: Double, for edge: TrackpadEdge) -> Bool {
        switch self {
        case .bidirectional:
            return true
        case .bottomToTop:
            return edge.isVertical && delta > 0
        case .topToBottom:
            return edge.isVertical && delta < 0
        case .leftToRight:
            return !edge.isVertical && delta > 0
        case .rightToLeft:
            return !edge.isVertical && delta < 0
        }
    }
}

public enum FingerCount: Int, CaseIterable, Codable, Identifiable, Sendable {
    case one = 1
    case two = 2
    case three = 3

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .one: return "1 Finger"
        case .two: return "2 Fingers"
        case .three: return "3 Fingers"
        }
    }

    public var shortLabel: String {
        "\(rawValue)F"
    }

    public var sfSymbol: String {
        switch self {
        case .one: return "hand.point.up.left"
        case .two: return "hand.tap"
        case .three: return "hand.raised.fingers.spread"
        }
    }
}

public enum ModifierRequirement: String, CaseIterable, Codable, Identifiable, Sendable {
    case none
    case option
    case control
    case command
    case shift

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "None"
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        case .command: return "Command (⌘)"
        case .shift: return "Shift (⇧)"
        }
    }

    public var shortSymbol: String {
        switch self {
        case .none: return ""
        case .option: return "⌥"
        case .control: return "⌃"
        case .command: return "⌘"
        case .shift: return "⇧"
        }
    }

    public func matches(_ flags: ModifierFlagsSnapshot) -> Bool {
        switch self {
        case .none:
            return !flags.option && !flags.control && !flags.command && !flags.shift
        case .option:
            return flags.option && !flags.control && !flags.command && !flags.shift
        case .control:
            return flags.control && !flags.option && !flags.command && !flags.shift
        case .command:
            return flags.command && !flags.option && !flags.control && !flags.shift
        case .shift:
            return flags.shift && !flags.option && !flags.control && !flags.command
        }
    }
}

public struct ModifierFlagsSnapshot: Codable, Hashable, Sendable {
    public var command: Bool
    public var option: Bool
    public var control: Bool
    public var shift: Bool

    public init(command: Bool = false, option: Bool = false, control: Bool = false, shift: Bool = false) {
        self.command = command
        self.option = option
        self.control = control
        self.shift = shift
    }

    public static let none = ModifierFlagsSnapshot()

    public init(cgFlags: CGEventFlags) {
        self.command = cgFlags.contains(.maskCommand)
        self.option = cgFlags.contains(.maskAlternate)
        self.control = cgFlags.contains(.maskControl)
        self.shift = cgFlags.contains(.maskShift)
    }
}

public struct CustomShortcut: Codable, Hashable, Sendable {
    public var keyCode: UInt16
    public var keyLabel: String
    public var command: Bool
    public var option: Bool
    public var control: Bool
    public var shift: Bool

    public init(
        keyCode: UInt16 = 49,
        keyLabel: String = "Space",
        command: Bool = true,
        option: Bool = false,
        control: Bool = false,
        shift: Bool = false
    ) {
        self.keyCode = keyCode
        self.keyLabel = keyLabel
        self.command = command
        self.option = option
        self.control = control
        self.shift = shift
    }

    public var displayString: String {
        var parts = ""
        if control { parts += "⌃" }
        if option { parts += "⌥" }
        if shift { parts += "⇧" }
        if command { parts += "⌘" }
        parts += keyLabel
        return parts
    }
}

public enum GestureActionCategory: String, CaseIterable, Identifiable, Sendable {
    case audio = "Audio"
    case displayAndKeyboard = "Display & Keyboard"
    case media = "Media"
    case navigationAndSpaces = "Navigation & Spaces"
    case system = "System"
    case custom = "Custom"

    public var id: String { rawValue }
}

public enum GestureAction: Codable, Hashable, Sendable {
    // Continuous
    case systemVolume
    case displayBrightness
    case keyboardBacklight
    case scrollVertical
    case scrollHorizontal

    // Discrete
    case playPause
    case nextTrack
    case previousTrack
    case toggleMute
    case missionControl
    case appExpose
    case showDesktop
    case lockScreen
    case sleepDisplay
    case switchSpaceLeft
    case switchSpaceRight
    case navigateBack
    case navigateForward
    case zoomIn
    case zoomOut
    case customShortcut(CustomShortcut)
    case shellCommand(String)

    public static var standardCases: [GestureAction] {
        [
            .systemVolume,
            .displayBrightness,
            .keyboardBacklight,
            .scrollVertical,
            .scrollHorizontal,
            .playPause,
            .nextTrack,
            .previousTrack,
            .toggleMute,
            .missionControl,
            .appExpose,
            .showDesktop,
            .switchSpaceLeft,
            .switchSpaceRight,
            .navigateBack,
            .navigateForward,
            .zoomIn,
            .zoomOut,
            .lockScreen,
            .sleepDisplay,
            .customShortcut(CustomShortcut()),
            .shellCommand("")
        ]
    }

    public static func cases(in category: GestureActionCategory) -> [GestureAction] {
        standardCases.filter { $0.category == category }
    }

    public var isContinuous: Bool {
        switch self {
        case .systemVolume, .displayBrightness, .keyboardBacklight, .scrollVertical, .scrollHorizontal:
            return true
        default:
            return false
        }
    }

    public var category: GestureActionCategory {
        switch self {
        case .systemVolume, .toggleMute:
            return .audio
        case .displayBrightness, .keyboardBacklight:
            return .displayAndKeyboard
        case .playPause, .nextTrack, .previousTrack:
            return .media
        case .scrollVertical, .scrollHorizontal, .missionControl, .appExpose, .showDesktop,
             .switchSpaceLeft, .switchSpaceRight, .navigateBack, .navigateForward, .zoomIn, .zoomOut:
            return .navigationAndSpaces
        case .lockScreen, .sleepDisplay:
            return .system
        case .customShortcut, .shellCommand:
            return .custom
        }
    }

    public var displayName: String {
        switch self {
        case .systemVolume: return "System Volume"
        case .displayBrightness: return "Display Brightness"
        case .keyboardBacklight: return "Keyboard Backlight"
        case .scrollVertical: return "Vertical Scroll"
        case .scrollHorizontal: return "Horizontal Scroll"
        case .playPause: return "Play / Pause"
        case .nextTrack: return "Next Track"
        case .previousTrack: return "Previous Track"
        case .toggleMute: return "Toggle Mute"
        case .missionControl: return "Mission Control"
        case .appExpose: return "App Exposé"
        case .showDesktop: return "Show Desktop"
        case .lockScreen: return "Lock Screen"
        case .sleepDisplay: return "Sleep Display"
        case .switchSpaceLeft: return "Previous Space"
        case .switchSpaceRight: return "Next Space"
        case .navigateBack: return "Navigate Back"
        case .navigateForward: return "Navigate Forward"
        case .zoomIn: return "Zoom In"
        case .zoomOut: return "Zoom Out"
        case .customShortcut(let shortcut):
            return "Shortcut (\(shortcut.displayString))"
        case .shellCommand(let cmd):
            let trimmed = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "Shell Command" : "Run: \(trimmed.prefix(20))"
        }
    }

    public var pickerTag: String {
        switch self {
        case .systemVolume: return "systemVolume"
        case .displayBrightness: return "displayBrightness"
        case .keyboardBacklight: return "keyboardBacklight"
        case .scrollVertical: return "scrollVertical"
        case .scrollHorizontal: return "scrollHorizontal"
        case .playPause: return "playPause"
        case .nextTrack: return "nextTrack"
        case .previousTrack: return "previousTrack"
        case .toggleMute: return "toggleMute"
        case .missionControl: return "missionControl"
        case .appExpose: return "appExpose"
        case .showDesktop: return "showDesktop"
        case .lockScreen: return "lockScreen"
        case .sleepDisplay: return "sleepDisplay"
        case .switchSpaceLeft: return "switchSpaceLeft"
        case .switchSpaceRight: return "switchSpaceRight"
        case .navigateBack: return "navigateBack"
        case .navigateForward: return "navigateForward"
        case .zoomIn: return "zoomIn"
        case .zoomOut: return "zoomOut"
        case .customShortcut: return "customShortcut"
        case .shellCommand: return "shellCommand"
        }
    }

    public var naturalReverseAction: GestureAction? {
        switch self {
        case .nextTrack: return .previousTrack
        case .previousTrack: return .nextTrack
        case .switchSpaceRight: return .switchSpaceLeft
        case .switchSpaceLeft: return .switchSpaceRight
        case .navigateForward: return .navigateBack
        case .navigateBack: return .navigateForward
        case .zoomIn: return .zoomOut
        case .zoomOut: return .zoomIn
        case .missionControl: return .appExpose
        case .appExpose: return .missionControl
        default: return nil
        }
    }

    public var sfSymbol: String {
        switch self {
        case .systemVolume: return "speaker.wave.3.fill"
        case .displayBrightness: return "sun.max.fill"
        case .keyboardBacklight: return "light.max"
        case .scrollVertical: return "arrow.up.and.down.text.horizontal"
        case .scrollHorizontal: return "arrow.left.and.right"
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        case .toggleMute: return "speaker.slash.fill"
        case .missionControl: return "squares.leading.rectangle"
        case .appExpose: return "rectangle.3.group"
        case .showDesktop: return "menubar.dock.rectangle"
        case .lockScreen: return "lock.fill"
        case .sleepDisplay: return "moon.fill"
        case .switchSpaceLeft: return "arrow.left.square"
        case .switchSpaceRight: return "arrow.right.square"
        case .navigateBack: return "chevron.left.circle"
        case .navigateForward: return "chevron.right.circle"
        case .zoomIn: return "plus.magnifyingglass"
        case .zoomOut: return "minus.magnifyingglass"
        case .customShortcut: return "command"
        case .shellCommand: return "terminal.fill"
        }
    }
}

public struct GestureConfig: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var edge: TrackpadEdge
    public var fingerCount: FingerCount
    public var direction: SlideDirection
    public var action: GestureAction
    public var secondaryAction: GestureAction?
    public var sensitivity: Double
    public var deadzone: Double
    public var edgeWidthOverride: Double?
    public var spanStart: Double
    public var spanEnd: Double
    public var invertDirection: Bool
    public var modifier: ModifierRequirement
    public var hapticFeedback: Bool
    public var showHUD: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        isEnabled: Bool = true,
        edge: TrackpadEdge,
        fingerCount: FingerCount = .one,
        direction: SlideDirection = .bidirectional,
        action: GestureAction,
        secondaryAction: GestureAction? = nil,
        sensitivity: Double = 1.0,
        deadzone: Double = 0.03,
        edgeWidthOverride: Double? = nil,
        spanStart: Double = 0.08,
        spanEnd: Double = 0.92,
        invertDirection: Bool = false,
        modifier: ModifierRequirement = .none,
        hapticFeedback: Bool = true,
        showHUD: Bool = true
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.edge = edge
        self.fingerCount = fingerCount
        self.direction = direction
        self.action = action
        self.secondaryAction = secondaryAction
        self.sensitivity = sensitivity
        self.deadzone = deadzone
        self.edgeWidthOverride = edgeWidthOverride
        self.spanStart = spanStart
        self.spanEnd = spanEnd
        self.invertDirection = invertDirection
        self.modifier = modifier
        self.hapticFeedback = hapticFeedback
        self.showHUD = showHUD
    }

    public var summaryActionText: String {
        if direction == .bidirectional, !action.isContinuous, let secondaryAction {
            return "\(action.displayName) / \(secondaryAction.displayName)"
        }
        return action.displayName
    }

    public var summarySubtitle: String {
        var parts = [edge.shortName, fingerCount.displayName]
        if modifier != .none {
            parts.append(modifier.shortSymbol)
        }
        return parts.joined(separator: " · ")
    }
}

public struct AppSettings: Codable, Hashable, Sendable {
    public var isEnabled: Bool
    public var globalEdgeWidth: Double
    public var showHUD: Bool
    public var hapticFeedback: Bool
    public var suppressCursorDuringEdgeGesture: Bool
    public var hasCompletedOnboarding: Bool
    public var gestures: [GestureConfig]

    public init(
        isEnabled: Bool = true,
        globalEdgeWidth: Double = 0.14,
        showHUD: Bool = true,
        hapticFeedback: Bool = true,
        suppressCursorDuringEdgeGesture: Bool = true,
        hasCompletedOnboarding: Bool = false,
        gestures: [GestureConfig] = AppSettings.defaultGestures
    ) {
        self.isEnabled = isEnabled
        self.globalEdgeWidth = globalEdgeWidth
        self.showHUD = showHUD
        self.hapticFeedback = hapticFeedback
        self.suppressCursorDuringEdgeGesture = suppressCursorDuringEdgeGesture
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.gestures = gestures
    }

    private enum CodingKeys: String, CodingKey {
        case isEnabled
        case globalEdgeWidth
        case showHUD
        case hapticFeedback
        case suppressCursorDuringEdgeGesture
        case hasCompletedOnboarding
        case gestures
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.globalEdgeWidth = try container.decodeIfPresent(Double.self, forKey: .globalEdgeWidth) ?? 0.14
        self.showHUD = try container.decodeIfPresent(Bool.self, forKey: .showHUD) ?? true
        self.hapticFeedback = try container.decodeIfPresent(Bool.self, forKey: .hapticFeedback) ?? true
        self.suppressCursorDuringEdgeGesture = try container.decodeIfPresent(Bool.self, forKey: .suppressCursorDuringEdgeGesture) ?? true
        self.hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
        self.gestures = try container.decodeIfPresent([GestureConfig].self, forKey: .gestures) ?? AppSettings.defaultGestures
    }

    public static let defaultGestures: [GestureConfig] = [
        GestureConfig(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111101")!,
            name: "Volume Slider",
            isEnabled: true,
            edge: .right,
            fingerCount: .one,
            direction: .bidirectional,
            action: .systemVolume,
            sensitivity: 1.15,
            deadzone: 0.025
        ),
        GestureConfig(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111102")!,
            name: "Display Brightness",
            isEnabled: true,
            edge: .left,
            fingerCount: .one,
            direction: .bidirectional,
            action: .displayBrightness,
            sensitivity: 1.15,
            deadzone: 0.025
        ),
        GestureConfig(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111103")!,
            name: "Keyboard Backlight",
            isEnabled: true,
            edge: .top,
            fingerCount: .two,
            direction: .bidirectional,
            action: .keyboardBacklight,
            sensitivity: 1.1,
            deadzone: 0.03
        ),
        GestureConfig(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111104")!,
            name: "Media Skip",
            isEnabled: true,
            edge: .bottom,
            fingerCount: .two,
            direction: .bidirectional,
            action: .nextTrack,
            secondaryAction: .previousTrack,
            sensitivity: 1.0,
            deadzone: 0.08
        )
    ]

    public static let defaults = AppSettings()
}
