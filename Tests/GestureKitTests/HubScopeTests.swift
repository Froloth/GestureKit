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

@Test func deviceLinkAuthorizesOnlyItsTarget() async throws {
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
