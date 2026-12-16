internal import Esperluette
internal import Foundation

@main
struct BilingualStudioSite: Site {
    var configuration: SiteConfiguration {
        SiteConfiguration(
            title: "Atelier Nord",
            summary: "Bilingual EN/FR Swift studio demonstrating localization, caching, OG cards, and Agent Discovery.",
            host: "studio.example.com",
            locales: [.english, .french],
            styleSheet: StudioTheme.styleSheet
        ) {
            $0.hosting = .cloudflarePages
            $0.features.optimizeSVGs = true
            $0.agentDiscovery = AgentDiscoveryConfig {
                $0.skills = [
                    AgentSkillSpec(
                        name: "studio-overview",
                        description: "Studio mission and product catalog in English and French.",
                        markdown:
                            "# Atelier Nord\n\nIndependent Swift studio crafting native tools for Apple platforms.\n"
                    )
                ]
            }
        }
    }

    func routes(in context: SiteBuildContext) throws -> [SitePageEntry] {
        let apps = try context.loadJSON([StudioApp].self, from: "data/catalog.json")
        let heroLQIP = LQIPPlaceholder.fromImage(atPath: context.path("assets/hero.svg"))

        StudioHomePage(apps: apps, heroLQIP: heroLQIP)
        StudioProjectsPage(apps: apps)
        ContactPage()
    }

    func artifacts(in _: SiteBuildContext) throws -> [SiteArtifact] {
        let brand = OpenGraphBrand(bold: "atelier", light: "nord", host: "studio.example.com")
        SiteArtifact.openGraph([
            OpenGraphCardSpec(
                outputPath: "assets/og/home-en.png",
                brand: brand,
                eyebrow: "Swift Studio",
                title: "Quiet native tools.",
                subtitle: "Fast apps for Apple platforms.",
                footer: "studio.example.com"
            ),
            OpenGraphCardSpec(
                outputPath: "assets/og/home-fr.png",
                brand: brand,
                eyebrow: "Studio Swift",
                title: "Des outils natifs et sobres.",
                subtitle: "Des apps rapides pour les plateformes Apple.",
                footer: "studio.example.com/fr"
            )
        ])
    }
}

@Page("/")
struct StudioHomePage: Page {
    let apps: [StudioApp]
    let heroLQIP: LQIPPlaceholder?
    @Environment(\.localeIdentifier) private var locale

    var metadata: PageMetadata {
        let lang = locale.languageCode == "fr" ? "fr" : "en"
        return PageMetadata(
            title: "Atelier Nord",
            description: .localized(.homeLede),
            openGraphImage: "https://studio.example.com/assets/og/home-\(lang).png"
        )
    }

    var body: some View {
        SiteShell {
            StudioHeader()
        } content: {
            h1 { Text(.homeHeadline) }
            p { Text(.homeLede) }.class(StudioTokens.lede)
            Figure(caption: "Atelier Nord — native Swift tools for Apple platforms.") {
                ResponsiveImage(
                    src: "/assets/hero.svg",
                    alt: "Atelier Nord geometric studio emblem",
                    width: 640,
                    height: 240,
                    options: .init(
                        loading: .eager,
                        fetchPriority: .high,
                        lqip: heroLQIP
                    )
                )
            }
            p { Text(.projectsCount(Int64(apps.count))) }
            ul {
                for app in apps {
                    li {
                        p {
                            app.category
                            " · "
                            Text(app.stars, format: .number)
                            " ★"
                        }
                        .class(StudioTokens.appMeta)
                        h2(app.name)
                        p(app.summary(for: locale))
                    }
                    .class(StudioTokens.appCard)
                }
            }
            .class(StudioTokens.appGrid, ThemeClasses.plainList)
            StudioFooter()
        }
    }
}

@Page("/projects")
struct StudioProjectsPage {
    let apps: [StudioApp]
    @Environment(\.localeIdentifier) private var locale

    var metadata: PageMetadata {
        PageMetadata(
            title: "\(String.localized(.navProjects)) · Atelier Nord",
            description: .localized(.homeLede)
        )
    }

    var body: some View {
        SiteShell {
            StudioHeader()
        } content: {
            h1 { Text(.navProjects) }
            p { Text(.projectsCount(Int64(apps.count))) }.class(StudioTokens.lede)
            Table(
                headers: ["App", "Category", "Stars", "Summary"],
                overflow: .switchable(id: "studio-catalog", defaultMode: .scroll),
                density: .compact,
                scrollLabel: "Studio catalog"
            ) {
                for app in apps {
                    TableRow {
                        TableCell { strong(app.name) }
                        TableCell(app.category, wrapping: .nowrap)
                        TableCell(alignment: .trailing, wrapping: .nowrap) {
                            Text(app.stars, format: .number)
                        }
                        TableCell(app.summary(for: locale))
                    }
                }
            }
            StudioFooter()
        }
    }
}

@Page("/contact", section: "pages")
struct ContactPage {
    var metadata: PageMetadata {
        PageMetadata(
            title: "Contact · Atelier Nord",
            description: .localized(.contactIntro)
        )
    }

    var body: some View {
        SiteShell {
            StudioHeader()
        } content: {
            h1 { Text(.navContact) }
            p { Text(.contactIntro) }.class(StudioTokens.lede)
            p {
                ObfuscatedText(
                    "hello@studio.example.com",
                    ariaLabel: "Email Atelier Nord",
                    href: "mailto:hello@studio.example.com"
                )
            }
            StudioFooter()
        }
    }
}
