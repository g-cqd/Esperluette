internal import Esperluette

@main
struct DesignSystemSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Esperluette Design System",
            summary: "Demonstrating @Component, @Style, @Entry EnvironmentValues, and SiteScrollRail.",
            host: "design.example.com",
            styleSheet: ThemeStyleSheet.base
        )
    }

    func routes(in _: SiteBuildContext) throws -> [SitePageEntry] {
        HomePage()
        MinimalDemoPage()
    }
}

@Page("/")
struct HomePage {
    var metadata: PageMetadata {
        PageMetadata(
            title: "Design System · Esperluette",
            description: "Reusable @Component views and SwiftUI-style @Entry component styling."
        )
    }

    var body: some View {
        SiteShell {
            a("Design System", href: "/")
            nav {
                a("Default Style", href: "/").ariaCurrent(.page)
                a("Minimal Style", href: "/minimal")
            }
            .ariaLabel("Theme demos")
        } content: {
            h1("Composable Components")
            p(
                "Each component below owns its own AemiCSS stylesheet via @Component and @Style — only rendered styles ship in the built CSS."
            )

            Callout(
                tone: .tip,
                title: "Zero-config style collection",
                message: "DefaultCalloutStyle is active by default via @Entry var calloutStyle."
            )

            Callout(
                tone: .note,
                title: "Per-subtree override",
                message: "This second callout switches to MinimalCalloutStyle for just one subtree via .environment()."
            )
            .environment(\.calloutStyle, AnyComponentStyle(MinimalCalloutStyle()))

            SiteScrollRail(label: "Primitives") {
                li {
                    FeatureCard(
                        eyebrow: "Macro",
                        title: "@Component",
                        summary: "Synthesizes scoped CSS classes and auto-collects @Style sheets."
                    )
                }
                li {
                    FeatureCard(
                        eyebrow: "Environment",
                        title: "@Entry",
                        summary: "Injects typed styles or themes down any view subtree."
                    )
                }
                li {
                    FeatureCard(
                        eyebrow: "Layout",
                        title: "SiteScrollRail",
                        summary: "Progressive-blur horizontal card rail with zero JavaScript."
                    )
                }
            }
        }
    }
}

@Page("/minimal")
struct MinimalDemoPage {
    var metadata: PageMetadata {
        PageMetadata(
            title: "Minimal Style · Esperluette",
            description: "The same Callout view rendered with MinimalCalloutStyle."
        )
    }

    var body: some View {
        SiteShell {
            a("Design System", href: "/")
            nav {
                a("Default Style", href: "/")
                a("Minimal Style", href: "/minimal").ariaCurrent(.page)
            }
            .ariaLabel("Theme demos")
        } content: {
            h1("Minimal Callout Style")
            Callout(
                tone: .warning,
                title: "Tree-shaken styles",
                message:
                    "Because DefaultCalloutStyle is never rendered on this page, its CSS rules are pruned automatically."
            )
        }
        .environment(\.calloutStyle, AnyComponentStyle(MinimalCalloutStyle()))
    }
}
