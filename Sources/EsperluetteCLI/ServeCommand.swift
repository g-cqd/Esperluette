internal import ArgumentParser
internal import HTTPServer
internal import HTTPTransport

/// Serves a static site locally via `AemiHTTP` with precompressed asset support and live reload.
struct ServeCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "serve",
        abstract: "Serve a static output directory on 127.0.0.1 with AemiHTTP live reload."
    )

    @OptionGroup var output: OutputDirectoryOptions

    @Option(name: .shortAndLong, help: "Local TCP port to bind on 127.0.0.1.")
    var port: UInt16 = 8765

    func run() async throws {
        try await Self.serve(directory: output.directory, port: port, precompressed: true)
    }

    static func serve(directory: String, port: UInt16, precompressed: Bool) async throws {
        let files = FileResponder(root: directory, precompressed: precompressed)
        let responder = files.wrapped(by: LiveReloadMiddleware())
        #if canImport(Darwin)
            let backbone: TransportBackbone = .posixKqueue
        #else
            let backbone: TransportBackbone = .posixEpoll
        #endif
        let transport = try TransportFactory.make(
            TransportConfiguration(host: "127.0.0.1", port: port, backbone: backbone)
        )
        let server = HTTPServer(transport: transport, responder: responder, clock: ContinuousClock())
        print("esperluette: http://127.0.0.1:\(port)/ (root: \(directory), live-reload enabled)")
        try await server.run()
    }
}
