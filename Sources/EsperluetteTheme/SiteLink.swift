public import EsperluetteCore
public import EsperluetteHTML

/// Compile-time typed internal `<a>` link resolving its `href` from `@Environment(\.route)`
/// against a ``Page`` type (with optional compile-time ``PageAnchor``) or any ``SiteRoute``.
public struct SiteLink: HTMLPhrasingView {
    @Environment(\.route) private var route

    private let resolveHref: @Sendable (RouteContext) -> String
    private let classes: ClassList
    private let ariaLabel: HTMLTextValue?
    private let content: HTMLInteractiveSafe

    public init<P: Page>(
        to page: P.Type,
        anchor: P.Anchor? = nil,
        locale: LocaleIdentifier? = nil,
        classes: ClassList = [],
        ariaLabel: HTMLTextValue? = nil,
        @HTMLInteractiveSafeBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.resolveHref = { ctx in
            if let anchor { return ctx.href(page, anchor: anchor, locale: locale) }
            return ctx.href(page, locale: locale)
        }
        self.classes = classes
        self.ariaLabel = ariaLabel
        self.content = HTMLInteractiveSafe(content())
    }

    public init<R: SiteRoute>(
        to destination: R,
        locale: LocaleIdentifier? = nil,
        classes: ClassList = [],
        ariaLabel: HTMLTextValue? = nil,
        @HTMLInteractiveSafeBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.resolveHref = { $0.href(destination, locale: locale) }
        self.classes = classes
        self.ariaLabel = ariaLabel
        self.content = HTMLInteractiveSafe(content())
    }

    public var body: some View {
        var node = a(href: resolveHref(route), classes: classes) { content }
        if let ariaLabel { node = node.ariaLabel(ariaLabel) }
        return HTMLFlow(node.entries)
    }
}
