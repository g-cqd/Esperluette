public import EsperluetteCore
public import EsperluetteHTML

/// Zero-raw-HTML streaming SSR document renderer for `Ampersand` apps.
///
/// Renders a 100% typed `EsperluetteHTML` + `Ampersand` view tree using a precompiled
/// ``AmpersandThemeBundle`` (guaranteeing class-map coherence in O(1) per request), automatically
/// extracts the upward-bubbling ``ReactiveIRModule``, and emits the complete HTML5 document prefix
/// (including `<head>`, immutable stylesheet link, `<script type="application/json">`, and `<script type="module">`)
/// ready for ``ReactiveStreamingSSR/streamDocument(shellBeforeBodyClose:slots:cspHeader:crossOriginIsolated:)``.
public enum AmpersandDocument {
    public struct Rendered: Sendable {
        public let shellBeforeBodyClose: String
        public let ir: ReactiveIRModule
    }

    // swiftlint:disable:next function_parameter_count
    public static func render(
        title: String,
        lang: String = "en",
        theme: AmpersandThemeBundle,
        cssPath: String,
        modulePath: String,
        entityGraph: NormalizedEntityGraph,
        route: RouteContext = RouteContext(
            siteHost: "127.0.0.1",
            siteBaseURL: "http://127.0.0.1",
            path: "/",
            locale: .english
        ),
        @HTMLFlowBuilder body: () -> [HTMLTreeEntry]
    ) -> Rendered {
        let scope = RenderScope(route: route, mode: .release)
        var session = RenderSession(cssClassMap: theme.classMap)
        for entry in body() {
            entry.render(into: &session, scope: scope)
        }
        let ir = session.preferences.value(for: ReactiveIRPreferenceKey.self)

        var doc = HTMLWriter(capacity: session.html.bytes.count + entityGraph.serializedJSON().utf8.count + 512)
        doc.appendRaw("<!doctype html><html lang=\"")
        doc.appendEscapedAttribute(lang)
        doc.appendRaw(
            "\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>"
        )
        doc.appendEscapedText(title)
        doc.appendRaw("</title><link rel=\"stylesheet\" href=\"")
        doc.appendEscapedAttribute(cssPath)
        doc.appendRaw("\"></head><body>")
        doc.appendRaw(session.html.string)
        doc.appendRaw(entityGraph.scriptTagHTML())
        doc.appendRaw("<script type=\"module\" src=\"")
        doc.appendEscapedAttribute(modulePath)
        doc.appendRaw("\"></script>")

        return Rendered(shellBeforeBodyClose: doc.string, ir: ir)
    }
}
