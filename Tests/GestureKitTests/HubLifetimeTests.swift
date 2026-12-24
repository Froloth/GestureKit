import Darwin
import Foundation
import Testing
@testable import GestureAutomationServer

@Test(arguments: ["stop", "restart", "split"])
func hubConnectionsEndWithTheirListener(_ scenario: String) async throws {
    let hub = GestureWebHub()
    let status = try hub.start(port: 0, token: UUID().uuidString)
    defer { hub.stop() }
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    try #require(fd >= 0)
    defer { close(fd) }
    var timeout = timeval(tv_sec: 5, tv_usec: 0)
    var on: Int32 = 1
    let limited = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
    let quiet = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    try #require(limited == 0)
    try #require(quiet == 0)
    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = status.port.bigEndian
    address.sin_addr.s_addr = inet_addr("127.0.0.1")
    let connected = withUnsafePointer(to: &address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    try #require(connected == 0)
    func writePart(_ text: String) throws {
        let sent = text.withCString { Darwin.send(fd, $0, text.utf8.count, 0) }
        try #require(sent == text.utf8.count)
    }
    let line = "GET /api/devices HTTP/1.1\r\n"
    if scenario == "split" { try writePart(line) }
    // An answer on a later connection shows that the listener has accepted this one.
    let url = try #require(URL(string: "http://127.0.0.1:\(status.port)/api/status"))
    let (_, response) = try await URLSession.shared.data(from: url)
    try #require((response as? HTTPURLResponse)?.statusCode == 401)
    hub.stop()
    if scenario == "restart" {
        let next = try hub.start(port: 0)
        let (_, fresh) = try await URLSession.shared.data(from: #require(URL(string: next.localURL + "api/status")))
        #expect((fresh as? HTTPURLResponse)?.statusCode == 200)
    }
    try writePart((scenario == "split" ? "" : line) + "Host: localhost\r\n\r\n")
    var bytes = [UInt8](repeating: 0, count: 16)
    let n = recv(fd, &bytes, bytes.count, 0)
    let reset = n < 0 && errno == ECONNRESET
    let reply = String(decoding: bytes.prefix(max(0, n)), as: UTF8.self)
    #expect(n == 0 || reset, "Expected a closed connection, got \(reply)")
}

@Test func linksEndWithTheListenerThatAuthorizedThem() async throws {
    let hub = GestureWebHub(), device = HubFixtureDevice()
    try hub.start(port: 0, token: "first")
    defer { hub.stop() }
    // The name lookup runs between the authorization and the moment when the link is stored.
    hub.inventory = {
        hub.inventory = { [device] }
        _ = try? hub.start(port: 0, token: "second")
        return [device]
    }
    let link = try? hub.createScopedLink(udid: device.id)
    #expect(link == nil)
    #expect(try hub.createScopedLink(udid: device.id).udid == device.id)

    hub.inventory = {
        hub.stop()
        return [device]
    }
    var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(hub.status.port)/api/link")))
    request.httpMethod = "POST"
    request.setValue("second", forHTTPHeaderField: "X-GestureHub-Token")
    request.httpBody = Data(#"{"udid":"SOME-UDID"}"#.utf8)
    let (data, response) = try await URLSession.shared.data(for: request)
    #expect((response as? HTTPURLResponse)?.statusCode == 400)
    let issued = String(decoding: data, as: UTF8.self).contains("ghs_")
    #expect(!issued)
}
