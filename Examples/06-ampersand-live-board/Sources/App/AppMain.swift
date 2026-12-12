internal import AemiJSON
internal import Ampersand
internal import Foundation
internal import HTTPCore
internal import HTTPServer

@main
enum AmpersandBoardApp {
    static func main() async throws {
        let theme = BoardTheme.compileBundle()
        let store = TaskBoardStore()
        let isDev = ProcessInfo.processInfo.environment["AMPERSAND_DEV"] == "1"

        if CommandLine.arguments.contains("--verify") {
            try await runSelfCheck(theme: theme, store: store)
            return
        }

        // Pre-compile JS, CSP, and immutable response headers ONCE at boot (zero per-request hashing!).
        let cssPath = "/assets/css/board.\(theme.sha256HexPrefix).css"
        let bootRendered = try BoardPage.renderHTML(
            theme: theme,
            cssPath: cssPath,
            snapshot: await store.snapshot(),
            hotReload: isDev
        )
        let appJSBytes = Array(BoardPage.compileAppJS(theme: theme, ir: bootRendered.ir).utf8)
        let csp = AmpersandStream.strictCSP(scriptHashes: [AmpersandStream.slotSwapCSPHash], hotReload: isDev)
        let docHeaders = AmpersandStream.documentHeaders(cspHeader: csp)
        let hotReload = AmpersandHotReload()
        let pageCache = AmpersandPageCache()

        let router = makeRouter(
            theme: theme,
            cssPath: cssPath,
            store: store,
            pageCache: pageCache,
            appJSBytes: appJSBytes,
            docHeaders: docHeaders,
            hotReload: hotReload,
            isDev: isDev
        )

        let port = ProcessInfo.processInfo.environment["PORT"].flatMap(UInt16.init) ?? 8080
        print("Ampersand Live Board running at http://127.0.0.1:\(port)/ [dev=\(isDev)]")
        try await AmpersandServer.run(host: "127.0.0.1", port: port, profile: .behindProxy, responder: router)
    }

    // swiftlint:disable:next function_parameter_count
    private static func makeRouter(
        theme: AmpersandThemeBundle,
        cssPath: String,
        store: TaskBoardStore,
        pageCache: AmpersandPageCache,
        appJSBytes: [UInt8],
        docHeaders: HTTPFields,
        hotReload: AmpersandHotReload,
        isDev: Bool
    ) -> Router {
        Router {
            Route.get("/favicon.ico") { _, _, _ in ServerResponse.status(.noContent) }

            Route.get("/") { _, _, _ in
                let (ver, snap) = await store.versionedSnapshot()
                guard
                    let page = try? await pageCache.get(
                        version: ver,
                        render: {
                            try BoardPage.renderHTML(
                                theme: theme,
                                cssPath: cssPath,
                                snapshot: snap,
                                hotReload: isDev,
                                collectIR: false
                            )
                        }
                    )
                else {
                    return AmpersandHTTP.error(.internalServerError, "Failed to render page")
                }
                return page.response(headers: docHeaders)
            }

            Route.get("/stream") { _, _, _ in
                let snap = await store.snapshot()
                guard
                    let page = try? BoardPage.renderHTML(
                        theme: theme,
                        cssPath: cssPath,
                        snapshot: snap,
                        hotReload: isDev,
                        collectIR: false,
                        showStreamPlaceholder: true
                    )
                else {
                    return AmpersandHTTP.error(.internalServerError, "Failed to render page")
                }
                let slot = AmpersandStream.AsyncSlot(id: "audit-banner") {
                    "<p>Server online · Strict CSP + Trusted Types active · \(snap.tasks.count) projected tasks</p>"
                }
                return AmpersandStream.streamDocument(shellBytes: page.shellBytes, slots: [slot], headers: docHeaders)
            }

            Route.get("/__amp_hmr") { _, _, _ in
                await hotReload.streamResponse()
            }

            Route.post("/__amp_hmr/css") { _, _, _ in
                await hotReload.triggerCSSResponse()
            }

            Route.get(cssPath) { _, _, _ in
                AmpersandHTTP.asset(
                    theme.cssBytes,
                    contentType: "text/css; charset=utf-8",
                    crossOriginIsolated: false,
                    cacheControl: isDev ? "no-store" : "public, max-age=31536000, immutable"
                )
            }

            Route.get("/assets/js/es-kernel.js") { _, _, _ in
                AmpersandHTTP.asset(
                    AmpersandKernel.bytes,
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
                await handleCreateTask(req: req, body: body, store: store)
            }

            Route.post("/api/tasks/toggle") { req, body, _ in
                await handleToggleTask(req: req, body: body, store: store)
            }
        }
    }

    private static func handleCreateTask(req: HTTPRequest, body: RequestBody, store: TaskBoardStore) async
        -> ServerResponse
    {
        guard let auth = authorizeEditor(req) else {
            return AmpersandHTTP.error(.forbidden, "Missing editor capability")
        }
        let bytes = await body.collect()
        guard let payload = try? AemiJSON.JSONDecoder().decode(CreateTaskRequest.self, from: bytes) else {
            return AmpersandHTTP.error(.badRequest, "Invalid JSON payload")
        }
        return AmpersandHTTP.json(await store.createTask(title: payload.title, auth: auth))
    }

    private static func handleToggleTask(req: HTTPRequest, body: RequestBody, store: TaskBoardStore) async
        -> ServerResponse
    {
        guard let auth = authorizeEditor(req) else {
            return AmpersandHTTP.error(.forbidden, "Missing editor capability")
        }
        let bytes = await body.collect()
        guard let payload = try? AemiJSON.JSONDecoder().decode(ToggleTaskRequest.self, from: bytes) else {
            return AmpersandHTTP.error(.badRequest, "Invalid JSON payload")
        }
        return AmpersandHTTP.json(await store.toggleTask(id: payload.id, auth: auth))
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

        let snap = await store.createTask(title: "Ship clean Ampersand DSL", auth: granted)
        let page = try BoardPage.renderHTML(
            theme: theme,
            cssPath: "/assets/css/board.css",
            snapshot: snap,
            hotReload: true
        )
        let appJS = BoardPage.compileAppJS(theme: theme, ir: page.ir)
        let csp = AmpersandStream.strictCSP(scriptHashes: [AmpersandStream.slotSwapCSPHash], hotReload: true)

        precondition(page.shellBeforeBodyClose.contains("<template id=\"tpl-tasksList\">"))
        precondition(page.shellBeforeBodyClose.contains("/__amp_hmr"))
        precondition(!page.shellBeforeBodyClose.contains("internalAuditNote"))
        precondition(page.ir.signals.map(\.id).contains("openCount"))
        precondition(page.ir.derived.map(\.id).contains("badgeText"))
        precondition(page.ir.dynamicClasses.contains(BoardTheme.boardBadgeAlert))
        precondition(page.ir.dynamicClasses.contains(BoardTheme.boardPillDone))
        precondition(page.ir.dynamicClasses.contains(BoardTheme.boardPillOpen))
        precondition(appJS.contains("rt.bindListFast(\"task-list\""))
        precondition(!appJS.contains("innerHTML"))
        precondition(csp.contains("require-trusted-types-for 'script'"))
        precondition(csp.contains(AmpersandHotReload.clientScriptCSPHash))

        print(
            "OK: 06-ampersand-live-board self-check passed (\(snap.tasks.count) tasks, \(theme.cssBytes.count) B CSS)"
        )
    }
}
