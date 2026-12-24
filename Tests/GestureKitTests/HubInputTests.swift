import Foundation
import Testing
@testable import GestureAutomationServer

@Test func hubValidatesInputRangesBeforeLeaseLookup() async throws {
    let hub = GestureWebHub()
    let status = try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    let cases: [(String, [String: Any])] = [
        ("gesture", ["action": "tap", "seconds": 1e11]),
        ("gesture", ["action": "drag", "seconds": 1e18]),
        ("gesture", ["action": "vision_zoom", "seconds": "3600.1"]),
        ("input", ["action": "control", "control": "crown", "value": 1e19]),
        ("input", ["action": "control", "control": "crown", "value": true]),
        ("input", ["action": "button", "hold": 3601]),
        ("inspect", ["action": "screenshot", "dual": true, "path": "unused.png", "seconds": 1e18])
    ]
    for (tool, args) in cases {
        var request = URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(status.port)/api/mcp")))
        request.httpMethod = "POST"
        request.setValue("fixture", forHTTPHeaderField: "X-GestureHub-Token")
        let params: [String: Any] = ["name": tool, "arguments": args]
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": params
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let result = try #require(obj["result"] as? [String: Any])
        #expect(result["isError"] as? Bool == true)
        #expect(String(decoding: data, as: UTF8.self).contains("out of range"))
    }
}
