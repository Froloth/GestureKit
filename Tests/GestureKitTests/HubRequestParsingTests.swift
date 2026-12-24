import Foundation
import Testing
@testable import GestureAutomationServer

@Test func repeatedHubQueryKeepsFirstValue() async throws {
    let hub = GestureWebHub()
    let status = try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    for (query, code) in [("x=1&x=2", 401), ("token=no&token=fixture", 401), ("token=fixture&token=no", 200)] {
        let url = try #require(URL(string: "http://127.0.0.1:\(status.port)/api/status?\(query)"))
        let (_, response) = try await URLSession.shared.data(from: url)
        #expect((response as? HTTPURLResponse)?.statusCode == code)
    }
}

@Test func hubValidatesRequestFraming() {
    let head = "POST / HTTP/1.1\r\n"
    for bad in ["-1", "4000001", "0\r\nContent-Length: 0", "1e20", "9999999999999999999999", ""] {
        #expect(GestureWebHub.parseContentLength(head + "Content-Length: " + bad) == nil)
    }
    for header in ["Transfer-Encoding: chunked", "transfer-encoding:", "Bad Header: x", "MissingColon", "x: y\nz"] {
        #expect(GestureWebHub.parseContentLength(head + header) == nil)
    }
    #expect(GestureWebHub.parseContentLength(head + "Host: localhost") == 0)
    #expect(GestureWebHub.parseContentLength(head + "content-length: 4000000") == 4_000_000)
}
