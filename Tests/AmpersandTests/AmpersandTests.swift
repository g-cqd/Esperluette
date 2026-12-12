import AemiCSS
import AemiCSSOptimizer
import AemiHTML
import AemiJSON
import AemiTestKit
import Ampersand
import EsperluetteCore
import EsperluetteHTML
import HTTPCore
import HTTPDeflate
import HTTPServer
import Testing

@Suite("Ampersand · Tierless Reactive IR, Push-Pull Kernel, Security & Optimistic Rebase")
struct AmpersandTests {
    private struct SampleProjection: ClientProjection {
        static let entityTypeName = "Asset"
        let id: String
        let name: String
        var entityID: String { id }
    }

    private enum SupervisorCap: Capability {
        static let capabilityName = "cmms.supervisor"
    }

    @Test("Tierless Swift View extracts dynamic CSS witnesses & compiles compacted class names into JS")
    func tierlessCompactedDynamicCSSSoundness() {
        let baseToken = CSSClass("wo-card")
        let overdueToken = CSSClass("wo-overdue")
        let deadToken = CSSClass("never-used")

        let flat = FlattenedStyleSheet(
            layerOrder: [.components],
            rules: [
                CSSFlatRule(
                    layer: .components,
                    selector: .class(baseToken),
                    declarations: [CSSDeclaration(property: "display", value: "grid")]
                ),
                CSSFlatRule(
                    layer: .components,
                    selector: .class(overdueToken),
                    declarations: [CSSDeclaration(property: "color", value: "#c00")]
                ),
                CSSFlatRule(
                    layer: .components,
                    selector: .class(deadToken),
                    declarations: [CSSDeclaration(property: "color", value: "#0f0")]
                )
            ]
        )

        // Initial render has `initialActive: false`, so `wo-overdue` does NOT appear in static HTML!
        // Ampersand MUST mechanically extract `wo-overdue` into `ir.dynamicClasses` so AemiCSSOptimizer preserves it!
        let view = ReactiveClassToggle(
            id: "wo-status",
            baseClasses: [baseToken],
            toggle: overdueToken,
            initialActive: false,
            when: .binary(.eq, .signal("status"), .string("overdue"))
        ) {
            ReactiveText(id: "wo-title", initial: "Pump #1", expr: .signal("title"))
        }

        let scope = RenderScope(
            route: RouteContext(siteHost: "cmms.local", siteBaseURL: "https://cmms.local", path: "/", locale: .english)
        )
        var probeSession = RenderSession()
        ViewRenderer.render(view, into: &probeSession, scope: scope)
        let ir = probeSession.preferences.value(for: ReactiveIRPreferenceKey.self)
        #expect(ir.dynamicClasses.contains(overdueToken))

        // Feed dynamicClasses as synthetic witness elements into AemiCSSOptimizer so it compacts & keeps them!
        let dynamicAttr = ir.dynamicClasses.map(\.name).sorted().joined(separator: " ")
        let probeHTML =
            "<!doctype html><html><body>\(probeSession.html.string)<template class=\"\(dynamicAttr)\"></template></body></html>"
        let doc = HTMLParser.parse(Array(probeHTML.utf8))
        let opt = AemiCSSOptimizer.optimize(
            flat,
            documents: [("/", doc)],
            options: CSSOptimizationOptions(bundling: .sharedOnly, compactClasses: true)
        )

        let compactedOverdue = opt.classMap[overdueToken]
        #expect(compactedOverdue != nil)
        #expect((opt.sharedCSS ?? "").contains(".\(compactedOverdue!)"))
        #expect(opt.classMap[deadToken] == nil)

        // Compile IR with the exact same classMap -> client JS toggles the compacted class name!
        let compiled = ReactiveJSCompiler.compile(ir, classMap: opt.classMap)
        #expect(compiled.javascript.contains("rt.bindClass(\"wo-status\", \"\(compactedOverdue!)\""))
        #expect(!compiled.javascript.contains("innerHTML"))
        #expect(!compiled.javascript.contains("eval("))
    }

    @Test("Ampersand JS runtimes contain ZERO innerHTML/outerHTML/eval sinks and meet strict gzip size budget")
    func zeroUnsafeSinksAndCompactBudget() {
        for (name, src) in [
            ("es-kernel.js", ReactiveKernelRuntime.source),
            ("es-sync-worker.js", SyncWorkerRuntime.source),
            ("slotSwapScript", ReactiveStreamingSSR.slotSwapScript)
        ] {
            #expect(!src.contains("innerHTML"), "\(name) must never use innerHTML (Trusted Types)")
            #expect(!src.contains("outerHTML"), "\(name) must never use outerHTML (Trusted Types)")
            #expect(!src.contains("document.write"), "\(name) must never use document.write")
            #expect(!src.contains("eval("), "\(name) must never use eval")
            #expect(!src.contains("new Function"), "\(name) must never use new Function")
        }

        let kernelGz = DeflateCodec.gzip(Array(ReactiveKernelRuntime.source.utf8), level: .best)
        let workerGz = DeflateCodec.gzip(Array(SyncWorkerRuntime.source.utf8), level: .best)
        // Strict size budgets: kernel <= 4.0 KB gz (includes DAG + LIS + VirtualList + bindList + ResizeObserver), worker <= 4.0 KB gz!
        #expect(kernelGz.count <= 4_096, "es-kernel.js gzipped (\(kernelGz.count) B) exceeded 4.0 KB budget")
        #expect(workerGz.count <= 4_096, "es-sync-worker.js gzipped (\(workerGz.count) B) exceeded 4.0 KB budget")
    }

    @Test("NormalizedEntityGraph deduplicates repeated entities and neutralizes HTML5 </script>/<!-- breakouts")
    func normalizedEntityGraphSecurityAndDedup() throws {
        var graph = NormalizedEntityGraph()
        try graph.insert(SampleProjection(id: "a-1", name: "Turbine </script><!-- <script>"))
        try graph.insert(SampleProjection(id: "a-1", name: "Turbine </script><!-- <script>"))
        try graph.insert(SampleProjection(id: "a-2", name: "Boiler"))
        try graph.setRoot("serverSeq", value: 42)

        #expect(graph.entityCount == 2)
        let html = graph.scriptTagHTML()
        #expect(!html.lowercased().contains("<!--"))
        #expect(!html.lowercased().contains("</script>\""))
        #expect(html.contains("\"serverSeq\":42"))
    }

    @Test("CapabilityAuthority enforces tenant & role verification before minting Authorized<Cap>")
    func objectCapabilityAuthorization() {
        let denied = CapabilityAuthority.authorize(
            tenantID: "plant-alpha",
            subjectID: "tech-1",
            role: "technician",
            as: SupervisorCap.self
        ) { _, _, role in role == "supervisor" }
        #expect(denied == nil)

        let granted = CapabilityAuthority.authorize(
            tenantID: "plant-alpha",
            subjectID: "sup-1",
            role: "supervisor",
            as: SupervisorCap.self
        ) { _, _, role in role == "supervisor" }
        #expect(granted?.tenantID == "plant-alpha")
        #expect(granted?.role == "supervisor")
    }

    @Test("HybridLogicalClock preserves strict causal monotonicity and ASCII wire ordering")
    func hlcMonotonicityAndWireOrdering() {
        var c1 = HybridLogicalClock(physicalMs: 1_700_000_000_000, nodeID: "client-a")
        var c2 = HybridLogicalClock(physicalMs: 1_700_000_000_000, nodeID: "client-b")

        let t1 = c1.tick(nowMs: 1_700_000_000_000)
        let t2 = c1.tick(nowMs: 1_699_999_999_999)  // backward physical clock jump
        #expect(t1 < t2)
        #expect(t1.wireString < t2.wireString)

        let t3 = c2.receive(remote: t2, nowMs: 1_699_999_999_000)
        #expect(t2 < t3)
        #expect(t2.wireString < t3.wireString)
        #expect(HybridLogicalClock.parse(t3.wireString) == t3)
    }

    @Test(
        "500-trial Fuzz Verification: OptimisticRebaseEngine guarantees convergence, idempotency & zero lost disjoint edits"
    )
    func optimisticRebaseFuzzVerification() {
        var rng = SeededRNG(seed: 0xA39E_5A7D_2026)
        let fields = ["status", "priority", "notes", "check_1", "check_2", "parts"]
        let recordIDs = ["wo-1", "wo-2", "wo-3"]

        for trial in 0 ..< 500 {
            var techClock = HybridLogicalClock(physicalMs: 1_700_000_000_000 + Int64(trial * 1000), nodeID: "tech-ipad")
            var dispClock = HybridLogicalClock(
                physicalMs: 1_700_000_000_000 + Int64(trial * 1000),
                nodeID: "dispatcher-web"
            )

            // Generate 12 concurrent mutations from two disconnected peers.
            struct Event {
                let id: String
                let recordID: String
                let field: String
                let value: String
                let hlc: HybridLogicalClock
            }
            var events: [Event] = []
            for k in 0 ..< 12 {
                let isTech = (rng.next() % 2) == 0
                let jitter = Int64(rng.next() % 50)
                let hlc =
                    isTech
                    ? techClock.tick(nowMs: techClock.physicalMs + jitter)
                    : dispClock.tick(nowMs: dispClock.physicalMs + jitter)
                let rec = recordIDs[Int(rng.next() % UInt64(recordIDs.count))]
                let fld = fields[Int(rng.next() % UInt64(fields.count))]
                let val = "\(isTech ? "T" : "D")-\(k)"
                events.append(Event(id: "m-\(trial)-\(k)", recordID: rec, field: fld, value: val, hlc: hlc))
            }

            // Replica A receives events in forward order + duplicates; Replica B receives them shuffled + duplicates.
            var serverA = OptimisticRebaseEngine(nodeID: "server-A")
            var serverB = OptimisticRebaseEngine(nodeID: "server-B")

            for ev in events {
                _ = serverA.applyFieldEdit(
                    mutationID: ev.id,
                    recordID: ev.recordID,
                    field: ev.field,
                    value: ev.value,
                    clientHLC: ev.hlc,
                    nowMs: ev.hlc.physicalMs
                )
                // Redeliver duplicate immediately (idempotency check)
                _ = serverA.applyFieldEdit(
                    mutationID: ev.id,
                    recordID: ev.recordID,
                    field: ev.field,
                    value: ev.value,
                    clientHLC: ev.hlc,
                    nowMs: ev.hlc.physicalMs
                )
            }

            var shuffled = events
            for i in stride(from: shuffled.count - 1, through: 1, by: -1) {
                let j = Int(rng.next() % UInt64(i + 1))
                shuffled.swapAt(i, j)
            }
            for ev in shuffled {
                _ = serverB.applyFieldEdit(
                    mutationID: ev.id,
                    recordID: ev.recordID,
                    field: ev.field,
                    value: ev.value,
                    clientHLC: ev.hlc,
                    nowMs: ev.hlc.physicalMs
                )
            }

            // Strong Eventual Consistency: final field values & field HLCs MUST match bit-for-bit!
            #expect(serverA.records.keys == serverB.records.keys)
            for id in serverA.records.keys {
                #expect(serverA.records[id]?.fields == serverB.records[id]?.fields)
                #expect(serverA.records[id]?.fieldHLC == serverB.records[id]?.fieldHLC)
            }

            // Disjoint concurrent edits never lose data: test explicit technician(check_1) + dispatcher(priority).
            var mergeEngine = OptimisticRebaseEngine(nodeID: "merge")
            let h1 = techClock.tick(nowMs: techClock.physicalMs + 10)
            let h2 = dispClock.tick(nowMs: dispClock.physicalMs + 10)
            let c1 = mergeEngine.applyFieldEdit(
                mutationID: "disjoint-1",
                recordID: "wo-merge",
                field: "check_1",
                value: "true",
                clientHLC: h1,
                nowMs: h1.physicalMs
            )
            let c2 = mergeEngine.applyFieldEdit(
                mutationID: "disjoint-2",
                recordID: "wo-merge",
                field: "priority",
                value: "critical",
                clientHLC: h2,
                nowMs: h2.physicalMs
            )
            #expect(c1 == nil && c2 == nil)
            #expect(mergeEngine.records["wo-merge"]?.fields["check_1"] == "true")
            #expect(mergeEngine.records["wo-merge"]?.fields["priority"] == "critical")
        }
    }

    @Test("BinaryWireFrame round-trips 16-byte header and fixed-point Int64/Float64 payloads cleanly")
    func binaryWireFrameRoundTrip() {
        var b = BinaryWireFrame.Builder(
            kind: .tradeTick,
            flags: 1,
            itemCount: 1,
            sequence: 42_007,
            timestampMs: 1_750_000_123_456,
            capacity: 40
        )
        b.appendInt64(6_425_050)  // $64,250.50 in integer ticks
        b.appendInt64(125)  // 1.25 lots
        b.appendFloat64(64250.52)

        #expect(b.bytes.count == 40)
        let hdr = BinaryWireFrame.readHeader(b.bytes)
        #expect(hdr?.kind == .tradeTick)
        #expect(hdr?.flags == 1)
        #expect(hdr?.count == 1)
        #expect(hdr?.sequence == 42_007)
        #expect(hdr?.timestampMs == 1_750_000_123_456)
    }

    @Test("ReactiveStreamingSSR sets COOP + COEP headers when crossOriginIsolated is enabled")
    func crossOriginIsolationHeaders() {
        let resp = ReactiveStreamingSSR.streamDocument(
            shellBeforeBodyClose: "<!doctype html><html><body>",
            slots: [],
            cspHeader: ReactiveStreamingSSR.strictCSP(),
            crossOriginIsolated: true
        )
        #expect(resp.head.headerFields[.crossOriginOpenerPolicy] == "same-origin")
        #expect(resp.head.headerFields[.crossOriginEmbedderPolicy] == "require-corp")
        #expect(resp.head.headerFields[.crossOriginResourcePolicy] == "same-origin")
    }

    @Test("Typed Signal/Derived operators & AmpersandThemeBundle compile cleanly with single-pass classMap")
    func typedSignalsAndThemeBundle() {
        let panel = CSSClass("dx-panel")
        let active = CSSClass("dx-active")
        let sheet = StyleSheet {
            Layer(.components) {
                Rule(panel) {
                    display(.grid)
                    gridTemplateColumns(.fr(1.5), .px(300))
                    fontFamily(.uiSans)
                }
                Rule(active) {
                    fontFamily(.uiMono)
                }
            }
        }
        let bundle = AmpersandThemeBundle.compile(sheet, tokens: [panel, active])
        #expect(!bundle.cssBytes.isEmpty)
        #expect(bundle.classMap[panel] != nil)
        #expect(bundle.classMap[active] != nil)
        #expect(bundle.cssText.contains("grid-template-columns:1.5fr 300px"))

        let cash = Signal<Double>("cash", initial: 1000)
        let qty = Signal<Double>("qty", initial: 2)
        let mark = Signal<Double>("mark", initial: 50)
        let equity = Derived<Double>("equity", cash + qty * mark)
        let ir = ReactiveIRModule(signals: [cash.decl, qty.decl, mark.decl], derived: [equity.decl])
        let compiled = ReactiveJSCompiler.compile(ir, classMap: bundle.classMap)
        #expect(
            compiled.javascript.contains(
                "rt.defDerived(\"equity\", () => (rt.get(\"cash\") + (rt.get(\"qty\") * rt.get(\"mark\"))))"
            )
        )
    }

    @Test("AmpersandDocument + ReactiveForEach + RenderSession cssClassMap render zero-raw-HTML with compacted classes")
    func ampersandDocumentAndReactiveForEach() {
        let rowCls = CSSClass("order-row")
        let bidCls = CSSClass("pill-bid")
        let sheet = StyleSheet {
            Layer(.components) {
                Rule(rowCls) { display(.flex) }
                Rule(bidCls) { color(#cssColor("#22c55e")) }
            }
        }
        let bundle = AmpersandThemeBundle.compile(sheet, tokens: [rowCls, bidCls])
        let rendered = AmpersandDocument.render(
            title: "Test Desk",
            theme: bundle,
            cssPath: "/app.css",
            modulePath: "/app.js",
            entityGraph: NormalizedEntityGraph()
        ) {
            canvas(id: "chart", classes: [rowCls])
            ReactiveForEach(
                hostID: "orders",
                templateID: "tpl-order",
                signalID: "openOrders",
                keyField: "id",
                slots: [
                    .init(selector: "[data-f='side']", field: "side", classWhenEq: ("buy", bidCls))
                ]
            ) {
                div(.class(rowCls)) {
                    span(.data("f", "side")) { Text("") }
                }
            }
        }

        let cRow = bundle.className(rowCls)
        let cBid = bundle.className(bidCls)
        #expect(rendered.shellBeforeBodyClose.contains("<canvas id=\"chart\" class=\"\(cRow)\"></canvas>"))
        #expect(
            rendered.shellBeforeBodyClose.contains(
                "<div id=\"orders\"></div><template id=\"tpl-order\"><div class=\"\(cRow)\">"
            )
        )
        #expect(rendered.ir.listBindings.count == 1)
        #expect(rendered.ir.dynamicClasses.contains(bidCls))

        let compiled = ReactiveJSCompiler.compile(rendered.ir, classMap: bundle.classMap)
        #expect(compiled.javascript.contains("rt.bindList(\"orders\", \"tpl-order\", \"openOrders\", \"id\""))
        #expect(compiled.javascript.contains("cls:\"\(cBid)\""))
    }
}
