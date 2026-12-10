internal import AemiDigest
internal import AemiKernel
public import EsperluetteCore

/// Emitted script tags, fingerprinted JS assets, and route-scoped CSP requirements resolved
/// from a page's ``PageMetadata/scripts``.
public struct ResolvedPageScripts: Sendable, Hashable {
    public struct Asset: Sendable, Hashable {
        public let relativePath: String
        public let bytes: [UInt8]
        public let sriIntegrity: String

        public init(relativePath: String, bytes: [UInt8], sriIntegrity: String) {
            self.relativePath = relativePath
            self.bytes = bytes
            self.sriIntegrity = sriIntegrity
        }
    }

    public let scriptTagsHTML: String
    public let assets: [Asset]
    public let allowSelfScripts: Bool
    public let inlineScriptHashes: [String]

    public var requiresRouteCSPOverride: Bool {
        allowSelfScripts || !inlineScriptHashes.isEmpty
    }
}

/// Resolves per-page ``SiteScript`` declarations into deterministic fingerprinted assets,
/// Subresource Integrity attributes, `<script>` tags, and route-scoped CSP hashes.
public enum SiteScriptEmitter {
    public static func resolve(_ scripts: [SiteScript]) -> ResolvedPageScripts {
        guard !scripts.isEmpty else {
            return ResolvedPageScripts(
                scriptTagsHTML: "",
                assets: [],
                allowSelfScripts: false,
                inlineScriptHashes: []
            )
        }
        var tags: [String] = []
        var assets: [ResolvedPageScripts.Asset] = []
        var allowSelf = false
        var inlineHashes: [String] = []

        for script in scripts {
            switch script {
                case .external(let path, let content, let deferLoading, let isModule):
                    allowSelf = true
                    if let content {
                        let bytes = Array(content.utf8)
                        let digest = ContentDigest.sha256(bytes)
                        let shortHex = String(ContentDigest.sha256Hex(bytes).prefix(10))
                        let b64 = String(decoding: Base64.encode(digest), as: UTF8.self)
                        let sri = "sha256-\(b64)"
                        let relPath = fingerprintedPath(for: path, hash: shortHex)
                        assets.append(
                            ResolvedPageScripts.Asset(relativePath: relPath, bytes: bytes, sriIntegrity: sri)
                        )
                        tags.append(
                            externalTag(
                                src: "/\(relPath)",
                                deferLoading: deferLoading,
                                isModule: isModule,
                                integrity: sri
                            )
                        )
                    } else {
                        let normalized = path.hasPrefix("/") ? path : "/\(path)"
                        tags.append(
                            externalTag(
                                src: normalized,
                                deferLoading: deferLoading,
                                isModule: isModule,
                                integrity: nil
                            )
                        )
                    }

                case .inline(let source, let isModule):
                    let safeBody = escapeScriptClose(source)
                    let digest = ContentDigest.sha256(Array(safeBody.utf8))
                    let b64 = String(decoding: Base64.encode(digest), as: UTF8.self)
                    inlineHashes.append("'sha256-\(b64)'")
                    let typeAttr = isModule ? " type=\"module\"" : ""
                    tags.append("<script\(typeAttr)>\(safeBody)</script>")
            }
        }

        return ResolvedPageScripts(
            scriptTagsHTML: tags.joined(),
            assets: assets,
            allowSelfScripts: allowSelf,
            inlineScriptHashes: inlineHashes
        )
    }

    static func fingerprintedPath(for rawPath: String, hash: String) -> String {
        let trimmed = rawPath.drop(while: { $0 == "/" })
        let base = trimmed.isEmpty ? "script.js" : String(trimmed)
        let prefixed = base.contains("/") ? base : "assets/js/\(base)"
        if prefixed.hasSuffix(".js") {
            let stem = String(prefixed.dropLast(3))
            return "\(stem).\(hash).js"
        }
        return "\(prefixed).\(hash).js"
    }

    private static func externalTag(
        src: String,
        deferLoading: Bool,
        isModule: Bool,
        integrity: String?
    ) -> String {
        var attrs = ["src=\"\(SEOArtifacts.escapeXML(src))\""]
        if isModule {
            attrs.append("type=\"module\"")
        } else if deferLoading {
            attrs.append("defer")
        }
        if let integrity {
            attrs.append("integrity=\"\(integrity)\"")
            attrs.append("crossorigin=\"anonymous\"")
        }
        return "<script \(attrs.joined(separator: " "))></script>"
    }

    private static func escapeScriptClose(_ value: String) -> String {
        var out = ""
        out.reserveCapacity(value.utf8.count)
        let lower = value.lowercased()
        var idx = value.startIndex
        while idx < value.endIndex {
            if lower[idx...].hasPrefix("</script") {
                out.append("<\\/")
                idx = value.index(idx, offsetBy: 2)
            } else {
                out.append(value[idx])
                idx = value.index(after: idx)
            }
        }
        return out
    }
}
