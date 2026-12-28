import Foundation
import Testing
@testable import TouchControlsCore

@Suite("GestureStore Tests")
struct GestureStoreTests {
    private func makeTempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("TouchControlsTests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    @Test("Loads defaults when no file exists")
    @MainActor
    func loadsDefaults() {
        let url = makeTempURL()
        let store = GestureStore(configURL: url)
        #expect(store.settings.gestures.count == AppSettings.defaultGestures.count)
        #expect(store.settings.isEnabled == true)
    }

    @Test("Persists changes across store instances")
    @MainActor
    func saveAndLoadRoundTrip() {
        let url = makeTempURL()
        let store1 = GestureStore(configURL: url)
        store1.settings.globalEdgeWidth = 0.21
        let added = store1.addGesture(name: "Custom Lock", edge: .left, fingerCount: .three, action: .lockScreen)
        store1.flushSave()

        let store2 = GestureStore(configURL: url)
        #expect(store2.settings.globalEdgeWidth == 0.21)
        #expect(store2.settings.gestures.contains(where: { $0.id == added.id && $0.name == "Custom Lock" }))

        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test("Export and import JSON round-trip")
    @MainActor
    func exportImportJSON() throws {
        let url = makeTempURL()
        let store = GestureStore(configURL: url)
        store.settings.showHUD = false
        let data = try store.exportJSON()

        store.resetToDefaults()
        #expect(store.settings.showHUD == true)

        try store.importJSON(data)
        #expect(store.settings.showHUD == false)

        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test("Falls back to defaults on corrupted config JSON")
    @MainActor
    func corruptedJSONFallback() throws {
        let url = makeTempURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not valid json {{{".utf8).write(to: url)

        let store = GestureStore(configURL: url)
        #expect(store.settings.gestures.count == AppSettings.defaultGestures.count)
        #expect(store.lastError != nil)

        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test("Decodes legacy config JSON without hasCompletedOnboarding")
    @MainActor
    func legacyConfigCompatibility() throws {
        let url = makeTempURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let legacyJSON = """
        {
          "isEnabled": true,
          "globalEdgeWidth": 0.18,
          "showHUD": false
        }
        """
        try Data(legacyJSON.utf8).write(to: url)

        let store = GestureStore(configURL: url)
        #expect(store.settings.globalEdgeWidth == 0.18)
        #expect(store.settings.showHUD == false)
        #expect(store.settings.hasCompletedOnboarding == false)
        #expect(store.settings.suppressCursorDuringEdgeGesture == true)
        #expect(store.lastError == nil)

        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test("Detects and strips shell commands on import when requested")
    @MainActor
    func detectsAndStripsImportedShellCommands() {
        let url = makeTempURL()
        let store = GestureStore(configURL: url, saveDebounceInterval: 0)
        var imported = AppSettings.defaults
        imported.gestures[0].action = .shellCommand("echo hi")

        let commands = store.shellCommands(in: imported)
        #expect(commands == ["echo hi"])

        store.applyImportedSettings(imported, stripShellCommands: true)
        #expect(store.shellCommands(in: store.settings).isEmpty)
        #expect(store.settings.gestures[0].isEnabled == false)

        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
