import AppKit
import Observation
import TouchControlsCore

/// Thread-safe background processor that runs `GestureEngine` off `@MainActor`
/// and only wakes the main thread for actual gesture events or throttled visualizer updates.
private final class TouchPipeline: @unchecked Sendable {
    private let lock = NSLock()
    private let engine = GestureEngine()
    private var settings: AppSettings
    private var visualizerVisible: Bool = false
    private var cursorSuppressionEnabled: Bool = true
    private var lastSuppressionActive: Bool = false
    private var lastSuppressedFingerCount: Int = 0
    private var lastVisualizerPushTime: TimeInterval = 0
    private let visualizerMinInterval: TimeInterval = 0.033 // ~30Hz

    init(settings: AppSettings) {
        self.settings = settings
        self.cursorSuppressionEnabled = settings.suppressCursorDuringEdgeGesture
    }

    func updateSettings(_ newSettings: AppSettings) {
        lock.lock()
        settings = newSettings
        cursorSuppressionEnabled = newSettings.suppressCursorDuringEdgeGesture
        lock.unlock()
    }

    func setVisualizerVisible(_ visible: Bool) {
        lock.lock()
        visualizerVisible = visible
        lock.unlock()
    }

    func reset() {
        lock.lock()
        engine.reset()
        lastSuppressionActive = false
        lastSuppressedFingerCount = 0
        lock.unlock()
    }

    struct Output: Sendable {
        let events: [GestureEvent]
        let isGestureLocked: Bool
        let activeGestureID: UUID?
        let shouldSuppressInput: Bool
        let preserveScrollTail: Bool
        let visualizerTouches: [TouchPoint]?
    }

    func process(frame: TouchFrame) -> Output? {
        lock.lock()
        let currentSettings = settings
        let events = engine.process(frame: frame, settings: currentSettings)
        let locked = engine.isGestureLocked
        let activeID = engine.activeGestureID

        // Only suppress input in other apps once the gesture claims or locks along the
        // edge's axis, so normal 2-finger vertical scrolling near top/bottom edges still works.
        let suppress = cursorSuppressionEnabled && engine.shouldSuppressSystemInput
        let suppressChanged = suppress != lastSuppressionActive
        let wasSuppressedMultiFinger = lastSuppressionActive && !suppress && lastSuppressedFingerCount >= 2

        lastSuppressionActive = suppress
        lastSuppressedFingerCount = suppress ? max(engine.activeFingerCount, lastSuppressedFingerCount) : 0

        var endedMultiFinger = wasSuppressedMultiFinger
        for event in events {
            if case .gestureEnded(let config) = event, config.fingerCount.rawValue >= 2 {
                endedMultiFinger = true
            }
        }

        let wantsVisualizer = visualizerVisible
        var touchesToSend: [TouchPoint]?
        if wantsVisualizer {
            let now = ProcessInfo.processInfo.systemUptime
            let active = frame.activeTouches
            // Always send empty frame immediately so dots disappear cleanly; otherwise throttle to 30Hz
            if active.isEmpty || (now - lastVisualizerPushTime) >= visualizerMinInterval {
                lastVisualizerPushTime = now
                touchesToSend = active
            }
        }
        lock.unlock()

        if events.isEmpty && touchesToSend == nil && !suppressChanged {
            return nil
        }

        return Output(
            events: events,
            isGestureLocked: locked,
            activeGestureID: activeID,
            shouldSuppressInput: suppress,
            preserveScrollTail: endedMultiFinger,
            visualizerTouches: touchesToSend
        )
    }
}

@Observable
@MainActor
final class AppCoordinator {
    var store = GestureStore() {
        didSet {
            pipeline.updateSettings(store.settings)
        }
    }
    let launchAtLogin = LaunchAtLoginManager()
    let multitouchBridge = MultitouchBridge()
    let actionExecutor = SystemActionExecutor()
    let cursorSuppressor = CursorSuppressor()
    let hudController = HUDWindowController()

    private let pipeline: TouchPipeline
    private var wakeRetryWorkItem: DispatchWorkItem?
    private var sleepWakeObservers: [NSObjectProtocol] = []

    var activeTouches: [TouchPoint] = []
    var activeGestureID: UUID?
    var lastTriggeredDescription: String = "Slide along any trackpad edge to test"
    var currentVolume: Float = 0.5
    var hasAccessibility: Bool = CursorSuppressor.hasAccessibilityPermission

    var isVisualizerVisible: Bool = false {
        didSet {
            pipeline.setVisualizerVisible(isVisualizerVisible)
            if !isVisualizerVisible {
                activeTouches = []
            }
        }
    }

    init() {
        let initialStore = GestureStore()
        self.store = initialStore
        self.pipeline = TouchPipeline(settings: initialStore.settings)
        self.observeSettingsChanges()
        self.observeSleepWake()
        refreshSystemLevels()
        syncCursorSuppressor()
        startMonitoring()
    }

    private func observeSettingsChanges() {
        withObservationTracking {
            _ = store.settings
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.pipeline.updateSettings(self.store.settings)
                self.observeSettingsChanges()
            }
        }
    }

    private func observeSleepWake() {
        let wsCenter = NSWorkspace.shared.notificationCenter

        sleepWakeObservers.append(
            wsCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleWillSleep()
                }
            }
        )

        for wakeName in [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ] {
            sleepWakeObservers.append(
                wsCenter.addObserver(forName: wakeName, object: nil, queue: .main) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.handleDidWake()
                    }
                }
            )
        }
    }

    private func handleWillSleep() {
        wakeRetryWorkItem?.cancel()
        wakeRetryWorkItem = nil
        actionExecutor.resetCaches()
        pipeline.reset()
        activeTouches = []
        activeGestureID = nil
        cursorSuppressor.setSuppressionState(active: false, preserveScrollTail: false)
        cursorSuppressor.stop()
        multitouchBridge.stop()
    }

    private func handleDidWake() {
        wakeRetryWorkItem?.cancel()
        actionExecutor.resetCaches()
        pipeline.reset()
        activeTouches = []
        activeGestureID = nil
        cursorSuppressor.setSuppressionState(active: false, preserveScrollTail: false)

        restartMonitoring()
        refreshSystemLevels()

        // Retry once after 1.5s in case internal or Bluetooth trackpads finish re-enumerating after wake
        let retry = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.restartMonitoring()
                self.refreshSystemLevels()
            }
        }
        wakeRetryWorkItem = retry
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: retry)
    }

    private func makeFrameHandler() -> @Sendable (TouchFrame) -> Void {
        let pipeline = self.pipeline
        let suppressor = self.cursorSuppressor
        return { [weak self] frame in
            guard let output = pipeline.process(frame: frame) else { return }
            if suppressor.isActive {
                suppressor.setSuppressionState(
                    active: output.shouldSuppressInput,
                    preserveScrollTail: output.preserveScrollTail
                )
            }
            DispatchQueue.main.async {
                self?.applyPipelineOutput(output)
            }
        }
    }

    func startMonitoring() {
        multitouchBridge.start(onFrame: makeFrameHandler())
    }

    func restartMonitoring() {
        multitouchBridge.restart(onFrame: makeFrameHandler())
        hasAccessibility = CursorSuppressor.hasAccessibilityPermission
        pipeline.updateSettings(store.settings)
        if store.settings.suppressCursorDuringEdgeGesture && hasAccessibility {
            cursorSuppressor.restart()
        } else {
            cursorSuppressor.stop()
        }
    }

    func toggleMasterEnabled() {
        store.settings.isEnabled.toggle()
        pipeline.updateSettings(store.settings)
        if !store.settings.isEnabled {
            actionExecutor.flushPendingWrites()
            pipeline.reset()
            cursorSuppressor.setSuppressionState(active: false, preserveScrollTail: false)
            activeGestureID = nil
        }
    }

    func flushPendingState() {
        actionExecutor.flushPendingWrites()
        store.flushSave()
    }

    func refreshSystemLevels() {
        if let vol = actionExecutor.audioController.getVolume() {
            currentVolume = vol
        }
        hasAccessibility = CursorSuppressor.hasAccessibilityPermission
    }

    func syncCursorSuppressor() {
        hasAccessibility = CursorSuppressor.hasAccessibilityPermission
        pipeline.updateSettings(store.settings)
        if store.settings.suppressCursorDuringEdgeGesture && hasAccessibility {
            cursorSuppressor.start()
        } else {
            cursorSuppressor.stop()
        }
    }

    func testHUD() {
        hudController.show(
            HUDFeedback(
                icon: "speaker.wave.3.fill",
                title: "Volume",
                value: Double(currentVolume),
                detail: "\(Int((currentVolume * 100).rounded()))%"
            )
        )
    }

    private func applyPipelineOutput(_ output: TouchPipeline.Output) {
        if let touches = output.visualizerTouches {
            activeTouches = touches
        }
        if activeGestureID != output.activeGestureID {
            activeGestureID = output.activeGestureID
        }

        if !(store.settings.suppressCursorDuringEdgeGesture && cursorSuppressor.isActive) {
            cursorSuppressor.setSuppressionState(active: false, preserveScrollTail: false)
        }

        for event in output.events {
            switch event {
            case .continuous(let config, _):
                if let hud = actionExecutor.execute(event: event, globalSettings: store.settings) {
                    hudController.show(hud)
                    if let val = hud.value, config.action == .systemVolume {
                        currentVolume = Float(val)
                    }
                    lastTriggeredDescription = "\(config.edge.shortName) · \(config.fingerCount.displayName) → \(hud.title) \(hud.detail ?? "")"
                } else {
                    lastTriggeredDescription = "\(config.edge.shortName) · \(config.fingerCount.displayName) → \(config.action.displayName)"
                }

            case .discrete(let config, let action, _):
                if let hud = actionExecutor.execute(event: event, globalSettings: store.settings) {
                    hudController.show(hud)
                }
                lastTriggeredDescription = "\(config.edge.shortName) · \(config.fingerCount.displayName) → \(action.displayName)"

            case .gestureEnded:
                _ = actionExecutor.execute(event: event, globalSettings: store.settings)
                if !output.shouldSuppressInput {
                    cursorSuppressor.setSuppressionState(
                        active: false,
                        preserveScrollTail: output.preserveScrollTail
                    )
                }
            }
        }
    }
}
