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
                    SiteLink(to: GuidesIndexPage.self, classes: [ThemeClasses.button, ThemeClasses.buttonPrimary]) {
                        Text(.docsCtaGetStarted)
                    }
                    SiteLink(to: ArchitecturePage.self, classes: .class(ThemeClasses.button)) {
                        Text(.navArchitecture)
                    }
                }
                MarkdownView(Self.heroSnippet, classes: .class(DocsTheme.docsProse))
            }

            section(id: Anchor.guides.rawValue, classes: .class(DocsTheme.docsSection)) {
                h2 { Text(.homeSecGuides) }
                div(classes: .class(DocsTheme.docsGrid)) {
                    for doc in guides {
                        SiteLink(to: GuideRoute(slug: doc.slug), classes: .class(DocsTheme.docsCard)) {
                            span(doc.frontMatter.category, classes: .class(DocsTheme.docsCardEyebrow))
                            span(doc.frontMatter.title, classes: .class(DocsTheme.docsCardTitle))
                            span(doc.frontMatter.summary, classes: .class(DocsTheme.docsCardSummary))
                            span(classes: .class(DocsTheme.docsCardMeta)) {
                                Text(.docsReadMinutes(Int64(doc.readingMinutes)))
                            }
                        }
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
                            span("Opt-in tierless reactivity", classes: .class(DocsTheme.docsCardTitle))
                            p {
                                "Push-pull "
                                code("Signal")
                                " / "
                                code("Derived")
                                " graphs, keyed-LIS "
                                code("ReactiveForEach")
                                ", streaming SSR, "
                                code("Authorized<Cap>")
                                ", HLC sync, and binary WS frames."
                            }
                            .class(DocsTheme.docsCardSummary)
                        }
                    }
                }
            }
        }
    }
}
