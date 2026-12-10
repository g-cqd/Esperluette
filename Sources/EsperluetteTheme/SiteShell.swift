internal import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Typed HTML5 + `AemiCSS` shell replacing the legacy `PageShell` for v2 sites.
public struct SiteShell: ScopedView {
    public let stickyHeader: Bool
    public let header: HTMLFlow
    public let content: HTMLFlow

    public init(
        stickyHeader: Bool = true,
        @HTMLFlowBuilder header: () -> [HTMLTreeEntry],
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.stickyHeader = stickyHeader
        self.header = HTMLFlow(header())
        self.content = HTMLFlow(content())
    }

    public func body(in scope: RenderScope) -> some View {
        let skipLabel = scope.effectiveLocaleIdentifier.languageCode == "fr" ? "Aller au contenu" : "Skip to content"
        return HTMLFlow.div(classes: .class(ThemeClasses.page)) {
            HTMLFlow.a(href: "#main", classes: .class(ThemeClasses.skip), .data("markdown", "skip")) { skipLabel }
            if stickyHeader {
                HTMLFlow.header(classes: .class(ThemeClasses.masthead)) {
                    ProgressiveBlur.headerBackdrop()
                    HTMLFlow.div(classes: .class(ProgressiveBlur.mastheadInner)) { header }
                    ProgressiveBlur.headerStroke()
                }
            } else {
                HTMLFlow.header(
                    classes: ClassList([.cssClass(ThemeClasses.masthead), .cssClass(ProgressiveBlur.mastheadStatic)])
                ) {
                    HTMLFlow.div(classes: .class(ProgressiveBlur.mastheadInner)) { header }
                }
            }
            HTMLFlow.main(id: "main") { content }
        }
    }
}

/// Typed HTML5 + `AemiCSS` 2-column Ledger section.
public struct SiteLedgerSection: View {
    public let id: String
    public let heading: HTMLTextValue
    public let content: HTMLFlow

    public init(id: String, title: HTMLTextValue, @HTMLFlowBuilder content: () -> [HTMLTreeEntry]) {
        self.id = id
        self.heading = title
        self.content = HTMLFlow(content())
    }

    public var body: some View {
        HTMLFlow.section(classes: .class(ThemeClasses.ledger), .aria(.labelledby, .verbatim(id))) {
            HTMLFlow.h2(id: id) { HTMLPhrasing([.text(heading)]) }
            HTMLFlow.div { content }
        }
    }
}

/// Typed HTML5 + `AemiCSS` bleeding horizontal scroll rail (Firefox APZ safe, with
/// smoothstep progressive-blur + alpha edge fades).
public struct SiteScrollRail: View {
    public let label: HTMLTextValue
    public let items: HTMLListItems

    public init(label: HTMLTextValue, @HTMLListBuilder items: () -> [HTMLTreeEntry]) {
        self.label = label
        self.items = HTMLListItems(items())
    }

    public var body: some View {
        HTMLFlow.div(classes: .class(ThemeClasses.railMask)) {
            ProgressiveBlur.railEdges()
            HTMLFlow.div(
                classes: .class(ThemeClasses.rail),
                .role(.group),
                .aria(.label, label),
                .tabIndex(0)
            ) {
                HTMLFlow.ul(
                    classes: ClassList([.cssClass(ThemeClasses.railTrack), .cssClass(ThemeClasses.plainList)])
                ) { items }
            }
        }
    }
}
