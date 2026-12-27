internal import AemiDigest
internal import AemiKernel
public import EsperluetteCore

/// Resolved static binary assets, `<head>` hints, and route-scoped CSP requirements produced
/// from a page's ``PageMetadata/assets``.
public struct ResolvedPageAssets: Sendable, Hashable {
    public struct EmittedAsset: Sendable, Hashable {
        public let relativePath: String
        public let publicURL: String
        public let bytes: [UInt8]
        public let contentType: String
        public let sriIntegrity: String

        public init(
            relativePath: String,
            publicURL: String,
            bytes: [UInt8],
            contentType: String,
            sriIntegrity: String
        ) {
            self.relativePath = relativePath
            self.publicURL = publicURL
            self.bytes = bytes
            self.contentType = contentType
            self.sriIntegrity = sriIntegrity
        }
    }

    public let assets: [EmittedAsset]
    public let headTagsHTML: String
    public let allowWasmUnsafeEval: Bool
    public let resolvedURLsByName: [String: String]

    public var requiresRouteCSPOverride: Bool {
        allowWasmUnsafeEval
    }
}

/// Resolves per-page ``SiteAsset`` declarations into fingerprinted static files, `<head>`
/// preload / discovery tags, and minimal route-scoped CSP flags.
public enum SiteAssetEmitter {
    public static func resolve(_ assets: [SiteAsset]) -> ResolvedPageAssets {
        guard !assets.isEmpty else {
            return ResolvedPageAssets(
                assets: [],
                headTagsHTML: "",
                allowWasmUnsafeEval: false,
                resolvedURLsByName: [:]
            )
        }
        var emitted: [ResolvedPageAssets.EmittedAsset] = []
        var headTags: [String] = []
        var allowWasm = false
        var urlsByName: [String: String] = [:]

        for asset in assets {
            switch asset {
                case .wasm(let path, let bytes, let identifier, let preload):
                    allowWasm = true
                    let digest = ContentDigest.sha256(bytes)
                    let shortHex = String(ContentDigest.sha256Hex(bytes).prefix(10))
                    let b64 = String(decoding: Base64.encode(digest), as: UTF8.self)
                    let sri = "sha256-\(b64)"
                    let relPath = fingerprintedWasmPath(for: path, hash: shortHex)
                    let publicURL = "/\(relPath)"
                    emitted.append(
                        ResolvedPageAssets.EmittedAsset(
                            relativePath: relPath,
                            publicURL: publicURL,
                            bytes: bytes,
                            contentType: "application/wasm",
                            sriIntegrity: sri
                        )
                    )
                    if let identifier, !identifier.isEmpty {
                        urlsByName[identifier] = publicURL
                        headTags.append(
                            "<meta name=\"es-wasm:\(SEOArtifacts.escapeXML(identifier))\" content=\"\(SEOArtifacts.escapeXML(publicURL))\">"
                        )
                    }
                    if preload {
                        headTags.append(
                            "<link rel=\"preload\" href=\"\(SEOArtifacts.escapeXML(publicURL))\" as=\"fetch\" type=\"application/wasm\" crossorigin=\"anonymous\">"
                        )
                    }
            }
        }

        return ResolvedPageAssets(
            assets: emitted,
            headTagsHTML: headTags.joined(),
            allowWasmUnsafeEval: allowWasm,
            resolvedURLsByName: urlsByName
        )
    }

    /// Computes a deterministic content-hashed path under `assets/wasm/` for a `.wasm` asset.
    public static func fingerprintedWasmPath(for rawPath: String, hash: String) -> String {
        let trimmed = rawPath.drop(while: { $0 == "/" })
        let base = trimmed.isEmpty ? "module.wasm" : String(trimmed)
        let prefixed = base.contains("/") ? base : "assets/wasm/\(base)"
        if prefixed.hasSuffix(".wasm") {
            let stem = String(prefixed.dropLast(5))
            return "\(stem).\(hash).wasm"
        }
        return "\(prefixed).\(hash).wasm"
    }
}
