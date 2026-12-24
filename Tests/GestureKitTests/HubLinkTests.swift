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
    var runtime = "iOS"
    override var udid: String { id }
    override var name: String { label }
    override var isBooted: Bool { booted }
    override var runtimeName: String { runtime }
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

@Test func linkLifetimeReadsNumberAndUnit() {
    for (text, seconds) in [("30m", 1_800), ("1 h", 3_600), (" 2 d ", 172_800), ("90", 90), ("45s", 45), ("5s", 30),
                            ("expired", 1_800), ("m", 1_800), ("later", 1_800), ("", 1_800), ("inf", 1_800),
                            ("nan", 1_800), ("-inf", 1_800), ("inf d", 1_800), ("nan h", 1_800), ("1e308 d", 1_800)] as [(String, Double)] {
        #expect(GestureWebHub.parseTTL(text) == seconds)
    }
    #expect(GestureWebHub.parseTTL(nil) == 1_800)
}

@Test(arguments: [Double.infinity, -.infinity, .nan])
func linkLifetimeIsFinite(_ seconds: Double) throws {
    let hub = GestureWebHub()
    try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    let left = try hub.createScopedLink(ttlSeconds: seconds).expiresAt.timeIntervalSinceNow
    #expect(left > 1_790 && left <= 1_800)
}

@Test func namesSkipSimulatorsWithoutARuntime() throws {
    let hub = GestureWebHub()
    let first = HubFixtureDevice(), second = HubFixtureDevice()
    second.id = "OTHER-UDID"
    second.runtime = ""
    hub.inventory = { [first, second] }
    #expect((try? hub.resolveUDID("fixture")) == first.id)
    #expect((try? hub.resolveUDID("other-udid")) == second.id)
    second.booted = true
    #expect((try? hub.resolveUDID("fixture")) == nil)
    #expect((try? hub.resolveUDID("fixture", preferBooted: true)) == second.id)
    (second.booted, first.runtime) = (false, "")
    #expect((try? hub.resolveUDID("fixture")) == nil)
}
