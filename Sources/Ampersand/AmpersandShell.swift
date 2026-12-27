public import AmpersandCore
public import EsperluetteCore
public import EsperluetteHTML
public import HTTPCore
public import HTTPServer

/// Placeholder marker placed inside an ``AmpersandShell/compile(title:lang:theme:cssPath:inlineCSS:modulePath:hotReload:route:body:)``
/// typed view tree where per-request dynamic values (for example `userName`, `balance`, `plan`)
/// are spliced at wire speed with automatic HTML5 escaping and zero per-request view-tree allocation.
public struct ShellHole: HTMLPrimitive, HTMLInteractiveSafeView {
    public typealias Body = Never

    public let name: String

    public init(_ name: String) {
        self.name = name
    }

    public func renderHTML(into session: inout RenderSession, scope _: RenderScope) {
        session.html.appendRaw(AmpersandShell.sentinel(for: name))
    }
}

/// Interactive-safe ``ShellHole`` helper usable inside any phrasing or interactive element
/// (`strong`, `span`, `button`, `a`, `h1`, `p`).
public func shellHole(_ name: String) -> HTMLInteractiveSafe {
    HTMLInteractiveSafe([.view(AnyView(ShellHole(name)))])
}

/// Pre-compiled typed HTML5 shell for **un-cached, personalized per-user SSR** (`> 50,000 req/s`).
///
/// Renders your 100% typed `EsperluetteHTML` + `Ampersand` view tree **once at server startup**,
/// splitting the output into immutable static UTF-8 byte slices around every ``ShellHole`` and the
/// `__es_state` JSON data island. Each personalized HTTP request allocates one contiguous `[UInt8]`
/// buffer, copies the static slices, and HTML-escapes the dynamic per-user holes directly into bytes.
public struct AmpersandShell: Sendable {
    private static let sentinelPrefix = "\u{1E}AMP_HOLE:"
    private static let sentinelSuffix = "\u{1F}"
    private static let stateHoleName = "__AMP_STATE__"
    private static let bodyCloseBytes = Array("</body></html>".utf8)

    private let segments: [[UInt8]]
    private let holeNames: [String]
    private let estimatedCapacity: Int
    /// Collected ``LiveIR`` from the startup compilation pass (pass directly to ``AmpersandCompiler``).
    public let ir: LiveIR

    static func sentinel(for name: String) -> String {
        "\(sentinelPrefix)\(name)\(sentinelSuffix)"
    }

    /// Compiles a typed `EsperluetteHTML` + `Ampersand` page tree once into a reusable byte-splicing shell.
    // swiftlint:disable:next function_parameter_count
    public static func compile(
        title: String,
        lang: String = "en",
        theme: AmpersandThemeBundle,
        cssPath: String = "",
        inlineCSS: Bool = false,
        modulePath: String = "",
        hotReload: Bool = false,
        route: RouteContext = AmpersandDocument.defaultRoute,
        @HTMLFlowBuilder body: () -> [HTMLTreeEntry]
    ) -> Self {
        let rendered = AmpersandDocument.render(
            title: title,
            lang: lang,
            theme: theme,
            cssPath: cssPath,
            inlineCSS: inlineCSS,
            modulePath: modulePath,
            frozenGraph: FrozenEntityGraph(scriptTagBytes: Array(sentinel(for: stateHoleName).utf8)),
            hotReload: hotReload,
            collectIR: true,
            route: route,
            body: body
        )
        let fullBytes = rendered.fullHTMLBytes
        let prefixBytes = Array(sentinelPrefix.utf8)
        let suffixByte: UInt8 = 0x1F
        var segs: [[UInt8]] = []
        var names: [String] = []
        var cursor = 0
        var i = 0

        while i + prefixBytes.count <= fullBytes.count {
            if fullBytes[i] == prefixBytes[0]
                && fullBytes[i ..< (i + prefixBytes.count)].elementsEqual(prefixBytes)
            {
                let nameStart = i + prefixBytes.count
                if let endIdx = fullBytes[nameStart...].firstIndex(of: suffixByte) {
                    segs.append(Array(fullBytes[cursor ..< i]))
                    names.append(String(decoding: fullBytes[nameStart ..< endIdx], as: UTF8.self))
                    cursor = endIdx + 1
                    i = cursor
                    continue
                }
            }
            i += 1
        }
        segs.append(Array(fullBytes[cursor...]))
        return Self(
            segments: segs,
            holeNames: names,
            estimatedCapacity: fullBytes.count + 512,
            ir: rendered.ir
        )
    }

    /// Splices HTML-escaped per-user `holes`, trusted pre-rendered `rawHoles` (such as route outlet
    /// HTML fragments rendered by ``AmpersandDocument/renderFragment(theme:route:body:)``), and a
    /// per-user `entityGraph` directly into UTF-8 bytes with zero view-tree allocation for the shell.
    public func renderBytes(
        holes: [String: String],
        rawHoles: [String: [UInt8]] = [:],
        entityGraph: NormalizedEntityGraph? = nil,
        frozenGraph: FrozenEntityGraph? = nil
    ) -> [UInt8] {
        var out: [UInt8] = []
        let extraBytes = rawHoles.values.reduce(0) { $0 + $1.count }
        out.reserveCapacity(estimatedCapacity + extraBytes)
        for idx in holeNames.indices {
            out.append(contentsOf: segments[idx])
            let name = holeNames[idx]
            if name == Self.stateHoleName {
                if let frozenGraph {
                    out.append(contentsOf: frozenGraph.scriptTagBytes)
                } else if let entityGraph {
                    entityGraph.appendScriptTagBytes(to: &out)
                } else {
                    out.append(contentsOf: FrozenEntityGraph.empty.scriptTagBytes)
                }
            } else if let rawBytes = rawHoles[name] {
                out.append(contentsOf: rawBytes)
            } else if let raw = holes[name] {
                Self.appendEscapedHTML(raw, to: &out)
            }
        }
        if let tail = segments.last {
            out.append(contentsOf: tail)
        }
        return out
    }

    /// Returns a complete, personalized `AemiHTTP` `ServerResponse` with zero AST/Session overhead.
    public func response(
        holes: [String: String],
        rawHoles: [String: [UInt8]] = [:],
        entityGraph: NormalizedEntityGraph? = nil,
        frozenGraph: FrozenEntityGraph? = nil,
        headers: HTTPFields
    ) -> ServerResponse {
        ServerResponse(
            HTTPResponse(status: .ok, headerFields: headers),
            body: renderBytes(
                holes: holes,
                rawHoles: rawHoles,
                entityGraph: entityGraph,
                frozenGraph: frozenGraph
            )
        )
    }

    private static func appendEscapedHTML(_ value: String, to out: inout [UInt8]) {
        for b in value.utf8 {
            switch b {
                case 38: out.append(contentsOf: "&amp;".utf8)
                case 60: out.append(contentsOf: "&lt;".utf8)
                case 62: out.append(contentsOf: "&gt;".utf8)
                case 34: out.append(contentsOf: "&quot;".utf8)
                case 39: out.append(contentsOf: "&#39;".utf8)
                default: out.append(b)
            }
        }
    }
}
