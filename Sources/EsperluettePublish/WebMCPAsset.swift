internal import AemiDigest
internal import Foundation

/// Emits the content-hashed deferred WebMCP browser script (`/assets/webmcp.<hash>.js`)
/// when a site explicitly opts into `SiteFeatures.webMCP`, loaded cleanly under `script-src 'self'`.
public enum WebMCPAsset {
    public struct Emitted: Sendable, Hashable {
        public let relativePath: String
        public let scriptTag: String
        public let source: String
    }

    public static func render() throws -> Emitted {
        try renderScript(named: "webmcp")
    }

    public static func renderMorph() throws -> Emitted {
        try renderScript(named: "morph")
    }

    private static func renderScript(named name: String) throws -> Emitted {
        let source = try loadBundledScript(named: name)
        let shortHex = String(ContentDigest.sha256Hex(Array(source.utf8)).prefix(10))
        let rel = "assets/\(name).\(shortHex).js"
        return Emitted(
            relativePath: rel,
            scriptTag: "<script src=\"/\(rel)\" defer></script>",
            source: source
        )
    }

    static func loadBundledScript(named name: String) throws -> String {
        guard let url = Bundle.module.url(forResource: name, withExtension: "js", subdirectory: "Resources") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try String(contentsOf: url, encoding: .utf8)
    }
}
