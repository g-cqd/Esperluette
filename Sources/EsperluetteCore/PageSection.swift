/// Strongly-typed sitemap and build section identifier.
public struct PageSection: Sendable, Hashable, ExpressibleByStringLiteral {
    public let rawValue: String

    public static let pages: Self = "pages"
    public static let archive: Self = "archive"
    public static let posts: Self = "posts"
    public static let error: Self = "error"

    public init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }

    public static func custom(_ name: String) -> Self {
        Self(name)
    }
}
