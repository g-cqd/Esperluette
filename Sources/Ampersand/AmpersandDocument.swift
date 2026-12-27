public import AmpersandCore
public import EsperluetteCore
public import EsperluetteHTML
public import HTTPCore
public import HTTPServer

/// Zero-raw-HTML SSR document renderer for `Ampersand` apps.
///
/// Renders a 100% typed `EsperluetteHTML` + `Ampersand` view tree using a precompiled
/// ``AmpersandThemeBundle``, automatically collects every live binding and signal dependency into
/// ``LiveIR``, and emits pre-encoded UTF-8 ``Rendered/shellBytes`` ready for zero-copy
/// ``AmpersandStream/streamDocument(shellBytes:slots:headers:)`` or ``response(shellBytes:headers:)``.
public enum AmpersandDocument {
    /// The output of a single `AmpersandDocument.render` pass.
    public struct Rendered: Sendable {
        /// Pre-encoded UTF-8 bytes of the HTML5 document up to (but excluding) `</body></html>`.
        public let shellBytes: [UInt8]
        /// Complete HTML5 document bytes including `</body></html>` for zero-copy cached responses.
        public let fullHTMLBytes: [UInt8]
        /// String view of ``shellBytes`` for callers that inspect or compose HTML as text.
        public var shellBeforeBodyClose: String { String(decoding: shellBytes, as: UTF8.self) }
        /// Live client IR collected automatically from every live view in `body`.
        public var ir: LiveIR

        /// Returns a zero-copy `AemiHTTP` `ServerResponse` using prebuilt headers.
        public func response(headers: HTTPFields) -> ServerResponse {
            ServerResponse(HTTPResponse(status: .ok, headerFields: headers), body: fullHTMLBytes)
        }
    }

    private static let bodyCloseBytes = Array("</body></html>".utf8)
    public static let defaultRoute = RouteContext(
        siteHost: "127.0.0.1",
        siteBaseURL: "http://127.0.0.1",
        path: "/",
        locale: .english
    )

    /// Renders a typed `EsperluetteHTML` + `Ampersand` view tree with a mutable ``NormalizedEntityGraph``.
    ///
    /// Pass `inlineCSS: true` (together with `AmpersandStream.strictCSP(styleHashes: [theme.cspStyleHash])`)
    /// to inline compacted CSS directly in `<head>` with zero extra network round-trip and zero `unsafe-inline`.
    // swiftlint:disable:next function_parameter_count
    public static func render(
        title: String,
        lang: String = "en",
        theme: AmpersandThemeBundle,
        cssPath: String = "",
        inlineCSS: Bool = false,
        modulePath: String,
        entityGraph: NormalizedEntityGraph,
        hotReload: Bool = false,
        collectIR: Bool = true,
        route: RouteContext = defaultRoute,
        @HTMLFlowBuilder body: () -> [HTMLTreeEntry]
    ) -> Rendered {
        render(
            title: title,
            lang: lang,
            theme: theme,
            cssPath: cssPath,
            inlineCSS: inlineCSS,
            modulePath: modulePath,
            frozenGraph: entityGraph.freeze(),
            hotReload: hotReload,
            collectIR: collectIR,
            route: route,
            body: body
        )
    }

    private static func renderBodySession(
        theme: AmpersandThemeBundle,
        route: RouteContext,
        collectIR: Bool,
        entries: [HTMLTreeEntry]
    ) -> RenderSession {
        var env = EnvironmentValues()
        env[CollectLiveIREnvironmentKey.self] = collectIR
        let scope = RenderScope(environment: env, route: route, mode: .release)
        var session = RenderSession(cssClassMap: theme.classMap)
        session.renderEntries(entries, scope: scope)
        return session
    }

    /// Zero-rescan fast path accepting a pre-encoded ``FrozenEntityGraph`` (O(1) memcpy per request).
    // swiftlint:disable:next function_parameter_count
    public static func render(
        title: String,
        lang: String = "en",
        theme: AmpersandThemeBundle,
        cssPath: String = "",
        inlineCSS: Bool = false,
        modulePath: String,
        frozenGraph: FrozenEntityGraph,
        hotReload: Bool = false,
        collectIR: Bool = true,
        route: RouteContext = defaultRoute,
        @HTMLFlowBuilder body: () -> [HTMLTreeEntry]
    ) -> Rendered {
        let session = renderBodySession(theme: theme, route: route, collectIR: collectIR, entries: body())
        let ir = collectIR ? session.preferences.value(for: LiveIRPreferenceKey.self) : LiveIR()

        let extraStyle = inlineCSS ? theme.inlineStyleTagBytes.count : cssPath.utf8.count + 40
        var doc = HTMLWriter(capacity: session.html.bytes.count + frozenGraph.scriptTagBytes.count + extraStyle + 256)
        doc.appendRaw("<!doctype html><html lang=\"")
        doc.appendEscapedAttribute(lang)
        doc.appendRaw(
            "\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>"
        )
        doc.appendEscapedText(title)
        doc.appendRaw("</title>")
        var bytes = doc.bytes
        if inlineCSS {
            bytes.append(contentsOf: theme.inlineStyleTagBytes)
        } else {
            bytes.append(contentsOf: "<link rel=\"stylesheet\" href=\"".utf8)
            bytes.append(contentsOf: cssPath.utf8)
            bytes.append(contentsOf: "\">".utf8)
        }
        bytes.append(contentsOf: "</head><body>".utf8)
        bytes.append(contentsOf: session.html.bytes)
        bytes.append(contentsOf: frozenGraph.scriptTagBytes)
        if !modulePath.isEmpty {
            bytes.append(contentsOf: "<script type=\"module\" src=\"".utf8)
            bytes.append(contentsOf: modulePath.utf8)
            bytes.append(contentsOf: "\"></script>".utf8)
        }
        if hotReload {
            bytes.append(contentsOf: AmpersandHotReload.inlineScriptTagBytes)
        }

        var full = bytes
        full.append(contentsOf: bodyCloseBytes)
        return Rendered(shellBytes: bytes, fullHTMLBytes: full, ir: ir)
    }

    /// Renders only the inner HTML fragment bytes of a typed `EsperluetteHTML` + `Ampersand` view
    /// tree using `theme`'s compacted class map (ideal for soft navigation `/__fragment` endpoints
    /// and ``AmpersandShell/renderBytes(holes:rawHoles:entityGraph:frozenGraph:)`` route outlets).
    public static func renderFragment(
        theme: AmpersandThemeBundle,
        route: RouteContext = defaultRoute,
        @HTMLFlowBuilder body: () -> [HTMLTreeEntry]
    ) -> [UInt8] {
        renderBodySession(theme: theme, route: route, collectIR: false, entries: body()).html.bytes
    }

    /// Fast-path contiguous HTML response (no streaming chunk overhead) using prebuilt headers.
    public static func response(shellBytes: [UInt8], headers: HTTPFields) -> ServerResponse {
        var full = shellBytes
        full.append(contentsOf: bodyCloseBytes)
        return ServerResponse(HTTPResponse(status: .ok, headerFields: headers), body: full)
    }
}

/// Versioned SSR response cache: re-renders typed `EsperluetteHTML` only when the backing store's
/// mutation `version` advances, serving pre-encoded UTF-8 bytes at wire speed (~89k req/s) on reads.
public actor AmpersandPageCache {
    private var version: UInt64 = 0
    private var cached: AmpersandDocument.Rendered?

    public init() {}

    /// Returns the cached ``AmpersandDocument/Rendered`` when `version` matches, otherwise renders
    /// once via `render` and caches the result.
    public func get(
        version: UInt64,
        render: () throws -> AmpersandDocument.Rendered
    ) rethrows -> AmpersandDocument.Rendered {
        if let cached, self.version == version {
            return cached
        }
        let next = try render()
        self.version = version
        self.cached = next
        return next
    }
}
