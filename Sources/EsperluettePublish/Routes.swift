public import EsperluetteCore

/// Declarative root route builder enforcing that only top-level pages (`Parent == NoParent`) or
/// top-level ``RouteSubtree`` hierarchies are mounted at the site root.
@resultBuilder
public enum Routes: TypedRouteBuilder {
    public typealias ResultElement = SitePageEntry
    public typealias RequiredParent = NoParent

    public static func buildExpression(_ entry: SitePageEntry) -> [SitePageEntry] { [entry] }
    public static func buildExpression(_ entries: [SitePageEntry]) -> [SitePageEntry] { entries }
}
