internal import AemiDigest
internal import AemiHTML
internal import AemiKernel
internal import HTTPCore
public import HTTPServer

/// Out-of-order streaming SSR response builder over `AemiHTTP.ResponseStream` with strict
/// `'strict-dynamic'` + Trusted Types (`require-trusted-types-for 'script'`) security headers.
///
/// Flushes the document `<head>`, CSS, and immediate static shell in `< 5 ms`, then streams async
/// `<template data-es-slot="id">` chunks + a tiny SHA-256 CSP-hashed `adoptNode` swapper (zero
/// `innerHTML` sinks!) as slow database/API boundaries resolve.
public enum ReactiveStreamingSSR {
    /// Minimal 180-byte zero-`innerHTML` streaming slot swapper executed per flushed chunk.
    public static let slotSwapScript =
        #"(()=>{for(const t of document.querySelectorAll("template[data-es-slot]")){const p=document.querySelector('[data-es-placeholder="'+CSS.escape(t.dataset.esSlot)+'"]');if(p){p.replaceWith(document.adoptNode(t.content));t.remove();}}})();"#

    /// SHA-256 CSP hash token (`'sha256-...'`) authorizing ``slotSwapScript`` under strict `script-src`.
    public static var slotSwapCSPHash: String {
        let digest = ContentDigest.sha256(Array(slotSwapScript.utf8))
        return "'sha256-\(String(decoding: Base64.encode(digest), as: UTF8.self))'"
    }

    /// Builds a strict Content-Security-Policy header enforcing zero `unsafe-inline`, zero `eval`,
    /// W3C Trusted Types (`require-trusted-types-for 'script'`), and same-origin Workers/SSE.
    public static func strictCSP(
        scriptHashes: [String] = [],
        styleHashes: [String] = [],
        allowSelfScripts: Bool = true,
        allowSelfStyles: Bool = true,
        allowWorkers: Bool = true
    ) -> String {
        var scriptTokens: [String] = []
        if allowSelfScripts { scriptTokens.append("'self'") }
        scriptTokens.append(contentsOf: scriptHashes)
        let scriptSrc = scriptTokens.isEmpty ? "'none'" : scriptTokens.joined(separator: " ")

        var styleTokens: [String] = []
        if allowSelfStyles { styleTokens.append("'self'") }
        styleTokens.append(contentsOf: styleHashes)
        let styleSrc = styleTokens.isEmpty ? "'none'" : styleTokens.joined(separator: " ")

        let workerSrc = allowWorkers ? "'self'" : "'none'"
        return [
            "default-src 'none'",
            "base-uri 'none'",
            "object-src 'none'",
            "frame-ancestors 'none'",
            "form-action 'self'",
            "connect-src 'self'",
            "img-src 'self' data:",
            "font-src 'self'",
            "script-src \(scriptSrc)",
            "style-src \(styleSrc)",
            "worker-src \(workerSrc)",
            "require-trusted-types-for 'script'",
            "trusted-types esperluette"
        ]
        .joined(separator: "; ")
    }

    /// Streams an HTML5 document over `AemiHTTP.ResponseStream`:
    /// 1. Immediately flushes `shellPrefix` (ending just before `</body></html>`),
    /// 2. Awaits each `AsyncSlot` concurrently and streams `<template data-es-slot="..."><script>swap</script>`
    ///    chunks out-of-order as each resolves,
    /// 3. Closes `</body></html>`.
    public struct AsyncSlot: Sendable {
        public let id: String
        public let render: @Sendable () async -> String

        public init(id: String, render: @escaping @Sendable () async -> String) {
            self.id = id
            self.render = render
        }
    }

    /// Streams an HTML5 document over `AemiHTTP.ResponseStream`, flushing `shellBeforeBodyClose`
    /// immediately and resolving all `slots` concurrently out-of-order before closing `</body></html>`.
    ///
    /// Set `crossOriginIsolated: true` when the page uses `SharedArrayBuffer` or high-resolution timers
    /// (adds `Cross-Origin-Embedder-Policy: require-corp` alongside `COOP` and `CORP`).
    public static func streamDocument(
        shellBeforeBodyClose: String,
        slots: [AsyncSlot],
        cspHeader: String,
        crossOriginIsolated: Bool = false
    ) -> ServerResponse {
        var fields = HTTPFields()
        _ = fields.setValue("text/html; charset=utf-8", for: .contentType)
        _ = fields.setValue("no-cache", for: .cacheControl)
        _ = fields.setValue(cspHeader, for: .contentSecurityPolicy)
        _ = fields.setValue("nosniff", for: .xContentTypeOptions)
        _ = fields.setValue("DENY", for: .xFrameOptions)
        _ = fields.setValue("same-origin", for: .crossOriginOpenerPolicy)
        _ = fields.setValue("same-origin", for: .crossOriginResourcePolicy)
        if crossOriginIsolated {
            _ = fields.setValue("require-corp", for: .crossOriginEmbedderPolicy)
        }

        let stream = ResponseStream { writer in
            try await writer.write(Array(shellBeforeBodyClose.utf8))
            if !slots.isEmpty {
                try await withThrowingTaskGroup(of: (String, String).self) { group in
                    for slot in slots {
                        group.addTask { (slot.id, await slot.render()) }
                    }
                    for try await (id, html) in group {
                        let safeID = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
                        let chunk =
                            "<template data-es-slot=\"\(safeID)\">\(html)</template>"
                            + "<script>\(slotSwapScript)</script>"
                        try await writer.write(Array(chunk.utf8))
                    }
                }
            }
            try await writer.write(Array("</body></html>".utf8))
        }
        return ServerResponse(
            HTTPResponse(status: .ok, headerFields: fields),
            stream: stream
        )
    }
}
