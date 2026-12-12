internal import AemiJSON
internal import Ampersand
internal import Foundation
internal import HTTPCore
internal import HTTPServer
internal import HTTPTransport

enum IncidentWriteCapability: Capability {
    static var capabilityName: String { "incidents.write" }
}

struct IncidentEditPayload: Decodable, Sendable {
    let mutationID: String
    let recordID: String
    let field: String
    let value: String
    let clientHLC: String
}

struct IncidentEditResult: Encodable, Sendable {
    let accepted: Bool
    let conflict: Bool
    let recordFields: [String: String]
}

actor IncidentSyncActor {
    private var engine = OptimisticRebaseEngine(nodeID: "pulse-server")

    func fields(for recordID: String) -> [String: String] {
        engine.records[recordID]?.fields ?? [:]
    }

    func apply(
        _ payload: IncidentEditPayload,
        auth _: Authorized<IncidentWriteCapability>
    ) async -> IncidentEditResult {
        // Simulate real async DB write / consensus latency (40ms) under concurrent storm
        try? await Task.sleep(for: .milliseconds(40))
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let parsed =
            HybridLogicalClock.parse(payload.clientHLC) ?? HybridLogicalClock(physicalMs: nowMs, nodeID: "client")
        let conflict = engine.applyFieldEdit(
            mutationID: payload.mutationID,
            recordID: payload.recordID,
            field: payload.field,
            value: payload.value,
            clientHLC: parsed,
            nowMs: nowMs
        )
        return IncidentEditResult(
            accepted: true,
            conflict: conflict != nil,
            recordFields: engine.records[payload.recordID]?.fields ?? [:]
        )
    }
}

@main
enum PulseMain {
    static func main() async throws {
        let port = ProcessInfo.processInfo.environment["PORT"].flatMap(UInt16.init) ?? 8871
        let theme = PulseTheme.compileBundle()
        let cssPath = "/assets/css/pulse.\(theme.sha256HexPrefix).css"
        let shellBytes = PulsePage.renderShell(theme: theme, cssPath: cssPath)
        let csp = AmpersandStream.strictCSP(scriptHashes: [AmpersandStream.slotSwapCSPHash])
        let docHeaders = AmpersandStream.documentHeaders(cspHeader: csp)
        let appJSBytes = Array(
            #"import { swapStreamingSlots } from "/assets/js/es-kernel.js"; swapStreamingSlots();"#.utf8
        )
        let syncActor = IncidentSyncActor()

        let router = Router {
            Route.get("/health") { _, _, _ in
                AmpersandHTTP.asset(Array("ok".utf8), contentType: "text/plain", crossOriginIsolated: false)
            }
            Route.get("/favicon.ico") { _, _, _ in ServerResponse.status(.noContent) }
            Route.get("/") { _, _, _ in
                AmpersandStream.streamDocument(
                    shellBytes: shellBytes,
                    slots: PulsePage.asyncSlots(theme: theme),
                    headers: docHeaders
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
                    AmpersandKernel.bytes,
                    contentType: "text/javascript; charset=utf-8",
                    crossOriginIsolated: false
                )
            }
            Route.get("/assets/js/pulse-app.js") { _, _, _ in
                AmpersandHTTP.asset(
                    appJSBytes,
                    contentType: "text/javascript; charset=utf-8",
                    crossOriginIsolated: false
                )
            }
            Route.get("/api/incidents") { _, _, _ in
                AmpersandHTTP.json(await syncActor.fields(for: "INC-401"))
            }
            Route.post("/api/incidents/edit") { req, body, _ in
                let role = AmpersandHTTP.header(req, named: "x-role") ?? "viewer"
                guard
                    let auth = CapabilityAuthority.authorize(
                        tenantID: "ops",
                        subjectID: "oncall",
                        role: role,
                        as: IncidentWriteCapability.self,
                        verifying: { _, _, r in r == "oncall" || r == "admin" }
                    )
                else {
                    return AmpersandHTTP.error(.forbidden, "Missing incidents.write capability")
                }
                let bytes = await body.collect()
                guard let p = try? AemiJSON.JSONDecoder().decode(IncidentEditPayload.self, from: bytes) else {
                    return AmpersandHTTP.error(.badRequest, "Invalid JSON")
                }
                return AmpersandHTTP.json(await syncActor.apply(p, auth: auth))
            }
        }

        #if canImport(Darwin)
            let backbone: TransportBackbone = .posixKqueue
        #else
            let backbone: TransportBackbone = .posixEpoll
        #endif
        let transport = try TransportFactory.make(
            TransportConfiguration(host: "127.0.0.1", port: port, backbone: backbone)
        )
        let server = HTTPServer(
            transport: transport,
            responder: router,
            limits: .highThroughput,
            clock: ContinuousClock()
        )
        print("AMPERSAND_PULSE_READY http://127.0.0.1:\(port)/ [css=\(theme.cssBytes.count)B]")
        fflush(stdout)
        try await server.run()
    }
}
