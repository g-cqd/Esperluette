internal import ArgumentParser
internal import HTTPServer
internal import HTTPTransport

/// Serves a static site locally via `AemiHTTP` with precompressed asset support and live reload.
struct ServeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "serve",
        abstract: "Serve a static output directory on 127.0.0.1 with AemiHTTP live reload."
    )

    @Argument(help: "Built site output directory to serve.")
    var directory: String

    @Option(name: .shortAndLong, help: "Local TCP port to bind on 127.0.0.1.")
    var port: UInt16 = 8765

    func run() async throws {
        let files = FileResponder(root: directory, precompressed: true)
        let liveReload = LiveReloadMiddleware()
        let responder = files.wrapped(by: liveReload)
        #if canImport(Darwin)
            let backbone: TransportBackbone = .posixKqueue
        #else
            let backbone: TransportBackbone = .posixEpoll
        #endif
        let config = TransportConfiguration(host: "127.0.0.1", port: port, backbone: backbone)
        let transport = try TransportFactory.make(config)
        let server = HTTPServer(transport: transport, responder: responder, clock: ContinuousClock())
        print("esperluette serve: http://127.0.0.1:\(port)/ (root: \(directory), live-reload enabled)")
        try await server.run()
    }
}
