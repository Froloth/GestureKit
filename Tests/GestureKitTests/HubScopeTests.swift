import Foundation
import Testing
@testable import GestureAutomationServer

@Test func deviceScopeExcludesFleetCommands() {
    for command in ["telemetry", "frozen", "pairs", "fidelity", "saved_list", "saved_save", "saved_restore",
                    "saved_delete", "pool_status", "pool_up", "pool_take", "pool_release", "pool_down"] {
        #expect(GestureWebHub.requiresFleetAccess(command))
    }
    #expect(!GestureWebHub.requiresFleetAccess("net_mock_list"))
}

@Test(.needsSimulatorKit) func deviceLinkAuthorizesOnlyItsTarget() async throws {
    let hub = GestureWebHub()
    let first = HubFixtureDevice(), second = HubFixtureDevice()
    second.id = "OTHER-UDID"
    second.label = "Other"
    hub.inventory = { [first, second] }
    let status = try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    func code(_ token: String, _ command: String, _ target: String? = nil) async throws -> Int {
        let url = try #require(URL(string: "http://127.0.0.1:\(status.port)/api/v1/exec"))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(token, forHTTPHeaderField: "X-GestureHub-Token")
        var options = ["cmd": command]
        options["udid"] = target
        request.httpBody = try JSONSerialization.data(withJSONObject: options)
        let (_, response) = try await URLSession.shared.data(for: request)
        return try #require(response as? HTTPURLResponse).statusCode
    }
    for control in [false, true] {
        let link = try hub.createScopedLink(udid: first.label, allowControl: control)
        for command in ["pool_status", "saved_list", "frozen", "fidelity", "pairs", "telemetry"] {
            #expect(try await code(link.token, command) == 403)
        }
        for target in [second.id, second.label, "Unknown"] {
            #expect(try await code(link.token, "net_mock_list", target) == 403)
        }
        for target in [nil, first.id, first.label] {
            #expect(try await code(link.token, "net_mock_list", target) == 200)
        }
    }
    #expect(try await code("fixture", "net_mock_list", "Unknown") == 400)
}

private func hubCode(_ hub: GestureWebHub, _ token: String, _ path: String, _ body: [String: Any]) async throws -> Int {
    var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(hub.status.port)\(path)")))
    request.httpMethod = "POST"
    request.setValue(token, forHTTPHeaderField: "X-GestureHub-Token")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (_, response) = try await URLSession.shared.data(for: request)
    return try #require(response as? HTTPURLResponse).statusCode
}

@Test(.needsSimulatorKit) func sharedNameSelectsTheBootedSimulator() async throws {
    let hub = GestureWebHub()
    let first = HubFixtureDevice(), second = HubFixtureDevice()
    second.id = "OTHER-UDID"
    hub.inventory = { [first, second] }
    try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    let wide = try hub.createScopedLink(allowControl: true), bound = try hub.createScopedLink(udid: first.id, allowControl: true)
    let body = ["cmd": "net_mock_list", "udid": first.label]
    for (firstBooted, secondBooted, code) in [(false, true, 200), (false, false, 400), (true, true, 400)] {
        (first.booted, second.booted) = (firstBooted, secondBooted)
        for token in ["fixture", wide.token] {
            #expect(try await hubCode(hub, token, "/api/v1/exec", body) == code)
        }
        #expect(try await hubCode(hub, bound.token, "/api/v1/exec", body) == 403)
        #expect(throws: (any Error).self) { try hub.createScopedLink(udid: first.label) }
    }
    (first.booted, second.booted) = (false, true)
    #expect(try hub.resolveUDID("fixture", preferBooted: true) == second.id)
}

@Test(.needsSimulatorKit) func omittedTargetMayBeNull() async throws {
    let hub = GestureWebHub()
    let device = HubFixtureDevice()
    hub.inventory = { [device] }
    try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    let link = try hub.createScopedLink(udid: device.id)
    let targets: [(Any, Int)] = [(NSNull(), 200), ("", 200), (42, 400), ([device.id], 400)]
    for (target, code) in targets {
        #expect(try await hubCode(hub, link.token, "/api/v1/exec", ["cmd": "net_mock_list", "udid": target]) == code)
    }
}

@Test func actionsUseTheStoredIdentifier() async throws {
    let hub = GestureWebHub()
    let device = HubFixtureDevice()
    hub.inventory = { [device] }
    hub.isProtected = { $0 == device.id }
    try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    let link = try hub.createScopedLink(udid: device.id, allowControl: true)
    for target in [device.id, device.id.lowercased()] {
        #expect(try await hubCode(hub, "fixture", "/api/action", ["op": "tap", "udid": target]) == 403)
        #expect(try await hubCode(hub, link.token, "/api/action", ["op": "tap", "udid": target]) == 403)
    }
    // Only an operation without effect is safe to send here.
    for target in ["booted", "all", "SOME"] {
        #expect(try await hubCode(hub, "fixture", "/api/action", ["op": "none", "udid": target]) == 400)
    }
}

@Test(arguments: ["boot", "shutdown", "restart", "freeze", "thaw"])
func shareLinksLeaveProtectedSimulatorsAlone(_ op: String) async throws {
    let hub = GestureWebHub(), device = HubFixtureDevice()
    hub.inventory = { [device] }
    // Every simulator is protected here, so no lifecycle command can start.
    hub.isProtected = { _ in true }
    try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    for target in [nil, device.id] {
        let link = try hub.createScopedLink(udid: target, allowControl: true)
        #expect(try await hubCode(hub, link.token, "/api/action", ["op": op, "udid": device.id]) == 403)
    }
}
