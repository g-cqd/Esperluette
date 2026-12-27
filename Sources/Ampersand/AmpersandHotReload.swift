internal import AemiDigest
internal import AemiKernel
internal import AmpersandCore
internal import HTTPCore
public import HTTPServer

/// Dev-only Server-Sent Events (SSE) Hot Reload & CSS HMR hub for `Ampersand` servers.
///
/// Mount `Route.get("/__amp_hmr") { _, _, _ in await hotReload.streamResponse() }` in dev mode
/// and pass `hotReload: true` to ``AmpersandDocument/render(title:lang:theme:cssPath:modulePath:entityGraph:hotReload:route:body:)``
/// and ``ReactiveStreamingSSR/strictCSP(scriptHashes:styleHashes:allowSelfScripts:allowSelfStyles:allowWorkers:hotReload:)``.
///
/// - **CSS HMR (`notifyCSSUpdate()`):** swaps `<link rel="stylesheet">` in place without reloading
///   the page, preserving live signals, form inputs, and scroll position.
/// - **Swift server restart (`esperluette dev --live`):** when the server restarts with a new
///   ``bootID``, connected browsers reconnect automatically and reload in `< 100 ms`.
public actor AmpersandHotReload {
    /// Unique identifier for this server boot (triggers browser auto-reload when the server restarts).
    public let bootID: String
    private var subscribers: [Int: AsyncStream<String>.Continuation] = [:]
    private var nextID: Int = 1

    /// Creates a new hot-reload hub with a unique `bootID`.
    public init(bootID: String = String(UInt64.random(in: 1 ... .max), radix: 16)) {
        self.bootID = bootID
    }

    /// Tiny zero-`innerHTML` dev-only SSE client supporting live CSS HMR and server-restart reload.
    public static let clientScript =
        #"(()=>{let b=null;const es=new EventSource("/__amp_hmr");es.addEventListener("hello",e=>{if(b&&b!==e.data)location.reload();b=e.data;});es.addEventListener("reload",()=>location.reload());es.addEventListener("css",e=>{for(const l of document.querySelectorAll('link[rel="stylesheet"]')){const u=new URL(l.href);u.searchParams.set("_hmr",e.data);const n=l.cloneNode();n.href=u.toString();n.onload=()=>l.remove();l.after(n);}});})();"#

    /// Exact SHA-256 CSP hash token (`'sha256-...'`) authorizing ``clientScript`` under strict CSP.
    public static let clientScriptCSPHash: String = {
        let digest = ContentDigest.sha256(Array(clientScript.utf8))
        return "'sha256-\(String(decoding: Base64.encode(digest), as: UTF8.self))'"
    }()

    /// Pre-encoded `<script>...</script>` UTF-8 bytes appended by ``AmpersandDocument`` when `hotReload: true`.
    public static let inlineScriptTagBytes: [UInt8] = Array("<script>\(clientScript)</script>".utf8)

    /// Broadcasts a zero-reload CSS swap to all connected dev browsers.
    public func notifyCSSUpdate(version: String = String(UInt64.random(in: 1 ... .max), radix: 16)) {
        broadcast("event: css\ndata: \(version)\n\n")
    }

    /// Broadcasts a full page reload to all connected dev browsers.
    public func notifyReload() {
        broadcast("event: reload\ndata: 1\n\n")
    }

    /// Handles `POST /__amp_hmr/css` from `esperluette dev --live` to push an instant CSS swap
    /// with zero server restart or Swift recompilation.
    public func triggerCSSResponse() -> ServerResponse {
        notifyCSSUpdate()
        return AmpersandHTTP.asset(Array("ok".utf8), contentType: "text/plain", crossOriginIsolated: false)
    }

    /// Handles `GET /__amp_hmr` with an `AemiHTTP` `text/event-stream` response.
    public func streamResponse() -> ServerResponse {
        let id = nextID
        nextID += 1
        let (stream, continuation) = AsyncStream<String>.makeStream()
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeSubscriber(id) }
        }
        let currentBoot = bootID
        var fields = HTTPFields()
        _ = fields.setValue("text/event-stream; charset=utf-8", for: .contentType)
        _ = fields.setValue("no-cache", for: .cacheControl)
        _ = fields.setValue("same-origin", for: .crossOriginResourcePolicy)

        let body = ResponseStream { writer in
            try await writer.write(Array("retry: 250\nevent: hello\ndata: \(currentBoot)\n\n".utf8))
            for await event in stream {
                try await writer.write(Array(event.utf8))
            }
        }
        return ServerResponse(HTTPResponse(status: .ok, headerFields: fields), stream: body)
    }

    private func broadcast(_ frame: String) {
        for cont in subscribers.values {
            cont.yield(frame)
        }
    }

    private func removeSubscriber(_ id: Int) {
        subscribers.removeValue(forKey: id)
    }
}
