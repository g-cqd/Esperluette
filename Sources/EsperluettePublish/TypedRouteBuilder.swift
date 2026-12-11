public import EsperluetteCore

/// Shared compile-time parent-enforcing route builder protocol implemented by ``SiteRouteBuilder``
/// (`RequiredParent == NoParent`) and ``ChildRouteBuilder`` (`RequiredParent == Parent`).
public protocol TypedRouteBuilder: ArrayCombiningResultBuilder where ResultElement == SitePageEntry {
    associatedtype RequiredParent: PageParent
}

extension TypedRouteBuilder {
    public static func buildExpression<P: Page>(_ page: P) -> [SitePageEntry]
    where P.Parent == RequiredParent {
        SiteBuildContext.resolveCurrent(page)
    }

    public static func buildExpression<P: DynamicPage>(_ page: P) -> [SitePageEntry]
    where P.Parent == RequiredParent {
        SiteBuildContext.resolveCurrentDynamic(page)
    }

    public static func buildExpression<P: Page>(_ subtree: RouteSubtree<P>) -> [SitePageEntry]
    where P.Parent == RequiredParent {
        subtree.entries
    }

    public static func buildExpression(_ pages: Pages<RequiredParent>) -> [SitePageEntry] {
        pages.entries
    }
}
