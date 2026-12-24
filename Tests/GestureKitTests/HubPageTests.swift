import Foundation
import JavaScriptCore
import Testing
@testable import GestureAutomationServer

@Test func hubPageScriptsParse() async throws {
    let hub = GestureWebHub()
    let status = try hub.start(port: 0, token: "fixture")
    defer { hub.stop() }
    let scripts = try NSRegularExpression(pattern: #"<script\b[^>]*>(.*?)</script>|\bon\w+="([^"]*)""#,
                                         options: [.caseInsensitive, .dotMatchesLineSeparators])
    for authorized in [false, true] {
        let address = "http://127.0.0.1:\(status.port)/" + (authorized ? "?token=fixture" : "")
        let (data, _) = try await URLSession.shared.data(from: #require(URL(string: address)))
        let html = String(decoding: data, as: UTF8.self)
        let matches = scripts.matches(in: html, range: NSRange(html.startIndex..., in: html))
        #expect(matches.contains { $0.range(at: 2).location != NSNotFound })
        if authorized { #expect(matches.contains { $0.range(at: 1).location != NSNotFound }) }
        let context = try #require(JSContext())
        let function = try #require(context.objectForKeyedSubscript("Function"))
        for match in matches {
            let group = match.range(at: 1).location == NSNotFound ? 2 : 1
            let range = try #require(Range(match.range(at: group), in: html))
            // Compile the script or event handler without running browser code.
            _ = function.construct(withArguments: [String(html[range])])
            #expect(context.exception == nil)
        }
    }
}
