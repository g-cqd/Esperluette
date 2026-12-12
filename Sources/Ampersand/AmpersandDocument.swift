public import EsperluetteCore
public import EsperluetteHTML
public import HTTPCore
public import HTTPServer

/// Zero-raw-HTML SSR document renderer for `Ampersand` apps.
///
/// Renders a 100% typed `EsperluetteHTML` + `Ampersand` view tree using a precompiled
/// ``AmpersandThemeBundle`` (guaranteeing class-map coherence in O(1) per request), automatically
/// collects every live binding and signal dependency into ``ReactiveIRModule``, and emits raw UTF-8
/// ``Rendered/shellBytes`` ready for zero-copy ``ReactiveStreamingSSR/streamDocument(shellBytes:slots:headers:)``
/// or ``response(shellBytes:headers:)``.
public enum AmpersandDocument {
    /// The output of a single ``AmpersandDocument/render(title:lang:theme:cssPath:modulePath:entityGraph:hotReload:route:body:)`` pass.
    public struct Rendered: Sendable {
        /// Pre-encoded UTF-8 bytes of the HTML5 document up to (but excluding) `</body></html>`.
        public let shellBytes: [UInt8]
        /// String view of ``shellBytes`` for callers that inspect or compose HTML as text.
        public var shellBeforeBodyClose: String { String(decoding: shellBytes, as: UTF8.self) }
        /// Live client IR collected automatically from every live view in `body`.
        public let ir: LiveIR
    }

    private static let bodyCloseBytes = Array("</body></html>".utf8)
    public static let defaultRoute = RouteContext(
        siteHost: "127.0.0.1",
        siteBaseURL: "http://127.0.0.1",
        path: "/",
        locale: .english
    )

    /// Renders a typed `EsperluetteHTML` and `Ampersand` view tree into pre-encoded UTF-8 HTML5 bytes.
    ///
    /// - Parameters:
    ///   - title: Document `<title>` text (automatically HTML-escaped).
    ///   - lang: BCP 47 language code for `<html lang="...">` (defaults to `"en"`).
    ///   - theme: Precompiled ``AmpersandThemeBundle`` supplying compacted CSS class names.
    ///   - cssPath: Public URL path to the compiled stylesheet served by your HTTP server.
    ///   - modulePath: Public URL path to the compiled ES module (`type="module"`).
    ///   - entityGraph: Deduplicated ``NormalizedEntityGraph`` embedded as `<script type="application/json">`.
    ///   - hotReload: When `true` (dev mode only), appends ``AmpersandHotReload/clientScript`` for instant CSS HMR & auto-reload.
    ///   - route: Active `RouteContext` used while rendering links and route-aware views.
    ///   - body: Typed `EsperluetteHTML` flow content forming the document `<body>`.
    /// - Returns: Pre-encoded UTF-8 shell bytes before `</body></html>` and the collected ``ReactiveIRModule``.
    /// When `false`, skips `LiveIR` preference merging during hot per-request HTML renders (use `true` once at boot to compile JS).
    // swiftlint:disable:next function_parameter_count
    public static func render(
        title: String,
        lang: String = "en",
        theme: AmpersandThemeBundle,
        cssPath: String,
        modulePath: String,
        entityGraph: NormalizedEntityGraph,
        hotReload: Bool = false,
        collectIR: Bool = true,
        route: RouteContext = defaultRoute,
        @HTMLFlowBuilder body: () -> [HTMLTreeEntry]
    ) -> Rendered {
        var env = EnvironmentValues()
        env[CollectLiveIREnvironmentKey.self] = collectIR
        let scope = RenderScope(environment: env, route: route, mode: .release)
        var session = RenderSession(cssClassMap: theme.classMap)
        for entry in body() {
            entry.render(into: &session, scope: scope)
        }
        let ir = collectIR ? session.preferences.value(for: LiveIRPreferenceKey.self) : LiveIR()

        var doc = HTMLWriter(capacity: session.html.bytes.count + 768)
        doc.appendRaw("<!doctype html><html lang=\"")
        doc.appendEscapedAttribute(lang)
        doc.appendRaw(
            "\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>"
        )
        doc.appendEscapedText(title)
        doc.appendRaw("</title><link rel=\"stylesheet\" href=\"")
        doc.appendEscapedAttribute(cssPath)
        doc.appendRaw("\"></head><body>")
        var bytes = doc.bytes
        bytes.append(contentsOf: session.html.bytes)
        entityGraph.appendScriptTagBytes(to: &bytes)
        bytes.append(contentsOf: "<script type=\"module\" src=\"".utf8)
        bytes.append(contentsOf: modulePath.utf8)
        bytes.append(contentsOf: "\"></script>".utf8)
        if hotReload {
            bytes.append(contentsOf: AmpersandHotReload.inlineScriptTagBytes)
        }

        return Rendered(shellBytes: bytes, ir: ir)
    }

    /// Fast-path contiguous HTML response (no streaming chunk overhead) using prebuilt headers.
    public static func response(shellBytes: [UInt8], headers: HTTPFields) -> ServerResponse {
        var full = shellBytes
        full.append(contentsOf: bodyCloseBytes)
        return ServerResponse(HTTPResponse(status: .ok, headerFields: headers), body: full)
    }
}
