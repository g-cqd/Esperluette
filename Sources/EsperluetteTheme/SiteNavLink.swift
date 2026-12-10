public import EsperluetteCore
public import EsperluetteHTML

/// Compile-time typed navigation link that automatically resolves its localized `href` and marks
/// `aria-current="page"` when the active route matches `Target` or descends from `Target`.
///
/// Root targets (`Target.routePath == "/"`) default to exact-match (`matchSubtree == false`) so
/// Home is not highlighted on every subpage; non-root sections default to subtree matching
/// (`matchSubtree == true`) so parent nav items stay highlighted on nested child pages.
public struct SiteNavLink<Target: Page>: HTMLPhrasingView {
    @Environment(\.route) private var route

    private let matchSubtree: Bool
    private let classes: ClassList
    private let ariaLabel: HTMLTextValue?
    private let content: HTMLInteractiveSafe

    public init(
        to _: Target.Type,
        matchSubtree: Bool? = nil,
        classes: ClassList = [],
        ariaLabel: HTMLTextValue? = nil,
        @HTMLInteractiveSafeBuilder content: () -> [HTMLTreeEntry]
    ) {
        let defaultSubtree = RoutePath.normalize(Target.routePath) != "/"
        self.matchSubtree = matchSubtree ?? defaultSubtree
        self.classes = classes
        self.ariaLabel = ariaLabel
        self.content = HTMLInteractiveSafe(content())
    }

    public var body: some View {
        let active = matchSubtree ? route.isInSubtree(of: Target.self) : route.isActive(Target.self)
        var node = a(href: route.href(Target.self), classes: classes) { content }
        if let ariaLabel { node = node.ariaLabel(ariaLabel) }
        if active { node = node.ariaCurrent(.page) }
        return HTMLFlow(node.entries)
    }
}
