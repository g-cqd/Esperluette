internal import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Typed HTML5 + `AemiCSS` shell with optional sticky progressive-blur masthead and skip link.
public struct SiteShell: View {
    @Environment(\.localeIdentifier) private var locale

    public let stickyHeader: Bool
    public let headerContent: HTMLFlow
    public let content: HTMLFlow

    public init(
        stickyHeader: Bool = true,
        @HTMLFlowBuilder header: () -> [HTMLTreeEntry],
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.stickyHeader = stickyHeader
        self.headerContent = HTMLFlow(header())
        self.content = HTMLFlow(content())
    }

    public var body: some View {
        let skipLabel = locale.languageCode == "fr" ? "Aller au contenu" : "Skip to content"
        div {
            a(href: "#main") { skipLabel }.class(ThemeClasses.skip).markdownSkip()
            if stickyHeader {
                header {
                    ProgressiveBlur.headerBackdrop()
                    div { headerContent }.class(ProgressiveBlur.mastheadInner)
                    ProgressiveBlur.headerStroke()
                }
                .class(ThemeClasses.masthead)
            } else {
                header {
                    div { headerContent }.class(ProgressiveBlur.mastheadInner)
                }
                .class(ThemeClasses.masthead, ProgressiveBlur.mastheadStatic)
            }
            main(id: "main") { content }
        }
        .class(ThemeClasses.page)
        .preference(
            key: HeadPreferenceKey.self,
            value: [
                .link(rel: "icon", href: "/favicon.svg", type: "image/svg+xml"),
                .link(rel: "icon", href: "/favicon.ico", sizes: "32x32"),
                .link(rel: "apple-touch-icon", href: "/apple-touch-icon.png"),
                .link(rel: "sitemap", href: "/sitemap.xml", type: "application/xml")
            ]
        )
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

    public init<A: PageAnchor>(
        anchor: A,
        title: HTMLTextValue,
        @HTMLFlowBuilder content: () -> [HTMLTreeEntry]
    ) {
        self.id = anchor.rawValue
        self.heading = title
        self.content = HTMLFlow(content())
    }

    public var body: some View {
        section {
            h2(heading, id: id)
            div { content }
        }
        .class(ThemeClasses.ledger)
        .ariaLabelledBy(id)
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
        div {
            ProgressiveBlur.railEdges()
            div {
                ul { items }.class(ThemeClasses.railTrack, ThemeClasses.plainList)
            }
            .class(ThemeClasses.rail)
            .role(.group)
            .ariaLabel(label)
            .tabIndex(0)
        }
        .class(ThemeClasses.railMask)
    }
}
