internal import Esperluette

@Page("/")
struct HomePage: Page {
    enum Anchor: String, PageAnchor {
        case quickstart
        case guides
        case pillars
    }

    @Store(GuidesStore.self) private var guides

    private static let heroSnippet = """
        ```swift
        @main
        struct DocsSite: Site {
            @Stores var stores: [SiteStoreRegistration] {
                GuidesStore.self
            }

            @Routes
            func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
                HomePage()
                GuidesIndexPage()
                    .children {
                        Pages(from: GuidesStore.self) { GuideDetailPage(document: $0) }
                    }
                NotFoundPage()
            }
        }
        ```
        """

    var metadata: PageMetadata {
        PageMetadata(title: .metaHomeTitle, description: .metaHomeDescription)
    }

    var body: some View {
        DocsLayout(showSidebar: false) {
            section(classes: .class(DocsTheme.docsHero)) {
                span { Text(.docsEyebrow) }.class(DocsTheme.docsEyebrow)
                h1("Esperluette")
                p { Text(.homeHeroLede) }.class(DocsTheme.docsLede)
                div(classes: .class(DocsTheme.docsHeroActions)) {
                    if let first = guides.first {
                        SiteLink(
                            to: GuideRoute(slug: first.slug),
                            classes: [ThemeClasses.button, ThemeClasses.buttonPrimary]
                        ) {
                            Text(.docsCtaGetStarted)
                        }
                    } else {
                        SiteLink(to: GuidesIndexPage.self, classes: [ThemeClasses.button, ThemeClasses.buttonPrimary]) {
                            Text(.docsCtaGetStarted)
                        }
                    }
                    SiteLink(to: MarkupShowcasePage.self, classes: .class(ThemeClasses.button)) {
                        "Components Showcase"
                    }
                    SiteLink(to: ArchitecturePage.self, classes: .class(ThemeClasses.button)) {
                        Text(.navArchitecture)
                    }
                }
                MarkdownView(Self.heroSnippet, classes: .class(DocsTheme.docsProse))
            }

            section(id: Anchor.guides.rawValue, classes: .class(DocsTheme.docsSection)) {
                h2("Start Learning")
                div(classes: .class(DocsTheme.docsGrid)) {
                    if let first = guides.first {
                        SiteLink(to: GuideRoute(slug: first.slug), classes: .class(DocsTheme.docsCard)) {
                            span("01 · START", classes: .class(DocsTheme.docsCardEyebrow))
                            span(first.frontMatter.title, classes: .class(DocsTheme.docsCardTitle))
                            span(first.frontMatter.summary, classes: .class(DocsTheme.docsCardSummary))
                            span(classes: .class(DocsTheme.docsCardMeta)) {
                                Text(.docsReadMinutes(Int64(first.readingMinutes)))
                            }
                        }
                    }
                    SiteLink(to: GuidesIndexPage.self, classes: .class(DocsTheme.docsCard)) {
                        span("02 · GUIDES", classes: .class(DocsTheme.docsCardEyebrow))
                        span("Static Sites & Ampersand", classes: .class(DocsTheme.docsCardTitle))
                        span(
                            "Step-by-step progression from typed routing, stores, and AemiCSS to reactive Ampersand apps.",
                            classes: .class(DocsTheme.docsCardSummary)
                        )
                        span("\(guides.count) structured guides", classes: .class(DocsTheme.docsCardMeta))
                    }
                    SiteLink(to: MarkupShowcasePage.self, classes: .class(DocsTheme.docsCard)) {
                        span("03 · COMPONENTS", classes: .class(DocsTheme.docsCardEyebrow))
                        span("HTML5 DSL & Table Overflow", classes: .class(DocsTheme.docsCardTitle))
                        span(
                            "Live code-and-rendering specimens for Table (Scroll/Wide/Fit switcher), DisclosureGroup, ScrollView, Picker, and more.",
                            classes: .class(DocsTheme.docsCardSummary)
                        )
                        span("Zero-JS interactive specimens", classes: .class(DocsTheme.docsCardMeta))
                    }
                    SiteLink(to: ArchitecturePage.self, classes: .class(DocsTheme.docsCard)) {
                        span("04 · INTERNALS", classes: .class(DocsTheme.docsCardEyebrow))
                        span("Architecture & Pipeline", classes: .class(DocsTheme.docsCardTitle))
                        span(
                            "Module graph, single-pass HTML rendering, AemiCSS optimizer, and static auditing gates.",
                            classes: .class(DocsTheme.docsCardSummary)
                        )
                        span("11-module architecture", classes: .class(DocsTheme.docsCardMeta))
                    }
                }
            }

            section(id: Anchor.pillars.rawValue, classes: .class(DocsTheme.docsSection)) {
                div(classes: .class(DocsTheme.docsRailHead)) {
                    h2 { Text(.homeSecPillars) }
                }
                SiteScrollRail(label: .localized(.homeSecPillars)) {
                    li {
                        div(classes: .class(DocsTheme.docsRailCard)) {
                            span("ROUTING", classes: .class(DocsTheme.docsCardEyebrow))
                            span("Compile-time navigation", classes: .class(DocsTheme.docsCardTitle))
                            p {
                                code("@Page")
                                ", "
                                code(".children")
                                ", "
                                code("Pages(from:)")
                                ", "
                                code("SiteLink")
                                ", and "
                                code("RouteAliasGenerator")
                                " checked by Swift 6.4."
                            }
                            .class(DocsTheme.docsCardSummary)
                        }
                    }
                    li {
                        div(classes: .class(DocsTheme.docsRailCard)) {
                            span("DATA", classes: .class(DocsTheme.docsCardEyebrow))
                            span("Protocol-first stores", classes: .class(DocsTheme.docsCardTitle))
                            p {
                                code("DataProvider")
                                " over "
                                code("AemiFrontMatter")
                                ", "
                                code("AemiJSON")
                                ", and "
                                code("AemiHTTP")
                                " with "
                                code("@Store")
                                " injection."
                            }
                            .class(DocsTheme.docsCardSummary)
                        }
                    }
                    li {
                        div(classes: .class(DocsTheme.docsRailCard)) {
                            span("STYLING", classes: .class(DocsTheme.docsCardEyebrow))
                            span("Typed AemiCSS", classes: .class(DocsTheme.docsCardTitle))
                            p {
                                "Progressive blur mastheads, "
                                code("corner-shape: squircle")
                                ", "
                                code("oklab")
                                " hover pills, and dead-rule pruning."
                            }
                            .class(DocsTheme.docsCardSummary)
                        }
                    }
                    li {
                        div(classes: .class(DocsTheme.docsRailCard)) {
                            span("SECURITY", classes: .class(DocsTheme.docsCardEyebrow))
                            span("Zero-JS by default", classes: .class(DocsTheme.docsCardTitle))
                            p {
                                "Global "
                                code("script-src 'none'")
                                " with opt-in per-route "
                                code("SiteScript")
                                ", SRI, and W3C/WCAG auditing."
                            }
                            .class(DocsTheme.docsCardSummary)
                        }
                    }
                    li {
                        div(classes: .class(DocsTheme.docsRailCard)) {
                            span("AMPERSAND", classes: .class(DocsTheme.docsCardEyebrow))
                            span("Opt-in live UI", classes: .class(DocsTheme.docsCardTitle))
                            p {
                                "Live "
                                code("Signal")
                                " / "
                                code("Derived")
                                " state, keyed lists, streaming HTML, "
                                code("Authorized<Cap>")
                                ", offline sync, and binary WebSockets in a 3.7 KB kernel."
                            }
                            .class(DocsTheme.docsCardSummary)
                        }
                    }
                }
            }
        }
    }
}
