import Foundation
import Observation

@Observable
@MainActor
public final class GestureStore {
    public var settings: AppSettings {
        didSet {
            guard !isLoading else { return }
            scheduleSave()
        }
    }

    public private(set) var lastError: String?
    public let configURL: URL

    private var isLoading = false
    private var saveWorkItem: DispatchWorkItem?
    private let saveDebounceInterval: TimeInterval
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(configURL: URL? = nil, saveDebounceInterval: TimeInterval = 0.25) {
        self.configURL = configURL ?? Self.defaultConfigURL()
        self.saveDebounceInterval = saveDebounceInterval

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = encoder
        self.decoder = JSONDecoder()

        self.settings = .defaults
        self.load()
    }

    public static func defaultConfigURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("TouchControls", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    public func load() {
        isLoading = true
        defer { isLoading = false }

        guard FileManager.default.fileExists(atPath: configURL.path) else {
            settings = .defaults
            return
        }

        do {
            let data = try Data(contentsOf: configURL)
            settings = try decoder.decode(AppSettings.self, from: data)
            lastError = nil
        } catch {
            settings = .defaults
            lastError = "Failed to load saved configuration (\(error.localizedDescription)). Restored defaults."
        }
    }

    private func scheduleSave() {
        guard saveDebounceInterval > 0 else {
            save()
            return
        }
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.save()
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + saveDebounceInterval, execute: work)
    }

    /// Immediately writes any pending debounced changes to disk (called on app termination).
    public func flushSave() {
        guard saveWorkItem != nil else { return }
        saveWorkItem?.cancel()
        saveWorkItem = nil
        save()
    }

    public func save() {
        saveWorkItem?.cancel()
        saveWorkItem = nil
        do {
            let directory = configURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try encoder.encode(settings)
            try data.write(to: configURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = "Failed to save configuration: \(error.localizedDescription)"
        }
    }

    @discardableResult
    public func addGesture(
        name: String = "New Gesture",
        edge: TrackpadEdge = .right,
        fingerCount: FingerCount = .two,
        action: GestureAction = .systemVolume
    ) -> GestureConfig {
        let gesture = GestureConfig(
            name: name,
            isEnabled: true,
            edge: edge,
            fingerCount: fingerCount,
            direction: edge.normalizedDirectionDefault,
            action: action,
            secondaryAction: action.isContinuous ? nil : (action.naturalReverseAction ?? .previousTrack)
        )
        settings.gestures.append(gesture)
        return gesture
    }

    @discardableResult
    public func duplicateGesture(_ id: UUID) -> GestureConfig? {
        guard let source = settings.gestures.first(where: { $0.id == id }) else { return nil }
        var copy = source
        copy.id = UUID()
        copy.name = "\(source.name) Copy"
        if let index = settings.gestures.firstIndex(where: { $0.id == id }) {
            settings.gestures.insert(copy, at: index + 1)
        } else {
            settings.gestures.append(copy)
        }
        return copy
    }

    public func deleteGesture(_ id: UUID) {
        settings.gestures.removeAll { $0.id == id }
    }

    public func toggleGesture(_ id: UUID) {
        guard let index = settings.gestures.firstIndex(where: { $0.id == id }) else { return }
        settings.gestures[index].isEnabled.toggle()
    }

    public func resetToDefaults() {
        settings = .defaults
        save()
    }

    public func exportJSON() throws -> Data {
        try encoder.encode(settings)
    }

    public func decodeImportedSettings(_ data: Data) throws -> AppSettings {
        try decoder.decode(AppSettings.self, from: data)
    }

    public func shellCommands(in settings: AppSettings) -> [String] {
        settings.gestures.compactMap { gesture in
            if case .shellCommand(let cmd) = gesture.action {
                let trimmed = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            return nil
        } + settings.gestures.compactMap { gesture in
            if case .shellCommand(let cmd) = gesture.secondaryAction {
                let trimmed = cmd.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            return nil
        }
    }

    public func applyImportedSettings(_ decoded: AppSettings, stripShellCommands: Bool = false) {
        var next = decoded
        if stripShellCommands {
            next.gestures = next.gestures.map { gesture in
                var updated = gesture
                if case .shellCommand = updated.action {
                    updated.action = .shellCommand("")
                    updated.isEnabled = false
                }
                if case .shellCommand = updated.secondaryAction {
                    updated.secondaryAction = nil
                }
                return updated
            }
        }
        settings = next
        save()
    }

    public func importJSON(_ data: Data) throws {
        let decoded = try decodeImportedSettings(data)
        applyImportedSettings(decoded)
    }
}
