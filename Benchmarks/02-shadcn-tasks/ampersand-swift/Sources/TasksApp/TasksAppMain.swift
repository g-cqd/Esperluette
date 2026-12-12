internal import AemiJSON
internal import Ampersand
internal import Foundation
internal import HTTPCore
internal import HTTPServer
internal import HTTPTransport

@main
enum TasksAppMain {
    static func main() async throws {
        let port = ProcessInfo.processInfo.environment["PORT"].flatMap(UInt16.init) ?? 8861
        let isDev = ProcessInfo.processInfo.environment["AMPERSAND_DEV"] == "1"
        let tasksPath = ProcessInfo.processInfo.environment["TASKS_JSON"] ?? "../tasks.json"

        let store = try TasksStore(tasksJSONPath: tasksPath)
        let theme = TasksTheme.compileBundle()
        let cssPath = "/assets/css/tasks.\(theme.sha256HexPrefix).css"
        let initialSnap = await store.snapshot()
        let bootRendered = TasksPage.renderHTML(
            theme: theme,
            cssPath: cssPath,
            tasks: initialSnap.tasks,
            frozenGraph: initialSnap.frozen,
            hotReload: isDev,
            collectIR: true
        )
        let appJSBytes = Array(TasksPage.compileAppJS(theme: theme, ir: bootRendered.ir).utf8)
        let csp = AmpersandStream.strictCSP(hotReload: isDev)
        let docHeaders = AmpersandStream.documentHeaders(cspHeader: csp)
        let hotReload = AmpersandHotReload()
        let pageCache = AmpersandPageCache()

        let router = Router {
            Route.get("/health") { _, _, _ in
                AmpersandHTTP.asset(Array("ok".utf8), contentType: "text/plain", crossOriginIsolated: false)
            }
            Route.get("/favicon.ico") { _, _, _ in ServerResponse.status(.noContent) }
            Route.get("/__amp_hmr") { _, _, _ in await hotReload.streamResponse() }
            Route.post("/__amp_hmr/css") { _, _, _ in await hotReload.triggerCSSResponse() }

            Route.get("/") { _, _, _ in
                let snap = await store.snapshot()
                let page = await pageCache.get(version: snap.version) {
                    TasksPage.renderHTML(
                        theme: theme,
                        cssPath: cssPath,
                        tasks: snap.tasks,
                        frozenGraph: snap.frozen,
                        hotReload: isDev,
                        collectIR: false
                    )
                }
                return page.response(headers: docHeaders)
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

            Route.get("/assets/js/tasks-app.js") { _, _, _ in
                AmpersandHTTP.asset(
                    appJSBytes,
                    contentType: "text/javascript; charset=utf-8",
                    crossOriginIsolated: false
                )
            }

            Route.post("/api/tasks") { req, body, _ in
                guard let auth = authorize(req) else { return AmpersandHTTP.error(.forbidden, "Forbidden") }
                let bytes = await body.collect()
                guard let p = try? AemiJSON.JSONDecoder().decode(CreateTaskPayload.self, from: bytes) else {
                    return AmpersandHTTP.error(.badRequest, "Invalid JSON")
                }
                return AmpersandHTTP.json(TasksListResponse(tasks: await store.create(p, auth: auth)))
            }

            Route.post("/api/tasks/copy") { req, body, _ in
                guard let auth = authorize(req) else { return AmpersandHTTP.error(.forbidden, "Forbidden") }
                let bytes = await body.collect()
                guard let p = try? AemiJSON.JSONDecoder().decode(MutateTaskIDPayload.self, from: bytes) else {
                    return AmpersandHTTP.error(.badRequest, "Invalid JSON")
                }
                return AmpersandHTTP.json(TasksListResponse(tasks: await store.copy(id: p.id, auth: auth)))
            }

            Route.post("/api/tasks/toggle") { req, body, _ in
                guard let auth = authorize(req) else { return AmpersandHTTP.error(.forbidden, "Forbidden") }
                let bytes = await body.collect()
                guard let p = try? AemiJSON.JSONDecoder().decode(MutateTaskIDPayload.self, from: bytes) else {
                    return AmpersandHTTP.error(.badRequest, "Invalid JSON")
                }
                return AmpersandHTTP.json(TasksListResponse(tasks: await store.toggleDone(id: p.id, auth: auth)))
            }

            Route.post("/api/tasks/delete") { req, body, _ in
                guard let auth = authorize(req) else { return AmpersandHTTP.error(.forbidden, "Forbidden") }
                let bytes = await body.collect()
                guard let p = try? AemiJSON.JSONDecoder().decode(MutateTaskIDPayload.self, from: bytes) else {
                    return AmpersandHTTP.error(.badRequest, "Invalid JSON")
                }
                return AmpersandHTTP.json(TasksListResponse(tasks: await store.delete(id: p.id, auth: auth)))
            }
        }

        print(
            "SHADCN_AMPERSAND_READY http://127.0.0.1:\(port)/ [tasks=\(initialSnap.tasks.count), css=\(theme.cssBytes.count)B]"
        )
        fflush(stdout)
        try await AmpersandServer.run(host: "127.0.0.1", port: port, profile: .behindProxy, responder: router)
    }

    private static func authorize(_ req: HTTPRequest) -> Authorized<ManageTasksCapability>? {
        let role = AmpersandHTTP.header(req, named: "x-role") ?? "viewer"
        return CapabilityAuthority.authorize(
            tenantID: "shadcn-demo",
            subjectID: "user-cn",
            role: role,
            as: ManageTasksCapability.self,
            verifying: { _, _, r in r == "editor" || r == "admin" }
        )
    }
}
