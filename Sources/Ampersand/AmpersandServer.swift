public import HTTPCore
public import HTTPServer
internal import HTTPTransport

/// Ergonomic `AemiHTTP` server bootstrapper with explicit concurrency profiles so apps behind
/// reverse proxies (Nginx/Cloudflare/ALB) or load tests never accidentally hit the 64-socket
/// single-IP anti-DoS ceiling.
public enum AmpersandServer {
    /// Connection & backpressure profile passed to `AemiHTTP.HTTPServer`.
    public enum Profile: Sendable {
        /// Safe direct-to-internet default (`HTTPLimits.default`: `maxConnectionsPerClient = 64`).
        case publicDefault
        /// Raised per-client ceiling for reverse proxies, internal networks, and high-concurrency streaming (`HTTPLimits.highThroughput`).
        case behindProxy
        /// Strict hardened posture for untrusted public endpoints (`HTTPLimits.hardened`).
        case hardened

        public var httpLimits: HTTPLimits {
            switch self {
                case .publicDefault: .default
                case .behindProxy: .highThroughput
                case .hardened: .hardened
            }
        }
    }

    /// Starts an `AemiHTTP.HTTPServer` on the native OS event loop (`posixKqueue` on Darwin, `posixEpoll` on Linux).
    public static func run(
        host: String = "127.0.0.1",
        port: UInt16 = 8080,
        profile: Profile = .publicDefault,
        responder: any HTTPResponder
    ) async throws {
        #if canImport(Darwin)
            let backbone: TransportBackbone = .posixKqueue
        #else
            let backbone: TransportBackbone = .posixEpoll
        #endif
        let transport = try TransportFactory.make(
            TransportConfiguration(host: host, port: port, backbone: backbone)
        )
        let server = HTTPServer(
            transport: transport,
            responder: responder,
            limits: profile.httpLimits,
            clock: ContinuousClock()
        )
        try await server.run()
    }
}
