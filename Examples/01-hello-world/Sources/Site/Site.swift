internal import Esperluette

@main
struct HelloWorldSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Hello Esperluette",
            summary: "The simplest possible static site built with Esperluette.",
            host: "hello.example.com",
            styleSheet: ThemeStyleSheet.base
        )
    }

    func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
        HomePage()
    }
}

@Page("/")
struct HomePage {
    var metadata: PageMetadata {
        PageMetadata(
            title: "Hello Esperluette",
            description: "The simplest possible static site built with Esperluette."
        )
    }

    var body: some View {
        SiteShell {
            SiteLink(to: HomePage.self) { "Hello Esperluette" }
        } content: {
            HeadingGroup(
                "Hello, world.",
                level: 1,
                eyebrow: "01 · Hello World",
                subtitle: "One Swift file — HTML5, typed CSS, sitemap.xml, robots.txt, llms.txt, and Markdown twins."
            )

            LabeledList(style: .horizontal) {
                LabeledContent("HTML DSL", value: "SwiftUI-aligned, WHATWG-validated")
                LabeledContent("CSS Engine", value: "AemiCSS with automatic tree-shaking")
                LabeledContent("JavaScript", value: "0 B static default (strict CSP)")
            }

            DisclosureGroup("What is generated on build?") {
                p(
                    "Running `swift run Site build` writes `index.html`, `index.md`, `sitemap.xml`, `robots.txt`, and `llms.txt` with zero configuration."
                )
            }

            p {
                "Next step: explore "
                a("02-personal-card", href: "https://github.com/g-cqd/Esperluette")
                " to add multiple pages, @Environment routing, and typed AemiCSS styles."
            }
        }
    }
}
