public import EsperluetteCore

/// Compile-time parent-checked route subtree created by `ParentPage().children { ... }`.
///
/// Every child declared inside `.children { ... }` is statically enforced by ``ChildRouteBuilder``
/// to satisfy `Child.Parent == Parent`, and automatically receives `Parent`'s ``NavigationCrumb``
/// in its ``RouteContext/ancestors`` trail (as well as inheriting `Parent`'s aliases).
public struct RouteSubtree<Parent: Page>: Sendable {
    let entries: [SitePageEntry]

    init(parent: Parent, rawChildren: [SitePageEntry]) {
        let parentEntries = SiteBuildContext.resolveCurrent(parent)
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

extension Page {
    /// Mounts nested child pages beneath this page with compile-time parent checking
    /// (`Child.Parent == Self`) and automatic ancestor/alias propagation.
    public func children(
        @ChildRouteBuilder<Self> _ make: () throws -> [SitePageEntry]
    ) rethrows -> RouteSubtree<Self> {
        RouteSubtree(parent: self, rawChildren: try make())
    }
}
