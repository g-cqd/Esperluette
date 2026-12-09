/// Policy governing how external and cross-domain links are decorated during rendering.
public struct ExternalLinkPolicy: Sendable, Hashable {
    /// Opens links targeting a different host than `RouteContext.siteHost` in a new tab with
    /// `rel="noopener noreferrer"` (preserving existing `rel` tokens such as `me`).
    public let openInNewTab: Bool

    public init(openInNewTab: Bool = true) {
        self.openInNewTab = openInNewTab
    }

    public static let strict = ExternalLinkPolicy(openInNewTab: true)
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
