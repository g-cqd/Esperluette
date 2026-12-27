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

        // Initial render has `initial: false`, so `wo-overdue` does NOT appear in static HTML.
        // Ampersand mechanically extracts `wo-overdue` into `ir.dynamicClasses` so AemiCSSOptimizer preserves it!
        let status = Signal("status", initial: "ok")
        let title = Signal("title", initial: "Pump #1")
        let isOverdue = Derived<Bool>("isOverdue", status ==~ "overdue")
        let view = LiveToggle(
            when: isOverdue,
            toggle: overdueToken,
            initial: false,
            id: "wo-status",
            classes: [baseToken]
        ) {
            LiveText(title, id: "wo-title")
        }

        let scope = RenderScope(
            route: RouteContext(siteHost: "cmms.local", siteBaseURL: "https://cmms.local", path: "/", locale: .english)
        )
        var probeSession = RenderSession()
        ViewRenderer.render(view, into: &probeSession, scope: scope)
        let ir = probeSession.preferences.value(for: LiveIRPreferenceKey.self)
        #expect(ir.dynamicClasses.contains(overdueToken))
        #expect(ir.signals.map(\.id).contains("status"))
        #expect(ir.signals.map(\.id).contains("title"))
        #expect(ir.derived.map(\.id).contains("isOverdue"))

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
        let compiled = AmpersandCompiler.compile(ir, classMap: opt.classMap)
        #expect(compiled.javascript.contains("rt.bindClass(\"wo-status\", \"\(compactedOverdue!)\""))
        #expect(!compiled.javascript.contains("innerHTML"))
        #expect(!compiled.javascript.contains("eval("))
    }

    @Test("Ampersand JS runtimes contain ZERO innerHTML/outerHTML/eval sinks and meet strict gzip size budget")
    func zeroUnsafeSinksAndCompactBudget() {
        for (name, src) in [
            ("es-kernel.js", AmpersandKernel.source),
            ("es-sync-worker.js", SyncWorkerRuntime.source),
            ("slotSwapScript", AmpersandStream.slotSwapScript),
            ("hotReloadScript", AmpersandHotReload.clientScript)
        ] {
            #expect(!src.contains("innerHTML"), "\(name) must never use innerHTML (Trusted Types)")
            #expect(!src.contains("outerHTML"), "\(name) must never use outerHTML (Trusted Types)")
            #expect(!src.contains("document.write"), "\(name) must never use document.write")
            #expect(!src.contains("eval("), "\(name) must never use eval")
            #expect(!src.contains("new Function"), "\(name) must never use new Function")
        }

        let wasmKernelSource = AmpersandKernel.source(for: [.wasm, .codeEditor])
        #expect(!wasmKernelSource.contains("innerHTML"), "es-wasm/es-editor must never use innerHTML")
        #expect(!wasmKernelSource.contains("outerHTML"), "es-wasm/es-editor must never use outerHTML")
        #expect(!wasmKernelSource.contains("eval("), "es-wasm/es-editor must never use eval")
        #expect(!wasmKernelSource.contains("new Function"), "es-wasm/es-editor must never use new Function")

        let standardGz = DeflateCodec.gzip(Array(AmpersandKernel.source(for: .standard).utf8), level: .best)
        let kernelGz = DeflateCodec.gzip(AmpersandKernel.bytes, level: .best)
        let workerGz = DeflateCodec.gzip(Array(SyncWorkerRuntime.source.utf8), level: .best)
        #expect(
            standardGz.count <= 6_656,
            "standard es-kernel.js gzipped (\(standardGz.count) B) exceeded 6.5 KB budget"
        )
        #expect(
            kernelGz.count <= 9_728,
            "full es-kernel.js gzipped (\(kernelGz.count) B) exceeded 9.5 KB budget"
        )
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

    @Test("AmpersandStream sets COOP + COEP + hotReload CSP headers cleanly")
    func crossOriginIsolationAndHotReloadHeaders() {
        let csp = AmpersandStream.strictCSP(hotReload: true)
        #expect(csp.contains(AmpersandHotReload.clientScriptCSPHash))
        let resp = AmpersandStream.streamDocument(
            shellBeforeBodyClose: "<!doctype html><html><body>",
            slots: [],
            cspHeader: csp,
            crossOriginIsolated: true
        )
        #expect(resp.head.headerFields[.crossOriginOpenerPolicy] == "same-origin")
        #expect(resp.head.headerFields[.crossOriginEmbedderPolicy] == "require-corp")
        #expect(resp.head.headerFields[.crossOriginResourcePolicy] == "same-origin")
    }

    @Test("Self-tracking Signal/Derived operators, string interpolation & AmpersandThemeBundle compile cleanly")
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
        let label = Derived<String>("label", "\(equity) USD")
        let compiled = AmpersandCompiler.compile(label.live.dependencyIR, classMap: bundle.classMap)
        #expect(
            compiled.javascript.contains(
                "rt.defDerived(\"equity\", () => (rt.get(\"cash\") + (rt.get(\"qty\") * rt.get(\"mark\"))))"
            )
        )
        #expect(
            compiled.javascript.contains(
                "rt.defDerived(\"label\", () => (String(rt.get(\"equity\")) + String(\" USD\")))"
            )
        )
    }

    private struct OrderRowItem: Sendable {
        let id: String
        let side: String
    }

    @Test("AmpersandDocument + LiveList + hotReload render zero-raw-HTML with auto-collected IR & compacted classes")
    func ampersandDocumentAndLiveList() {
        let rowCls = CSSClass("order-row")
        let bidCls = CSSClass("pill-bid")
        let btnCls = CSSClass("btn-cancel")
        let sheet = StyleSheet {
            Layer(.components) {
                Rule(rowCls) { display(.flex) }
                Rule(bidCls) { color(#cssColor("#22c55e")) }
                Rule(btnCls) { cursor(.pointer) }
            }
        }
        let bundle = AmpersandThemeBundle.compile(sheet, tokens: [rowCls, bidCls, btnCls])
        let count = Signal("count", initial: 3)
        let doubled = Derived<Int>("doubled", count * 2)

        let rendered = AmpersandDocument.render(
            title: "Test Desk",
            theme: bundle,
            cssPath: "/app.css",
            modulePath: "/app.js",
            entityGraph: NormalizedEntityGraph(),
            hotReload: true
        ) {
            canvas(id: "chart", classes: [rowCls])
            LiveText(doubled, initial: "6", tag: "strong")
            LiveList("openOrders", hostID: "orders", templateID: "tpl-order", key: "id", of: OrderRowItem.self) { row in
                div(classes: [rowCls]) {
                    row.pill("side", \.side, when: ["buy": bidCls])
                    row.actionButton("Cancel", action: "cancelOrder", id: "id", \.id, classes: [btnCls])
                }
            }
        }

        let cRow = bundle.className(rowCls)
        let cBid = bundle.className(bidCls)
        #expect(rendered.shellBeforeBodyClose.contains("<canvas id=\"chart\" class=\"\(cRow)\"></canvas>"))
        #expect(rendered.shellBeforeBodyClose.contains("<div id=\"orders\"></div><template id=\"tpl-order\">"))
        #expect(rendered.shellBeforeBodyClose.contains("/__amp_hmr"))
        #expect(rendered.ir.signals.map(\.id) == ["count"])
        #expect(rendered.ir.derived.map(\.id) == ["doubled"])
        #expect(rendered.ir.listBindings.count == 1)
        #expect(rendered.ir.handlers.map(\.handlerID) == ["cancelOrder"])
        #expect(rendered.ir.dynamicClasses.contains(bidCls))

        let compiled = AmpersandCompiler.compile(rendered.ir, classMap: bundle.classMap)
        #expect(compiled.javascript.contains("rt.bindListFast(\"orders\", \"tpl-order\", \"openOrders\", \"id\""))
        #expect(compiled.javascript.contains("classList.toggle(\"\(cBid)\""))
        #expect(compiled.javascript.contains("rt.on(\"click\", \"cancelOrder\""))
    }

    @Test(
        "FrozenEntityGraph, CSP-hashed inlineCSS, inlineSVG, LiveDialog/LivePopover & LiveVirtualList work end-to-end"
    )
    func overlaysInlineCSSAndVirtualList() {
        let box = CSSClass("ov-box")
        let rowCls = CSSClass("ov-row")
        let sheet = StyleSheet {
            Layer(.components) {
                Rule(box) { padding(12.px) }
                Rule(rowCls) { display(.flex) }
            }
        }
        let bundle = AmpersandThemeBundle.compile(sheet, tokens: [box, rowCls])
        #expect(bundle.cspStyleHash.hasPrefix("'sha256-"))
        #expect(AmpersandServer.Profile.behindProxy.httpLimits == .highThroughput)

        let frozen = NormalizedEntityGraph().freeze()
        let rendered = AmpersandDocument.render(
            title: "Overlay Test",
            theme: bundle,
            inlineCSS: true,
            modulePath: "/app.js",
            frozenGraph: frozen
        ) {
            button(classes: [box], .type("button"), .popoverTarget("menu-1")) {
                inlineSVG(paths: #"<circle cx="12" cy="12" r="10"/>"#)
                span("Menu")
            }
            LivePopover(id: "menu-1", classes: [box]) { p("Popover body") }
            LiveDialogTrigger("Open", action: .open("dlg-1"), classes: [box])
            LiveDialog(id: "dlg-1", classes: [box]) {
                p("Modal body")
                LiveDialogTrigger("Close", action: .close("dlg-1"))
            }
            LiveVirtualList("logs", viewportID: "vp-logs", rowHeight: 36, of: OrderRowItem.self) { row in
                div(classes: [rowCls]) { row.text("id", \.id) }
            }
        }

        let html = rendered.shellBeforeBodyClose
        #expect(html.contains("<style>"))
        #expect(!html.contains("<link rel=\"stylesheet\""))
        #expect(html.contains("<svg width=\"15\" height=\"15\""))
        #expect(html.contains("popover=\"auto\""))
        #expect(html.contains("<dialog id=\"dlg-1\" data-es-dialog=\"1\""))
        #expect(rendered.ir.virtualListBindings.count == 1)

        let compiled = AmpersandCompiler.compile(rendered.ir, classMap: bundle.classMap)
        #expect(
            compiled.javascript.contains(
                "rt.bindVirtualList(\"vp-logs\", \"vp-logs-spacer\", \"vp-logs-list\", \"tpl-logs\", \"logs\", 36"
            )
        )
    }

    @Test("AmpersandShell pre-compiles static slices, escapes dynamic holes, and LiveTable emits zero-custom-JS IR")
    func precompiledShellAndLiveTable() throws {
        let doneCls = CSSClass("tbl-done")
        let sheet = StyleSheet { Layer(.components) { Rule(doneCls) { color(#cssColor("#2ec27e")) } } }
        let bundle = AmpersandThemeBundle.compile(sheet, tokens: [doneCls])

        let shell = AmpersandShell.compile(
            title: "Personalized Desk",
            theme: bundle,
            inlineCSS: true,
            modulePath: "/app.js"
        ) {
            h1 {
                "Welcome "
                ShellHole("user")
            }
            LiveTable(
                id: "orders-tbl",
                signal: "orders",
                key: "id",
                of: OrderRowItem.self,
                searchFields: ["id", "side"],
                columns: [
                    .init("id", \.id, header: "ID", hideable: false),
                    .init("side", \.side, header: "Side", badgeStyles: ["buy": doneCls])
                ],
                facets: [
                    LiveTableFacet(field: "side", label: "Side", options: [("buy", "Buy"), ("sell", "Sell")])
                ]
            )
        }

        var g = NormalizedEntityGraph()
        try g.setRoot("uid", value: "u-42")
        let html = String(
            decoding: shell.renderBytes(holes: ["user": "<script>alert(1)</script>"], entityGraph: g),
            as: UTF8.self
        )
        #expect(html.contains("&lt;script&gt;alert(1)&lt;/script&gt;"))
        #expect(!html.contains("<script>alert(1)"))
        #expect(html.contains("\"uid\":\"u-42\""))
        #expect(shell.ir.tableBindings.count == 1)
        #expect(shell.ir.dynamicClasses.contains(doneCls))

        let compiled = AmpersandCompiler.compile(shell.ir, classMap: bundle.classMap)
        #expect(compiled.javascript.contains("rt.bindTable({id:\"orders-tbl\""))
        #expect(compiled.javascript.contains("classList.toggle(\"\(bundle.className(doneCls))\""))
    }

    @Test("Per-page tree-shaking bundles ONLY the kernel slices each page actually uses")
    func perPageTreeShakenKernelBundling() {
        let count = Signal("count", initial: 0)
        let doubled = Derived<Int>("doubled", count * 2)
        let bundle = AmpersandThemeBundle.compile(StyleSheet {}, tokens: [])

        // Page 1: Simple counter page (no lists, no virtual list, no table, no dialogs, no workers).
        let counterPage = AmpersandDocument.render(
            title: "Counter",
            theme: bundle,
            modulePath: "/counter.js",
            entityGraph: NormalizedEntityGraph()
        ) {
            LiveText(doubled, initial: "0")
        }
        let counterJS = AmpersandCompiler.compile(counterPage.ir, bundleKernel: true)
        #expect(!counterJS.javascript.contains("reconcileKeyed"))
        #expect(!counterJS.javascript.contains("mountVirtualList"))
        #expect(!counterJS.javascript.contains("mountTable"))
        #expect(!counterJS.javascript.contains("createTrustedWorker"))
        #expect(!counterJS.javascript.contains("data-es-open-dialog"))
        #expect(!counterJS.javascript.contains("import { createRuntime }"))
        let counterGz = DeflateCodec.gzip(Array(counterJS.javascript.utf8), level: .best)
        #expect(counterGz.count <= 1_650, "Counter-only page should stay <= 1.65 KB gz (got \(counterGz.count) B)")

        // Page 2: List page includes reconcileKeyed, still excludes mountVirtualList & mountTable.
        let listPage = AmpersandDocument.render(
            title: "List",
            theme: bundle,
            modulePath: "/list.js",
            entityGraph: NormalizedEntityGraph()
        ) {
            LiveList("items", key: "id", of: OrderRowItem.self) { row in
                div { row.text("id", \.id) }
            }
        }
        let listJS = AmpersandCompiler.compile(listPage.ir, bundleKernel: true)
        #expect(listJS.javascript.contains("reconcileKeyed"))
        #expect(!listJS.javascript.contains("mountVirtualList"))
        #expect(!listJS.javascript.contains("mountTable"))
        let listGz = DeflateCodec.gzip(Array(listJS.javascript.utf8), level: .best)
        let fullKernelGz = DeflateCodec.gzip(AmpersandKernel.bytes, level: .best)
        #expect(listGz.count <= 3_250, "List-only page should stay <= 3.25 KB gz (got \(listGz.count) B)")
        #expect(counterGz.count < listGz.count && listGz.count < fullKernelGz.count)
    }

    private struct SessionClaims: Codable, Sendable, Equatable {
        let id: String
        let role: String
    }

    @Test("AmpersandSession signs, verifies in constant time, rejects tampering, and enforces Origin checks")
    func ampersandSessionCookiesAndOrigin() throws {
        let session = AmpersandSession(cookieName: "app_sid", secret: "test-secret-key-32-bytes-minimum")
        let claims = SessionClaims(id: "u-1", role: "admin")
        let token = try session.sign(claims)
        #expect(session.verify(token, as: SessionClaims.self) == claims)

        // Tampering with payload or signature must fail verification.
        let tampered = "A" + String(token.dropFirst())
        #expect(session.verify(tampered, as: SessionClaims.self) == nil)
        #expect(session.verify(token + "0", as: SessionClaims.self) == nil)

        // Extract from HTTPRequest Cookie header.
        var headers = HTTPFields()
        _ = headers.setValue("other=1; app_sid=\(token); theme=dark", for: .cookie)
        let req = HTTPRequest(method: .get, path: "/", headerFields: headers)
        #expect(session.extract(from: req, as: SessionClaims.self) == claims)

        let setCookie = session.setCookieHeader(for: token)
        #expect(setCookie.contains("HttpOnly"))
        #expect(setCookie.contains("SameSite=Lax"))
        #expect(AmpersandSession.isAllowedOrigin("http://127.0.0.1:8890"))
        #expect(AmpersandSession.isAllowedOrigin("http://localhost:3000"))
        #expect(!AmpersandSession.isAllowedOrigin("https://evil.example.com"))
    }

    @Test("EsperluetteHTML ergonomics, AmpersandShell rawHoles, LiveForm, LiveCommandPalette & new kernel slices")
    func multiPagePrimitivesAndKernelSlices() {
        @HTMLFlowBuilder
        func helperBanner() -> [HTMLTreeEntry] {
            div { "Direct flow helper without HTMLFlow wrapper" }
        }

        let badge = CSSClass("nav-badge")
        let sheet = StyleSheet {
            Layer(.components) { Rule(badge) { display(.inlineFlex) } }
        }
        let bundle = AmpersandThemeBundle.compile(sheet, tokens: [badge])
        let countSig = Signal("issues-count", initial: 150)

        let shell = AmpersandShell.compile(
            title: "Multi-Page",
            theme: bundle,
            modulePath: "/app.js"
        ) {
            nav {
                a(href: "/") {
                    "Issues "
                    LiveText(countSig, classes: [badge])
                }
                a(href: "/settings") {
                    "Role: "
                    ShellHole("role")
                }
            }
            main(id: "outlet") {
                ShellHole("outlet")
            }
            LiveCommandPalette(id: "cmd-k")
        }

        let fragment = AmpersandDocument.renderFragment(theme: bundle) {
            helperBanner()
            LiveForm(id: "settings-f", action: "/api/settings", errorBannerID: "err-box") {
                input(type: "text", .custom("name", "slug"), .value("forge"))
            }
        }
        let fullHTML = String(
            decoding: shell.renderBytes(
                holes: ["role": "admin"],
                rawHoles: ["outlet": fragment]
            ),
            as: UTF8.self
        )
        #expect(fullHTML.contains("data-es-b=\"issues-count\""))
        #expect(fullHTML.contains("Role: admin"))
        #expect(fullHTML.contains("Direct flow helper without HTMLFlow wrapper"))
        #expect(fullHTML.contains("data-es-form=\"settings-f\""))
        #expect(fullHTML.contains("data-es-cmd-palette=\"cmd-k\""))

        // Shared server validator produces 422 JSON response cleanly.
        let rules = [
            AmpersandFieldRule(field: "slug", asciiSlugOnly: true, message: "Lowercase slug required"),
            AmpersandFieldRule(field: "days", intRange: 7 ... 60, message: "Days must be 7-60")
        ]
        let bad = AmpersandValidator.validate(strings: ["slug": "BAD SLUG!"], ints: ["days": 2], rules: rules)
        #expect(!bad.isValid)
        #expect(bad.fields.count == 2)
        #expect(bad.unprocessableResponse().head.status == .unprocessableContent)

        let good = AmpersandValidator.validate(strings: ["slug": "forge-core"], ints: ["days": 14], rules: rules)
        #expect(good.isValid)

        // New kernel slices are cleanly tree-shaken & present when requested.
        let collabJS = AmpersandKernel.source(
            for: [.router, .urlSync, .forms, .dragDrop, .commandPalette, .wsSync, .virtualList]
        )
        #expect(collabJS.contains("export function createRouter"))
        #expect(collabJS.contains("export function parseServerFragment"))
        #expect(collabJS.contains("syncURL"))
        #expect(collabJS.contains("export function mountForms"))
        #expect(collabJS.contains("export function bindDragDrop"))
        #expect(collabJS.contains("export function mountCommandPalette"))
        #expect(collabJS.contains("export function connectWS"))
        #expect(collabJS.contains("export async function optimisticUpdate"))
        #expect(collabJS.contains("fetchRange"))
    }

    @Test(
        "DX ergonomics: Signal == literals, LiveToggle(Signal<Bool>), LiveIR.Binding(id:), button(type:), label(input), ariaLabel, role(.grid) & moduleScript"
    )
    func dxErgonomicsAndOperators() {
        let disorder = Signal("disorder", initial: 3)
        let isWon = Signal("isWon", initial: false)
        let wonFromDisorder = Derived<Bool>("wonFromDisorder", disorder == 0)
        let wonFromBool = Derived<Bool>("wonFromBool", isWon == true)
        let explicitBinding = LiveIR.Binding.text(id: "score", expr: disorder.node)
        #expect(wonFromDisorder.expression == .binary(.eq, .signal("disorder"), .int(0)))
        #expect(wonFromBool.expression == .binary(.eq, .signal("isWon"), .bool(true)))
        #expect(explicitBinding == .text(bindingID: "score", expr: .signal("disorder")))

        let wonClass = CSSClass("tq-status-won")
        let sheet = StyleSheet {
            Rule(wonClass) { color(.hex("#16a34a")) }
        }
        let bundle = AmpersandThemeBundle.compile(sheet, tokens: [wonClass])
        let rendered = AmpersandDocument.render(
            title: "DX Ergonomics",
            theme: bundle,
            modulePath: "/app.js",
            entityGraph: NormalizedEntityGraph()
        ) {
            div(.role(.grid), .ariaLabel("Board")) {
                label {
                    input(type: "checkbox", id: "hints")
                    "Show hints"
                }
                button(type: .button, id: "reset", .ariaLabel("Reset board")) { "Reset" }
                LiveToggle(when: isWon, toggle: wonClass, initial: false) {
                    LiveText(disorder, id: "disorder-text")
                }
                moduleScript(src: "/controller.js")
            }
        }
        let html = String(decoding: rendered.shellBytes, as: UTF8.self)
        #expect(html.contains(#"role="grid""#))
        #expect(html.contains(#"aria-label="Board""#))
        #expect(html.contains(#"type="button""#))
        #expect(html.contains(#"<label><input id="hints" type="checkbox">Show hints</label>"#))
        #expect(html.contains(#"<script type="module" src="/controller.js"></script>"#))
        #expect(rendered.ir.dynamicClasses.contains(wonClass))
    }
}
