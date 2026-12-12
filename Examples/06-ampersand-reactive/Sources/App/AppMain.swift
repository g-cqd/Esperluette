internal import AemiJSON
internal import Ampersand
internal import HTTPCore
internal import HTTPServer
internal import HTTPTransport

@main
enum AmpersandBoardApp {
    static func main() async throws {
        let theme = BoardTheme.compileBundle()
        let store = TaskBoardStore()

        if CommandLine.arguments.contains("--verify") {
            try await runSelfCheck(theme: theme, store: store)
            return
        }

        let initialSnap = await store.snapshot()
        let initialPage = try BoardPage.build(theme: theme, snapshot: initialSnap)
        let router = makeRouter(theme: theme, store: store, appJS: initialPage.appJS)

        let port: UInt16 = 8080
        #if canImport(Darwin)
            let backbone: TransportBackbone = .posixKqueue
        #else
            let backbone: TransportBackbone = .posixEpoll
        #endif
        let transport = try TransportFactory.make(
            TransportConfiguration(host: "127.0.0.1", port: port, backbone: backbone)
        )
        let server = HTTPServer(transport: transport, responder: router, clock: ContinuousClock())
        print("Ampersand Reactive Board running at http://127.0.0.1:\(port)/")
        try await server.run()
    }

    private static func makeRouter(theme: AmpersandThemeBundle, store: TaskBoardStore, appJS: String) -> Router {
        let cssPath = "/assets/css/board.\(theme.sha256HexPrefix).css"
        let kernelBytes = Array(ReactiveKernelRuntime.source.utf8)
        let appJSBytes = Array(appJS.utf8)

        return Router {
            Route.get("/") { _, _, _ in
                let snap = await store.snapshot()
                guard let page = try? BoardPage.build(theme: theme, snapshot: snap) else {
                    return AmpersandHTTP.error(.internalServerError, "Failed to render page")
                }
                let auditSlot = ReactiveStreamingSSR.AsyncSlot(id: "audit-banner") {
                    "<p>Server online · Strict CSP + Trusted Types active · \(snap.tasks.count) projected tasks</p>"
                }
                return ReactiveStreamingSSR.streamDocument(
                    shellBeforeBodyClose: page.shellBeforeBodyClose,
                    slots: [auditSlot],
                    cspHeader: page.cspHeader
                )
            }

            Route.get(cssPath) { _, _, _ in
                AmpersandHTTP.asset(
                    theme.cssBytes,
                    contentType: "text/css; charset=utf-8",
                    crossOriginIsolated: false,
                    cacheControl: "public, max-age=31536000, immutable"
                )
            }

            Route.get("/assets/js/es-kernel.js") { _, _, _ in
                AmpersandHTTP.asset(
                    kernelBytes,
                    contentType: "text/javascript; charset=utf-8",
                    crossOriginIsolated: false
                )
            }

            Route.get("/assets/js/board-app.js") { _, _, _ in
                AmpersandHTTP.asset(
                    appJSBytes,
                    contentType: "text/javascript; charset=utf-8",
                    crossOriginIsolated: false
                )
            }

            Route.post("/api/tasks") { req, body, _ in
                guard let auth = authorizeEditor(req) else {
                    return AmpersandHTTP.error(.forbidden, "Missing editor capability")
                }
                let bytes = await body.collect()
                guard let payload = try? AemiJSON.JSONDecoder().decode(CreateTaskRequest.self, from: bytes) else {
                    return AmpersandHTTP.error(.badRequest, "Invalid JSON payload")
                }
                let snap = await store.createTask(title: payload.title, auth: auth)
                return AmpersandHTTP.json(snap)
            }

            Route.post("/api/tasks/toggle") { req, body, _ in
                guard let auth = authorizeEditor(req) else {
                    return AmpersandHTTP.error(.forbidden, "Missing editor capability")
                }
                let bytes = await body.collect()
                guard let payload = try? AemiJSON.JSONDecoder().decode(ToggleTaskRequest.self, from: bytes) else {
                    return AmpersandHTTP.error(.badRequest, "Invalid JSON payload")
                }
                let snap = await store.toggleTask(id: payload.id, auth: auth)
                return AmpersandHTTP.json(snap)
            }
        }
    }

    private static func authorizeEditor(_ req: HTTPRequest) -> Authorized<ManageTasksCapability>? {
        let role = AmpersandHTTP.header(req, named: "x-role") ?? "viewer"
        return CapabilityAuthority.authorize(
            tenantID: "demo-workspace",
            subjectID: "user-1",
            role: role,
            as: ManageTasksCapability.self,
            verifying: { _, _, r in r == "editor" || r == "admin" }
        )
    }

    private static func runSelfCheck(theme: AmpersandThemeBundle, store: TaskBoardStore) async throws {
        // 1. Verify capability gate blocks viewer and admits editor.
        let denied = CapabilityAuthority.authorize(
            tenantID: "demo",
            subjectID: "u1",
            role: "viewer",
            as: ManageTasksCapability.self,
            verifying: { _, _, r in r == "editor" }
        )
        precondition(denied == nil, "Viewer must be rejected")

        guard
            let granted = CapabilityAuthority.authorize(
                tenantID: "demo",
                subjectID: "u1",
                role: "editor",
                as: ManageTasksCapability.self,
                verifying: { _, _, r in r == "editor" }
            )
        else {
            preconditionFailure("Editor must be authorized")
        }

        let snap = await store.createTask(title: "Ship accurate Ampersand docs", auth: granted)
        let page = try BoardPage.build(theme: theme, snapshot: snap)

        // 2. Verify SSR output, dynamic class rescue, and zero innerHTML.
        precondition(page.shellBeforeBodyClose.contains("<template id=\"tpl-task-row\">"))
        precondition(!page.shellBeforeBodyClose.contains("internalAuditNote"))
        precondition(page.ir.dynamicClasses.contains(BoardTheme.boardBadgeAlert))
        precondition(page.ir.dynamicClasses.contains(BoardTheme.boardPillDone))
        precondition(page.ir.dynamicClasses.contains(BoardTheme.boardPillOpen))
        precondition(page.appJS.contains("rt.bindList(\"task-list\""))
        precondition(!page.appJS.contains("innerHTML"))
        precondition(page.cspHeader.contains("require-trusted-types-for 'script'"))

        // 3. Verify HLC optimistic rebase merges disjoint edits without data loss.
        var engine = OptimisticRebaseEngine(nodeID: "server")
        var clockA = HybridLogicalClock(physicalMs: 1_700_000_100_000, nodeID: "client-a")
        var clockB = HybridLogicalClock(physicalMs: 1_700_000_100_000, nodeID: "client-b")
        _ = engine.applyFieldEdit(
            mutationID: "m1",
            recordID: "T-101",
            field: "status",
            value: "DONE",
            clientHLC: clockA.tick(nowMs: 1_700_000_100_005),
            nowMs: 1_700_000_100_010
        )
        _ = engine.applyFieldEdit(
            mutationID: "m2",
            recordID: "T-101",
            field: "owner",
            value: "alex",
            clientHLC: clockB.tick(nowMs: 1_700_000_100_006),
            nowMs: 1_700_000_100_011
        )
        precondition(engine.records["T-101"]?.fields["status"] == "DONE")
        precondition(engine.records["T-101"]?.fields["owner"] == "alex")

        print("OK: 06-ampersand-reactive self-check passed (\(snap.tasks.count) tasks, \(theme.cssBytes.count) B CSS)")
    }
}
