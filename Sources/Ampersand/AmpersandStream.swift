internal import AemiDigest
internal import AemiKernel
internal import AmpersandCore
public import HTTPCore
public import HTTPServer

/// Out-of-order streaming HTML response builder over `AemiHTTP.ResponseStream` with strict CSP,
/// Trusted Types (`require-trusted-types-for 'script'`), and zero-copy fast paths.
public enum AmpersandStream {
    /// Minimal 180-byte zero-`innerHTML` slot swapper executed per flushed async chunk.
    public static let slotSwapScript =
        #"(()=>{for(const t of document.querySelectorAll("template[data-es-slot]")){const p=document.querySelector('[data-es-placeholder="'+CSS.escape(t.dataset.esSlot)+'"]');if(p){p.replaceWith(document.adoptNode(t.content));t.remove();}}})();"#

    private static let bodyCloseBytes = Array("</body></html>".utf8)
    private static let templateOpenBytes = Array("<template data-es-slot=\"".utf8)
    private static let templateMidBytes = Array("\">".utf8)
    private static let templateCloseScriptBytes = Array("</template><script>\(slotSwapScript)</script>".utf8)

    /// Exact SHA-256 CSP hash token (`'sha256-...'`) authorizing ``slotSwapScript`` (computed once).
    public static let slotSwapCSPHash: String = {
        let digest = ContentDigest.sha256(Array(slotSwapScript.utf8))
        return "'sha256-\(String(decoding: Base64.encode(digest), as: UTF8.self))'"
    }()

    /// Builds a strict Content-Security-Policy header enforcing zero `unsafe-inline`, zero `eval`,
    /// W3C Trusted Types (`require-trusted-types-for 'script'`), and same-origin Workers/SSE.
    public static func strictCSP(
        scriptHashes: [String] = [],
        styleHashes: [String] = [],
        allowSelfScripts: Bool = true,
        allowSelfStyles: Bool = true,
        allowWorkers: Bool = true,
        hotReload: Bool = false
    ) -> String {
        var scriptTokens: [String] = []
        if allowSelfScripts { scriptTokens.append("'self'") }
        scriptTokens.append(contentsOf: scriptHashes)
        if hotReload { scriptTokens.append(AmpersandHotReload.clientScriptCSPHash) }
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

    /// Pre-computes immutable HTML response headers once at server startup for zero-allocation dispatch.
    public static func documentHeaders(cspHeader: String, crossOriginIsolated: Bool = false) -> HTTPFields {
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
        return fields
    }

    /// Asynchronous HTML fragment resolved concurrently and streamed out of order into `data-es-placeholder="id"`.
    public struct AsyncSlot: Sendable {
        public let id: String
        public let render: @Sendable () async -> String

        public init(id: String, render: @escaping @Sendable () async -> String) {
            self.id = id
            self.render = render
        }
    }

    /// Streams an HTML5 document over `AemiHTTP.ResponseStream`, flushing `shellBeforeBodyClose`
    /// immediately and resolving all `slots` concurrently before closing `</body></html>`.
    public static func streamDocument(
        shellBeforeBodyClose: String,
        slots: [AsyncSlot],
        cspHeader: String,
        crossOriginIsolated: Bool = false
    ) -> ServerResponse {
        streamDocument(
            shellBytes: Array(shellBeforeBodyClose.utf8),
            slots: slots,
            headers: documentHeaders(cspHeader: cspHeader, crossOriginIsolated: crossOriginIsolated)
        )
    }

    /// Zero-copy fast path using pre-encoded `shellBytes` and prebuilt ``documentHeaders(cspHeader:crossOriginIsolated:)``.
    /// When `slots` is empty, returns a direct contiguous `[UInt8]` response with zero chunked-stream overhead.
    public static func streamDocument(
        shellBytes: [UInt8],
        slots: [AsyncSlot] = [],
        headers: HTTPFields
    ) -> ServerResponse {
        if slots.isEmpty {
            var body = shellBytes
            body.append(contentsOf: bodyCloseBytes)
            return ServerResponse(HTTPResponse(status: .ok, headerFields: headers), body: body)
        }
        let stream = ResponseStream { writer in
            try await writer.write(shellBytes)
            try await withThrowingTaskGroup(of: (String, String).self) { group in
                for slot in slots {
                    group.addTask { (slot.id, await slot.render()) }
                }
                for try await (id, html) in group {
                    var chunk: [UInt8] = []
                    chunk.reserveCapacity(
                        templateOpenBytes.count + id.utf8.count + html.utf8.count + templateCloseScriptBytes.count + 4
                    )
                    chunk.append(contentsOf: templateOpenBytes)
                    for b in id.utf8
                    where (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 45 || b == 95 {
                        chunk.append(b)
                    }
                    chunk.append(contentsOf: templateMidBytes)
                    chunk.append(contentsOf: html.utf8)
                    chunk.append(contentsOf: templateCloseScriptBytes)
                    try await writer.write(chunk)
                }
            }
            try await writer.write(bodyCloseBytes)
        }
        return ServerResponse(
            HTTPResponse(status: .ok, headerFields: headers),
            stream: stream
        )
    }
}
