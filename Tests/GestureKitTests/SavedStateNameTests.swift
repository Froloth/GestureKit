import Foundation
import GestureCore
import SimBridge
import Testing
@testable import SimulatorEngine
@testable import SimulatorTurbo

@Test(.needsSimulatorKit, arguments: ["", " ", ".", ".."])
func savedStatesNeedAName(_ name: String) throws {
    let fm = FileManager.default
    let parent = fm.temporaryDirectory.appendingPathComponent("saved-names-\(UUID().uuidString)", isDirectory: true)
    let base = parent.appendingPathComponent("saved_states", isDirectory: true)
    let copy = base.appendingPathComponent("kept/data", isDirectory: true)
    try fm.createDirectory(at: copy, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: parent) }

    #expect(throws: GestureHubError.self) { try SimulatorSavedStates.delete(name: name, baseDirectory: base) }
    #expect(fm.fileExists(atPath: copy.path))
    // The device is unknown, so neither call can reach a simulator.
    let hub = try SimulatorHub()
    let unknown = "unknown-\(UUID().uuidString)"
    let calls: [() throws -> Void] = [
        { _ = try SimulatorSavedStates.save(udid: unknown, name: name, replace: true, hub: hub, baseDirectory: base) },
        { _ = try SimulatorSavedStates.restore(name: name, targetDeviceNameOrUDID: unknown, hub: hub, baseDirectory: base) }
    ]
    for call in calls {
        let error = #expect(throws: GestureHubError.self) { try call() }
        #expect(error?.localizedDescription.contains("이름이 올바르지") == true)
    }
    #expect(fm.fileExists(atPath: copy.path))
}

@Test func savedStateNamesKeepDots() throws {
    #expect(try SimulatorSavedStates.checkedName("before 1.2") == "before_1.2")
    #expect(try SimulatorSavedStates.checkedName("...") == "...")
}
