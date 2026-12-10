/// Policy governing how external and cross-domain links are decorated during rendering.
public struct ExternalLinkPolicy: Sendable, Hashable {
    /// Opens links targeting a different host than `RouteContext.siteHost` in a new tab with
    /// `rel="noopener noreferrer"` (preserving existing `rel` tokens such as `me`).
    public let openInNewTab: Bool

    public init(openInNewTab: Bool = true) {
        self.openInNewTab = openInNewTab
    }

    public static let strict = ExternalLinkPolicy(openInNewTab: true)

    /// Returns `true` when `href` specifies an HTTP(S) or protocol-relative (`//`) host different from `siteHost`.
    public static func isExternal(href: String, siteHost: String) -> Bool {
        let lower = href.lowercased()
        let remainder: Substring
        if lower.hasPrefix("https://") {
            remainder = lower.dropFirst(8)
        } else if lower.hasPrefix("http://") {
            remainder = lower.dropFirst(7)
        } else if lower.hasPrefix("//") {
            remainder = lower.dropFirst(2)
        } else {
            return false
        }
        let authority = remainder.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        let host = authority.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
        return !host.isEmpty && host != siteHost.lowercased()
    }
}

private enum ExternalLinkPolicyKey: EnvironmentKey {
    static let defaultValue = ExternalLinkPolicy.strict
}

extension EnvironmentValues {
    public var externalLinkPolicy: ExternalLinkPolicy {
        get { self[ExternalLinkPolicyKey.self] }
        set { self[ExternalLinkPolicyKey.self] = newValue }
    }
}
