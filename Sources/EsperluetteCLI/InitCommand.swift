internal import ArgumentParser
internal import Foundation

/// Scaffolds a minimal, production-ready Esperluette 0.2 static website (`~15` lines of `Site.swift`).
struct InitCommand: ParsableCommand {
    @Argument(help: "Project directory name (e.g. my-site).")
    var projectName: String

    @Option(name: [.short, .customLong("host")], help: "Production host name (e.g. example.com).")
    var hostName: String = "example.com"

    @Option(name: [.short, .customLong("locales")], help: "Comma-separated BCP 47 locale codes (e.g. en,fr).")
    var localeCodes: String = "en"

    static let configuration = CommandConfiguration(
        commandName: "init",
        abstract: "Scaffold a new Esperluette static website project."
    )

    func run() throws {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(projectName, isDirectory: true)
        let siteDir = root.appendingPathComponent("Sources/Site", isDirectory: true)
        guard !fm.fileExists(atPath: root.path) else {
            throw ValidationError("Directory '\(projectName)' already exists.")
        }
        try fm.createDirectory(at: siteDir, withIntermediateDirectories: true)
        let isMultilingual = parsedLocales().count > 1
        var files: [(String, String)] = [
            ("Package.swift", packageManifest(multilingual: isMultilingual)),
            ("Sources/Site/Site.swift", siteEntrypoint()),
            ("Sources/Site/HomePage.swift", homePageSource()),
            (".gitignore", ".build/\n.swiftpm/\ndist/\n.esperluette/cache/\n.esperluette/og-cache/\n")
        ]
        if isMultilingual {
            let resDir = siteDir.appendingPathComponent("Resources", isDirectory: true)
            try fm.createDirectory(at: resDir, withIntermediateDirectories: true)
            files.append(("Sources/Site/Resources/Localizable.xcstrings", starterCatalog()))
        }
        for (relPath, contents) in files {
            try contents.write(to: root.appendingPathComponent(relPath), atomically: true, encoding: .utf8)
        }
        print("Created Esperluette site in \(projectName)/. Run:\n  cd \(projectName) && swift run Site build")
    }

    private func parsedLocales() -> [String] {
        localeCodes.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func packageManifest(multilingual: Bool) -> String {
        let extra =
            multilingual
            ? """
            ,
                        resources: [.process("Resources/Localizable.xcstrings")],
                        plugins: [.plugin(name: "EsperluetteLocalizationPlugin", package: "Esperluette")]
            """
            : ""
        let defaultLoc = multilingual ? "\n    defaultLocalization: \"en\"," : ""
        return """
            // swift-tools-version: 6.4
            import PackageDescription

            let package = Package(
                name: "\(projectName)",\(defaultLoc)
                platforms: [.macOS("15.6")],
                dependencies: [
                    .package(url: "https://github.com/g-cqd/Esperluette.git", from: "0.5.0")
                ],
                targets: [
                    .executableTarget(
                        name: "Site",
                        dependencies: [.product(name: "Esperluette", package: "Esperluette")]\(extra)
                    )
                ]
            )
            """
    }

    private func starterCatalog() -> String {
        """
        {
          "sourceLanguage" : "en",
          "strings" : {
            "home.welcome" : {
              "localizations" : {
                "en" : { "stringUnit" : { "state" : "translated", "value" : "Welcome to \(projectName)." } }
              }
            }
          },
          "version" : "1.0"
        }
        """
    }

    private func siteEntrypoint() -> String {
        """
        import Esperluette

        @main
        struct MySite: Site {
            var configuration: SiteConfiguration {
                SiteConfiguration(
                    title: "\(projectName)",
                    summary: "Built with Esperluette.",
                    host: "\(hostName)",
                    locales: \(formatLocalesList(localeCodes)),
                    styleSheet: ThemeStyleSheet.base
                )
            }

            @SiteRouteBuilder
            func routes(in context: SiteBuildContext) throws -> [SitePageEntry] {
                HomePage()
            }
        }
        """
    }

    private func homePageSource() -> String {
        """
        import Esperluette

        @Page("/")
        struct HomePage {
            @Environment(\\.localeIdentifier) private var locale

            var metadata: PageMetadata {
                PageMetadata(title: "\(projectName)", description: "Built with Esperluette.")
            }

            var body: some View {
                SiteShell {
                    SiteBrandLink { "\(projectName)" }
                } content: {
                    h1("\(projectName)")
                    p("Hello from Esperluette (\\(locale.code)).")
                }
            }
        }
        """
    }

    private func formatLocalesList(_ raw: String) -> String {
        let exprs =
            raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { code in
                switch code {
                    case "en": ".english"
                    case "fr": ".french"
                    default: "LocaleIdentifier(\"\(code)\")"
                }
            }
        return exprs.isEmpty ? "[.english]" : "[\(exprs.joined(separator: ", "))]"
    }
}
