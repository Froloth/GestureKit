import Foundation
import Testing
@testable import GestureAutomationServer

@Test func scopedStatusDoesNotRevealFullURLs() async throws {
    let hub = GestureWebHub()
    let master = UUID().uuidString
    let status = try hub.start(port: 0, token: master)
    defer { hub.stop() }
    let other = try hub.createScopedLink()
    for control in [false, true] {
        let link = try hub.createScopedLink(allowControl: control)
        for path in ["", "api/status", "missing"] {
            let url = try #require(URL(string: "http://127.0.0.1:\(status.port)/\(path)?token=\(link.token)"))
            let (data, response) = try await URLSession.shared.data(from: url)
            let http = try #require(response as? HTTPURLResponse)
            #expect(http.statusCode == (path == "missing" ? 404 : 200))
            let reply = String(decoding: data, as: UTF8.self) + String(describing: http.allHeaderFields)
            let hasSecret = reply.contains(master) || reply.contains(other.token)
            #expect(!hasSecret)
            #expect(http.value(forHTTPHeaderField: "Referrer-Policy") == "no-referrer")
            if path == "api/status" {
                let exposesURLs = reply.contains("localURL") || reply.contains("lanURL")
                #expect(!exposesURLs)
            }
        }
    }
}
