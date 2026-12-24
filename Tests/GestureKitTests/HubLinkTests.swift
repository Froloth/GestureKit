import Foundation
import SimBridge
import Testing
@testable import GestureAutomationServer

@Test func shareLinkRequiresKnownDevice() async throws {
    let hub = GestureWebHub()
    let status = try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    for id in [#""unknown-\#(UUID())""#, "42", "{"] {
        var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(status.port)/api/link")))
        request.httpMethod = "POST"
        request.setValue("fixture", forHTTPHeaderField: "X-GestureHub-Token")
        request.httpBody = Data("{\"udid\":\(id)}".utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        #expect((response as? HTTPURLResponse)?.statusCode == 400)
        let issued = String(decoding: data, as: UTF8.self).contains("ghs_")
        #expect(!issued)
    }
}

@Test func linkAllowsOmittedDevice() async throws {
    let hub = GestureWebHub()
    let status = try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    for body in ["", "{}", #"{"udid":null}"#, #"{"udid":""}"#] {
        var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(status.port)/api/link")))
        request.httpMethod = "POST"
        request.setValue("fixture", forHTTPHeaderField: "X-GestureHub-Token")
        request.httpBody = Data(body.utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(obj["udid"] is NSNull)
        #expect(obj["allowControl"] as? Bool == false)
    }
}

final class HubFixtureDevice: GHSimDeviceInfo {
    var id = "SOME-UDID"
    var label = "Fixture"
    var booted = false
    override var udid: String { id }
    override var name: String { label }
    override var isBooted: Bool { booted }
}

@Test func scopedLinkBindsTheResolvedIdentifier() throws {
    let hub = GestureWebHub()
    let first = HubFixtureDevice(), second = HubFixtureDevice()
    second.id = "OTHER-UDID"
    hub.inventory = { [first] }
    try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    let link = try hub.createScopedLink(udid: "fixture", allowControl: true)
    #expect(link.udid == first.id)
    #expect(link.localURL.hasSuffix("&udid=SOME-UDID"))
    hub.inventory = { [first, second] }
    #expect(throws: (any Error).self) { try hub.createScopedLink(udid: "Fixture") }
    first.label = "Renamed"
    #expect(link.udid == first.id)
    let next = try hub.createScopedLink(udid: "Fixture")
    #expect(next.udid == second.id)
    second.label = first.id
    let exact = try hub.createScopedLink(udid: first.id.lowercased())
    #expect(exact.udid == first.id)
}
