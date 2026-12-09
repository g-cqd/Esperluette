internal import AemiDigest
internal import Foundation

/// Emits content-hashed deferred browser scripts (`/assets/webmcp.<hash>.js`,
/// `/assets/sticky.<hash>.js`) loaded cleanly under strict `script-src 'self'` CSP.
public enum WebMCPAsset {
    public struct Emitted: Sendable, Hashable {
        public let relativePath: String
        public let scriptTag: String
        public let source: String
    }

    public static func render() throws -> Emitted {
        try renderScript(resourceName: "webmcp", assetPrefix: "webmcp")
    }

    public static func renderStickyHeader() throws -> Emitted {
        try renderScript(resourceName: "sticky-header", assetPrefix: "sticky")
    }

    private static func renderScript(resourceName: String, assetPrefix: String) throws -> Emitted {
        let source = try loadBundledScript(named: resourceName)
        let shortHex = String(ContentDigest.sha256Hex(Array(source.utf8)).prefix(10))
        let rel = "assets/\(assetPrefix).\(shortHex).js"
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
