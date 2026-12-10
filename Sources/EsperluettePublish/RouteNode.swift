public import EsperluetteCore

/// Compile-time parent-checked route subtree mounting `Parent` and its nested descendants.
///
/// Children declared inside `RouteNode(parent) { ... }` are statically checked by ``ChildRouteBuilder``
/// to satisfy `Child.Parent == Parent`, and automatically receive `Parent`'s ``NavigationCrumb``
/// in their ``RouteContext/ancestors`` trail (as well as inheriting `Parent`'s aliases).
public struct RouteNode<Parent: Page>: Sendable {
    let entries: [SitePageEntry]

    public init(
        _ parent: Parent,
        @ChildRouteBuilder<Parent> children: () throws -> [SitePageEntry]
    ) rethrows {
        let parentEntries: [SitePageEntry]
        if let ctx = SiteBuildContext.current {
            parentEntries = ctx.page(parent)
        } else {
            let fallback = RouteContext(
                siteHost: "localhost",
                siteBaseURL: "https://localhost",
                path: Parent.routePath,
                basePath: Parent.routePath,
                pageTypeID: ObjectIdentifier(Parent.self)
            )
            parentEntries = [SitePageEntry(parent, route: fallback)]
        }

        let rawChildren = try children()
        let parentByLocale: [LocaleIdentifier: SitePageEntry] = Dictionary(
            uniqueKeysWithValues: parentEntries.map { ($0.route.locale, $0) }
        )
        let defaultParent = parentEntries.first
        let boundChildren: [SitePageEntry] = rawChildren.map { child in
            guard let resolvedParent = parentByLocale[child.route.locale] ?? defaultParent else {
                return child
            }
            let crumb = NavigationCrumb(
                path: resolvedParent.route.path,
                basePath: resolvedParent.route.basePath,
                title: resolvedParent.navigationTitle,
                isLocalized: resolvedParent.isLocalized,
                aliases: resolvedParent.aliases,
                pageTypeID: resolvedParent.route.pageTypeID
            )
            return child.withPrependedAncestor(crumb)
        }
        self.entries = parentEntries + boundChildren
    }
}
