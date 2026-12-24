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
        let (data, response) = try await URLSession.shared.data(from: #require(URL(string: address)))
        #expect((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-Frame-Options") == "DENY")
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

@Test func hubPageShowsDeviceNamesAsText() async throws {
    let hub = GestureWebHub()
    let status = try hub.start(port: 0)
    defer { hub.stop() }
    let (data, _) = try await URLSession.shared.data(from: #require(URL(string: status.localURL)))
    let html = String(decoding: data, as: UTF8.self)
    let open = try #require(html.range(of: "<script>")), close = try #require(html.range(of: "</script>"))
    let context = try #require(JSContext())
    // A small document that records text and markup separately.
    context.evaluateScript("""
    var markup = [], nodes = {};
    function element() {
      return { style: {}, dataset: {}, kids: [], textContent: '',
        set innerHTML(v) { markup.push(v); this.kids = []; },
        append(...k) { this.kids.push(...k); }, prepend(...k) { this.kids.unshift(...k); }, appendChild(k) { this.kids.push(k); } };
    }
    var document = { createElement: element, getElementById: id => nodes[id] = nodes[id] || element() };
    var location = { search: '' }, setInterval = () => 0, setTimeout = () => 0;
    function URLSearchParams() { this.get = () => null; }
    var fixture = { ok: true, runningCount: 0, totalMemory: '0 MB', devices: [
      { udid: 'A', name: 'Phone <b title="x">bold</b>', runtime: 'iOS <i>', booted: false } ] };
    var fetch = async () => ({ ok: true, json: async () => fixture });
    """)
    context.evaluateScript(String(html[open.upperBound..<close.lowerBound]))
    #expect(context.exception == nil)
    let row = "nodes.devs.kids[0]"
    #expect(context.evaluateScript("nodes.devs.kids.length")?.toInt32() == 1)
    #expect(context.evaluateScript("markup.some(m => m.includes('<b') || m.includes('<i>'))")?.toBool() == false)
    #expect(context.evaluateScript(row + ".kids[0].textContent")?.toString() == #"Phone <b title="x">bold</b>"#)
    #expect(context.evaluateScript(row + ".kids[1].textContent")?.toString() == "iOS <i>")
}
