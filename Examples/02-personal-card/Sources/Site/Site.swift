internal import Esperluette

@main
struct PersonalCardSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Ada Lovelace",
            summary: "Personal website demonstrating multi-page routing, @Environment, and typed AemiCSS.",
            host: "card.example.com",
            styleSheet: CardTheme.styleSheet
        )
    }

    func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
        HomePage()
        AboutPage()
        NotFoundPage()
    }
}

@Page("/")
struct HomePage {
    var metadata: PageMetadata {
        PageMetadata(title: "Ada Lovelace", description: "Notes on computing and analytical engines.")
    }

    var body: some View {
        SiteShell {
            SiteHeader()
        } content: {
            HeadingGroup(
                "Ada Lovelace",
                level: 1,
                subtitle: "Mathematician and writer working on symbolic computation and clear interfaces."
            )

            SiteLedgerSection(id: "selected-work", title: "Selected Work") {
                Table(
                    headers: ["Title", "Kind", "Year"],
                    overflow: .scroll,
                    density: .compact,
                    scrollLabel: "Selected publications"
                ) {
                    TableRow {
                        TableCell { SiteLink(to: AboutPage.self) { "Note G — Bernoulli Numbers" } }
                        TableCell("Algorithmic Note")
                        TableCell("1843", alignment: .trailing, wrapping: .nowrap)
                    }
                    TableRow {
                        TableCell { SiteLink(to: AboutPage.self) { "Analytical Engine Sketch" } }
                        TableCell("Translation & Commentary")
                        TableCell("1842", alignment: .trailing, wrapping: .nowrap)
                    }
                }
            }
            SiteFooter()
        }
    }
}

@Page("/about")
struct AboutPage {
    var metadata: PageMetadata {
        PageMetadata(title: "About · Ada Lovelace", description: "Background and contact details.")
    }

    var body: some View {
        SiteShell {
            SiteHeader()
        } content: {
            h1("About")
            p(
                "Every CSS rule on this site is typed in Swift via AemiCSS, pruned to what is rendered, and compacted in release builds."
            )
            .class(CardTokens.lede)

            LabeledList(style: .horizontal) {
                LabeledContent("Location", value: "London")
                LabeledContent("Focus", value: "Symbolic computation, notation & clarity")
                LabeledContent("Built With") { code("Esperluette 0.11 + AemiCSS") }
            }

            p {
                SiteLink(to: HomePage.self) { "Back home" }
            }
            SiteFooter()
        }
    }
}

@Page(error: .notFound)
struct NotFoundPage {
    var metadata: PageMetadata {
        PageMetadata(title: "404 · Ada Lovelace", description: "Page not found.")
    }

    var body: some View {
        SiteShell {
            SiteHeader()
        } content: {
            h1("404")
            p("That page could not be found.").class(CardTokens.lede)
            p { SiteLink(to: HomePage.self) { "Return home" } }
            SiteFooter()
        }
    }
}
