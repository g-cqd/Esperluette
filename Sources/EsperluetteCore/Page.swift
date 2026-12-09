/// Metadata describing an emitted HTML document's `<head>` properties.
public struct PageMetadata: Sendable, Hashable {
    public let title: String
    public let description: String
    public let canonicalPath: String?
    public let openGraphType: String
    public let openGraphImage: String?
    public let robots: String?

    public init(
        title: String,
        description: String,
        canonicalPath: String? = nil,
        openGraphType: String = "website",
        openGraphImage: String? = nil,
        robots: String? = nil
    ) {
        self.title = title
        self.description = description
        self.canonicalPath = canonicalPath
        self.openGraphType = openGraphType
        self.openGraphImage = openGraphImage
        self.robots = robots
    }
}

/// A routable static page in an Esperluette site.
public protocol Page: Sendable {
    associatedtype Body: View

    /// Normalized path relative to the site root (e.g. `"/"`, `"/cv"`, `"/archive"`).
    static var routePath: String { get }

    var metadata: PageMetadata { get }

    @ViewBuilder
    var body: Body { get }
}

/// An extra `<head>` element contributed upward by any view via ``HeadPreferenceKey``.
public enum HeadContribution: Sendable, Hashable {
    case meta(name: String, content: String)
    case link(rel: String, href: String, type: String? = nil, hreflang: String? = nil)
    case jsonLD(String)
}

/// Upward preference key collecting `<head>` contributions from anywhere in the view tree.
public enum HeadPreferenceKey: ArrayPreferenceKey {
    public typealias Element = HeadContribution
}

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
