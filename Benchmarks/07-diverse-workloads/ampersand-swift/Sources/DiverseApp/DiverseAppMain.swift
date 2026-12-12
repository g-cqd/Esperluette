internal import AemiCSS
internal import AemiJSON
internal import Ampersand
internal import Crypto
internal import EsperluetteCore
internal import EsperluetteHTML
internal import Foundation
internal import HTTPCore
internal import HTTPServer
internal import WebSocket

@CSSTokens("d-shell", "d-card", "d-badge", "d-table", "d-pill-ok")
enum DiverseTheme {
    static let allTokens: [CSSClass] = [dShell, dCard, dBadge, dTable, dPillOk]
    static func compile() -> AmpersandThemeBundle {
        AmpersandThemeBundle.compile(
            StyleSheet {
                Layer(.components) {
                    Rule(dShell) {
                        maxWidth(1040.px)
                        margin(.inline, .auto)
                        padding(24.px)
                        fontFamily(.uiSans)
                    }
                    Rule(dCard) {
                        padding(16.px)
                        borderRadius(8.px)
                        border(1.px, .solid, #cssColor("#e4e4e7"))
                    }
                    Rule(dBadge) {
                        padding(2.px, 8.px)
                        borderRadius(999.px)
                        fontSize(12.px)
                        background(#cssColor("#f4f4f5"))
                    }
                    Rule(dTable) {
                        width(100.pct)
                        borderCollapse(.collapse)
                    }
                    Rule(dPillOk) {
                        color(#cssColor("#16a34a"))
                        fontWeight(.semibold)
                    }
                }
            },
            tokens: allTokens
        )
    }
}

struct TableDemoItem: ClientProjection, Codable, Hashable {
    static var entityTypeName: String { "DemoTask" }
    var entityID: String { id }
    let id: String
    let title: String
    let status: String
    let priority: String
}

struct UploadResult: Encodable, Sendable {
    let bytes: Int
    let sha256: String
}

struct InsertItemPayload: Decodable, Sendable {
    let code: String
    let title: String
    let category: String
    let score: Int64
}

@main
enum DiverseAppMain {
    static func main() async throws {
        let port = ProcessInfo.processInfo.environment["PORT"].flatMap(UInt16.init) ?? 8980
        let dbPath = ProcessInfo.processInfo.environment["SQLITE_PATH"] ?? "/tmp/amp-diverse-bench.sqlite"
        let sqlite = try SQLiteBenchStore(path: dbPath)
        let theme = DiverseTheme.compile()
        let hub = WebSocketHub()

        // Scenario A: Pre-compiled AmpersandShell for un-cached per-user personalized SSR!
        let userShell = AmpersandShell.compile(
            title: "Personalized Account · AmpersandShell",
            theme: theme,
            inlineCSS: true
        ) {
            EsperluetteHTML.main(classes: [DiverseTheme.dShell]) {
                div(classes: [DiverseTheme.dCard]) {
                    h1 {
                        "Welcome back, "
                        shellHole("user")
                    }
                    p {
                        "Plan: "
                        span(classes: [DiverseTheme.dBadge]) { shellHole("plan") }
                        " · Balance: $"
                        strong { shellHole("balance") }
                        " · Unread: "
                        shellHole("unread")
                    }
                }
            }
        }
        let userHeaders = AmpersandStream.documentHeaders(
            cspHeader: AmpersandStream.strictCSP(styleHashes: [theme.cspStyleHash])
        )

        // Scenario E: Zero-custom-JS declarative LiveTable demo page!
        let demoItems = (1 ... 100)
            .map { i in
                TableDemoItem(
                    id: "TASK-\(1000 + i)",
                    title: i % 7 == 0 ? "Optimize pixel shader pipeline #\(i)" : "Ship distributed service item #\(i)",
                    status: ["todo", "in progress", "done", "backlog"][i % 4],
                    priority: ["low", "medium", "high"][i % 3]
                )
            }
        var tblGraph = NormalizedEntityGraph()
        try tblGraph.setRoot("items", value: demoItems)
        let tblPage = AmpersandDocument.render(
            title: "Declarative LiveTable · Zero Custom JS",
            theme: theme,
            inlineCSS: true,
            modulePath: "/assets/js/table-app.js",
            entityGraph: tblGraph,
            collectIR: true
        ) {
            EsperluetteHTML.main(classes: [DiverseTheme.dShell]) {
                h1("Declarative LiveTable (0 Lines Custom JS)")
                LiveTable(
                    id: "tasks-tbl",
                    signal: "items",
                    key: "id",
                    of: TableDemoItem.self,
                    searchFields: ["id", "title"],
                    searchPlaceholder: "Filter tasks...",
                    columns: [
                        .init("id", \.id, header: "Task", sortable: false, hideable: false),
                        .init("title", \.title, header: "Title"),
                        .init("status", \.status, header: "Status", badgeStyles: ["done": DiverseTheme.dPillOk]),
                        .init("priority", \.priority, header: "Priority")
                    ],
                    facets: [
                        LiveTableFacet(
                            field: "status",
                            label: "Status",
                            options: [
                                ("todo", "Todo"), ("in progress", "In Progress"), ("done", "Done"),
                                ("backlog", "Backlog")
                            ]
                        )
                    ],
                    tableClasses: [DiverseTheme.dTable]
                )
            }
        }
        let compiledTbl = AmpersandCompiler.compile(tblPage.ir, classMap: theme.classMap)
        let tblJS = Array(
            """
            \(compiledTbl.javascript)
            import { readInitialState } from "/assets/js/es-kernel.js";
            const rt = boot();
            rt.set("items", readInitialState().roots?.items || []);
            window.__liveTableRT = rt;
            """
            .utf8
        )

        let router = Router {
            Route.get("/health") { _, _, _ in
                AmpersandHTTP.asset(Array("ok".utf8), contentType: "text/plain", crossOriginIsolated: false)
            }
            Route.get("/favicon.ico") { _, _, _ in ServerResponse.status(.noContent) }
            Route.get("/assets/js/es-kernel.js") { _, _, _ in
                AmpersandHTTP.asset(
                    AmpersandKernel.bytes,
                    contentType: "text/javascript; charset=utf-8",
                    crossOriginIsolated: false
                )
            }
            Route.get("/assets/js/table-app.js") { _, _, _ in
                AmpersandHTTP.asset(tblJS, contentType: "text/javascript; charset=utf-8", crossOriginIsolated: false)
            }

            // Scenario A: Un-cached personalized per-user SSR via AmpersandShell
            Route.get("/user") { req, _, _ in
                let q = AmpersandHTTP.queryParameters(of: req)
                let uid = q["id"] ?? "u-0"
                let plan = q["plan"] ?? "pro"
                let hash = uid.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
                let balance = "\(abs(hash % 9000) + 100).\(String(format: "%02d", abs(hash % 100)))"
                let unread = "\(abs(hash % 17))"
                var g = NormalizedEntityGraph()
                try? g.setRoot("uid", value: uid)
                try? g.setRoot("plan", value: plan)
                try? g.setRoot("balance", value: balance)
                return userShell.response(
                    holes: ["user": uid, "plan": plan, "balance": balance, "unread": unread],
                    entityGraph: g,
                    headers: userHeaders
                )
            }

            // Scenario B: Real disk-backed SQLite WAL reads & writes
            Route.get("/db/items") { req, _, _ in
                let cat = AmpersandHTTP.queryParameters(of: req)["cat"] ?? "compute"
                let rows = await sqlite.query(category: cat, limit: 20)
                return AmpersandHTTP.json(rows)
            }
            Route.post("/db/items") { _, body, _ in
                let bytes = await body.collect()
                guard let p = try? AemiJSON.JSONDecoder().decode(InsertItemPayload.self, from: bytes) else {
                    return AmpersandHTTP.error(.badRequest, "Invalid JSON")
                }
                let id = await sqlite.insert(code: p.code, title: p.title, category: p.category, score: p.score)
                return AmpersandHTTP.json(["id": id])
            }

            // Scenario C: Live 100-subscriber WebSocket room + broadcast trigger
            Route.webSocket(
                "/ws/collab",
                hub: hub,
                topic: "board",
                isOriginAllowed: { _ in true },
                handle: { _ in [] }
            )
            Route.post("/api/collab/broadcast") { _, body, _ in
                let msg = String(decoding: await body.collect(), as: UTF8.self)
                hub.publish(.text(msg), to: "board")
                return AmpersandHTTP.asset(Array("ok".utf8), contentType: "text/plain", crossOriginIsolated: false)
            }

            // Scenario D: Streaming large file upload + incremental SHA-256 (zero full-body buffering!)
            Route.post("/api/upload") { _, body, _ in
                var hasher = SHA256()
                var totalBytes = 0
                for await chunk in body.asStream {
                    totalBytes += chunk.count
                    hasher.update(data: chunk)
                }
                let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
                return AmpersandHTTP.json(UploadResult(bytes: totalBytes, sha256: hex))
            }
            .streamingBody()
            .bodyLimited(to: 32 << 20)

            // Scenario E: Zero-custom-JS declarative LiveTable
            Route.get("/table") { _, _, _ in
                tblPage.response(headers: userHeaders)
            }
        }

        print("DIVERSE_AMPERSAND_READY http://127.0.0.1:\(port)/")
        fflush(stdout)
        try await AmpersandServer.run(host: "127.0.0.1", port: port, profile: .behindProxy, responder: router)
    }
}
