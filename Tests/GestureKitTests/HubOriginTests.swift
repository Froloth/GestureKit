import Foundation
import Testing
@testable import GestureAutomationServer

@Test func hubChecksOriginWithAndWithoutAToken() async throws {
    for secured in [false, true] {
        let hub = GestureWebHub()
        let status = try hub.start(port: 0, token: secured ? "fixture" : nil)
        defer { hub.stop() }
        let address = "http://127.0.0.1:\(status.port)"
        for origin in ["https://another.example", "null", address, ""] {
            var request = URLRequest(url: try #require(URL(string: address + "/api/link")))
            request.httpMethod = "POST"
            request.httpBody = Data("{}".utf8)
            if !origin.isEmpty { request.setValue(origin, forHTTPHeaderField: "Origin") }
            if secured { request.setValue("fixture", forHTTPHeaderField: "X-GestureHub-Token") }
            let (_, response) = try await URLSession.shared.data(for: request)
            #expect((response as? HTTPURLResponse)?.statusCode == (secured || origin.isEmpty || origin == address ? 200 : 403))
        }
    }
}

@Test func localHubAcceptsLoopbackHosts() {
    for host in ["localhost", "127.0.0.1:42", "[::1]:8080", "LOCALHOST:80"] {
        #expect(GestureWebHub.acceptsLocalRequest(host: host, origin: "http://" + host, method: "POST"))
        #expect(GestureWebHub.acceptsLocalRequest(host: host, origin: "null", method: "GET"))
    }
    for host in ["localhost.example", "127.0.0.1:65536", "localhost:", "localhost:80,example", ""] {
        #expect(!GestureWebHub.acceptsLocalRequest(host: host, origin: nil, method: "GET"))
    }
    #expect(GestureWebHub.acceptsLocalRequest(host: nil, origin: nil, method: "POST"))
    #expect(!GestureWebHub.acceptsLocalRequest(host: nil, origin: "null", method: "POST"))
}
