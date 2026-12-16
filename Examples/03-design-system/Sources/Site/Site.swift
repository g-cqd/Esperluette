internal import Esperluette

@main
struct DesignSystemSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Esperluette Design System",
            summary:
                "Demonstrating @Component, @Style, @Entry EnvironmentValues, SiteScrollRail, and SwiftUI-aligned HTML5 components.",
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
            description: "Reusable @Component views, @Entry component styling, and structural HTML5 DSL."
        )
    }

    var body: some View {
        SiteShell {
            SiteLink(to: HomePage.self) { "Design System" }
            nav {
                SiteNavLink(to: HomePage.self) { "Default Style" }
                SiteNavLink(to: MinimalDemoPage.self) { "Minimal Style" }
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
                        title: "Table + Switcher",
                        summary: "Zero-JS Scroll / Wide / Fit layout switcher with accessible horizontal scroll."
                    )
                }
            }

            Table(
                caption: "Component Capabilities",
                headers: ["Component", "HTML5 Output", "Zero-JS"],
                overflow: .switchable(id: "ds-matrix", defaultMode: .scroll),
                density: .compact,
                striped: true
            ) {
                TableRow {
                    TableCell { code("Table") }
                    TableCell { code("<table> + <caption> + <thead>/<tbody>/<tfoot>") }
                    TableCell("Yes (Scroll / Wide / Fit)", wrapping: .nowrap)
                }
                TableRow {
                    TableCell { code("DisclosureGroup") }
                    TableCell { code("<details name=...> + <summary>") }
                    TableCell("Yes (native accordion)", wrapping: .nowrap)
                }
                TableRow {
                    TableCell { code("LabeledList") }
                    TableCell { code("<dl> + <div><dt><dd></div>") }
                    TableCell("Yes", wrapping: .nowrap)
                }
            }

            DisclosureGroup("Inspect form & indicator primitives", group: "ds-extras") {
                GroupBox("Theme Controls") {
                    p {
                        Picker("Color mode", id: "ds-mode", name: "mode", selection: "auto") {
                            PickerOption("System", value: "auto")
                            PickerOption("Light", value: "light")
                            PickerOption("Dark", value: "dark")
                        }
                    }
                    p { ProgressView("CSS tree-shake ratio", value: 0.92, total: 1.0, id: "ds-prog") }
                    p {
                        Gauge("A11y score", value: 1.0, in: 0 ... 1, low: 0.7, high: 0.9, optimum: 1.0, id: "ds-gauge")
                    }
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
            SiteLink(to: HomePage.self) { "Design System" }
            nav {
                SiteNavLink(to: HomePage.self) { "Default Style" }
                SiteNavLink(to: MinimalDemoPage.self) { "Minimal Style" }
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
