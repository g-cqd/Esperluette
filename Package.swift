// swift-tools-version: 6.4
import CompilerPluginSupport
import Foundation
import PackageDescription

let strictSettings: [SwiftSetting] = [
    .swiftLanguageMode(.v6),
    .treatAllWarnings(as: .error),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("InternalImportsByDefault"),
    .enableUpcomingFeature("MemberImportVisibility")
]

let typeCheckBudgetMS = Context.environment["AEMI_TYPECHECK_BUDGET_MS"].flatMap { Int($0) } ?? 100
let timingWarningFlags: [SwiftSetting] = [
    .unsafeFlags([
        "-Xfrontend", "-warn-long-function-bodies=\(typeCheckBudgetMS)",
        "-Xfrontend", "-warn-long-expression-type-checking=\(typeCheckBudgetMS)"
    ])
]

let isDev = Context.environment["ESPERLUETTE_DEV"] != nil
let useLocalDeps = Context.environment["ESPERLUETTE_FAMILY_LOCAL_DEPS"] != nil

let kernelSettings: [SwiftSetting] =
    strictSettings + [.strictMemorySafety(), .enableExperimentalFeature("Lifetimes")]
    + (isDev ? timingWarningFlags : [])

let testSettings: [SwiftSetting] =
    strictSettings + [.unsafeFlags(["-enable-actor-data-race-checks"])]
    + (isDev ? timingWarningFlags : [])

func familyDependency(_ name: String, from version: Version) -> Package.Dependency {
    if let custom = Context.environment["\(name.uppercased())_LOCAL_PATH"], !custom.isEmpty {
        return .package(name: name, path: custom)
    }
    if useLocalDeps {
        return .package(name: name, path: "../\(name)")
    }
    return .package(url: "https://github.com/g-cqd/\(name).git", from: version)
}

var packageDependencies: [Package.Dependency] = [
    familyDependency("Aemi", from: "0.1.15"),
    familyDependency("AemiHTML", from: "0.1.7"),
    familyDependency("AemiCSS", from: "1.3.7"),
    familyDependency("AemiMarkdown", from: "0.3.3"),
    familyDependency("AemiJSON", from: "0.2.13"),
    familyDependency("AemiHMMML", from: "0.1.7"),
    familyDependency("AemiHTTP", from: "0.1.21"),
    familyDependency("AemiSearch", from: "0.2.9"),
    .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.8.2"),
    .package(url: "https://github.com/swiftlang/swift-syntax.git", "603.0.0" ..< "605.0.0")
]

if isDev {
    packageDependencies.append(.package(url: "https://github.com/ordo-one/benchmark", from: "1.38.0"))
}

let lintPlugins: [Target.PluginUsage] =
    isDev ? [.plugin(name: "LintBuild", package: "Aemi")] : []

let package = Package(
    name: "Esperluette",
    platforms: [.macOS(.v15), .iOS(.v18), .tvOS(.v18), .watchOS(.v11), .visionOS(.v2)],
    products: [
        .library(name: "EsperluetteCore", targets: ["EsperluetteCore"]),
        .library(name: "EsperluetteHTML", targets: ["EsperluetteHTML"]),
        .library(name: "EsperluetteLocalization", targets: ["EsperluetteLocalization"]),
        .library(name: "EsperluetteSVG", targets: ["EsperluetteSVG"]),
        .library(name: "EsperluetteAssets", targets: ["EsperluetteAssets"]),
        .library(name: "EsperluetteMarkdown", targets: ["EsperluetteMarkdown"]),
        .library(name: "EsperluettePublish", targets: ["EsperluettePublish"]),
        .library(name: "AmpersandCore", targets: ["AmpersandCore"]),
        .library(name: "Ampersand", targets: ["Ampersand"]),
        .library(name: "EsperluetteTheme", targets: ["EsperluetteTheme"]),
        .library(name: "Esperluette", targets: ["Esperluette"]),
        .executable(name: "esperluette", targets: ["EsperluetteCLI"]),
        .plugin(name: "EsperluetteLocalizationPlugin", targets: ["EsperluetteLocalizationPlugin"]),
        .plugin(name: "EsperluetteAssetPlugin", targets: ["EsperluetteAssetPlugin"])
    ],
    dependencies: packageDependencies,
    targets: [
        .target(
            name: "EsperluetteCore",
            dependencies: [
                .product(name: "AemiKernel", package: "Aemi")
            ],
            swiftSettings: kernelSettings,
            plugins: lintPlugins
        ),
        .target(
            name: "EsperluetteHTML",
            dependencies: [
                "EsperluetteCore",
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiHTML", package: "AemiHTML"),
                .product(name: "AemiXML", package: "AemiHTML"),
                .product(name: "AemiJSON", package: "AemiJSON"),
                .product(name: "AemiKernel", package: "Aemi"),
                .product(name: "AemiKernels", package: "Aemi"),
                .product(name: "AemiDigest", package: "Aemi")
            ],
            swiftSettings: kernelSettings,
            plugins: lintPlugins
        ),
        .target(
            name: "EsperluetteLocalization",
            dependencies: [
                "EsperluetteCore",
                "EsperluetteHTML",
                .product(name: "AemiJSON", package: "AemiJSON")
            ],
            swiftSettings: kernelSettings,
            plugins: lintPlugins
        ),
        .executableTarget(
            name: "EsperluetteStringGen",
            dependencies: [
                "EsperluetteLocalization",
                .product(name: "AemiIO", package: "Aemi")
            ],
            swiftSettings: strictSettings,
            plugins: lintPlugins
        ),
        .plugin(
            name: "EsperluetteLocalizationPlugin",
            capability: .buildTool(),
            dependencies: ["EsperluetteStringGen"]
        ),
        .target(
            name: "CEsperluetteKernels",
            publicHeadersPath: "include",
            cSettings: [.unsafeFlags(["-O3"], .when(configuration: .release))]
        ),
        .target(
            name: "EsperluetteSVG",
            dependencies: [
                "CEsperluetteKernels",
                .product(name: "AemiXML", package: "AemiHTML")
            ],
            swiftSettings: kernelSettings,
            plugins: lintPlugins
        ),
        .target(
            name: "EsperluetteAssets",
            dependencies: [
                "CEsperluetteKernels",
                "EsperluetteSVG",
                "EsperluetteCore",
                "EsperluetteHTML",
                .product(name: "AemiColor", package: "Aemi"),
                .product(name: "AemiDigest", package: "Aemi"),
                .product(name: "AemiIO", package: "Aemi"),
                .product(name: "AemiProcess", package: "Aemi"),
                .product(name: "HTTPCore", package: "AemiHTTP"),
                .product(name: "HTTPDeflate", package: "AemiHTTP"),
                .product(name: "HTTPZstd", package: "AemiHTTP")
            ],
            swiftSettings: kernelSettings,
            plugins: lintPlugins
        ),
        .target(
            name: "EsperluetteMarkdown",
            dependencies: [
                "EsperluetteCore",
                "EsperluetteHTML",
                "EsperluetteAssets",
                .product(name: "AemiLexers", package: "Aemi"),
                .product(name: "AemiMarkdown", package: "AemiMarkdown"),
                .product(name: "AemiMath", package: "AemiMarkdown")
            ],
            swiftSettings: kernelSettings,
            plugins: lintPlugins
        ),
        .target(
            name: "EsperluettePublish",
            dependencies: [
                "EsperluetteCore",
                "EsperluetteHTML",
                "EsperluetteLocalization",
                "EsperluetteSVG",
                "EsperluetteAssets",
                "AmpersandCore",
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiCSSLinter", package: "AemiCSS"),
                .product(name: "AemiCSSOptimizer", package: "AemiCSS"),
                .product(name: "AemiColor", package: "Aemi"),
                .product(name: "AemiDigest", package: "Aemi"),
                .product(name: "AemiFileSystem", package: "Aemi"),
                .product(name: "AemiIO", package: "Aemi"),
                .product(name: "AemiKernel", package: "Aemi"),
                .product(name: "AemiFrontMatter", package: "AemiHMMML"),
                .product(name: "AemiHTML", package: "AemiHTML"),
                .product(name: "AemiJSON", package: "AemiJSON"),
                .product(name: "AemiSearch", package: "AemiSearch"),
                .product(name: "AemiTOML", package: "AemiHMMML"),
                .product(name: "AemiYAML", package: "AemiHMMML"),
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ],
            resources: [.copy("Resources")],
            swiftSettings: kernelSettings,
            plugins: lintPlugins
        ),
        .target(
            name: "EsperluetteTheme",
            dependencies: [
                "EsperluetteCore",
                "EsperluetteHTML",
                "EsperluetteAssets",
                "EsperluetteMarkdown",
                "EsperluettePublish",
                "EsperluetteSVG",
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiJSON", package: "AemiJSON")
            ],
            swiftSettings: strictSettings,
            plugins: lintPlugins
        ),
        .macro(
            name: "EsperluetteMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
                .product(name: "AemiMacroSupport", package: "Aemi")
            ],
            swiftSettings: strictSettings
        ),
        .executableTarget(
            name: "EsperluetteCLI",
            dependencies: [
                "EsperluettePublish",
                "EsperluetteSVG",
                .product(name: "AemiFileSystem", package: "Aemi"),
                .product(name: "AemiKernel", package: "Aemi"),
                .product(name: "AemiJSON", package: "AemiJSON"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "HTTPServer", package: "AemiHTTP"),
                .product(name: "HTTPTransport", package: "AemiHTTP")
            ],
            swiftSettings: strictSettings,
            plugins: lintPlugins
        ),
        .target(
            name: "Esperluette",
            dependencies: [
                "AmpersandCore",
                "EsperluetteCore",
                "EsperluetteHTML",
                "EsperluetteLocalization",
                "EsperluetteSVG",
                "EsperluetteAssets",
                "EsperluetteMarkdown",
                "EsperluettePublish",
                "EsperluetteTheme",
                "EsperluetteMacros",
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiCSSLinter", package: "AemiCSS"),
                .product(name: "AemiCSSOptimizer", package: "AemiCSS"),
                .product(name: "AemiJSON", package: "AemiJSON")
            ],
            swiftSettings: strictSettings,
            plugins: lintPlugins
        ),
        .executableTarget(
            name: "EsperluetteAssetGen",
            dependencies: [
                .product(name: "AemiDigest", package: "Aemi")
            ],
            swiftSettings: strictSettings
        ),
        .plugin(
            name: "EsperluetteAssetPlugin",
            capability: .buildTool(),
            dependencies: ["EsperluetteAssetGen"]
        ),
        .target(
            name: "AmpersandCore",
            dependencies: [
                "EsperluetteCore",
                "EsperluetteHTML",
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiCSSOptimizer", package: "AemiCSS"),
                .product(name: "AemiDigest", package: "Aemi"),
                .product(name: "AemiHTML", package: "AemiHTML"),
                .product(name: "AemiJSON", package: "AemiJSON"),
                .product(name: "AemiKernel", package: "Aemi")
            ],
            resources: [.copy("Resources")],
            swiftSettings: strictSettings,
            plugins: lintPlugins
        ),
        .target(
            name: "Ampersand",
            dependencies: [
                "AmpersandCore",
                "EsperluetteCore",
                "EsperluetteHTML",
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiCSSOptimizer", package: "AemiCSS"),
                .product(name: "AemiDigest", package: "Aemi"),
                .product(name: "AemiHTML", package: "AemiHTML"),
                .product(name: "AemiJSON", package: "AemiJSON"),
                .product(name: "AemiKernel", package: "Aemi"),
                .product(name: "HTTPCore", package: "AemiHTTP"),
                .product(name: "HTTPServer", package: "AemiHTTP"),
                .product(name: "HTTPTransport", package: "AemiHTTP")
            ],
            swiftSettings: strictSettings,
            plugins: lintPlugins
        ),
        .testTarget(
            name: "AmpersandTests",
            dependencies: [
                "Ampersand",
                "EsperluetteCore",
                "EsperluetteHTML",
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiCSSOptimizer", package: "AemiCSS"),
                .product(name: "AemiHTML", package: "AemiHTML"),
                .product(name: "AemiJSON", package: "AemiJSON"),
                .product(name: "AemiTestKit", package: "Aemi"),
                .product(name: "HTTPCore", package: "AemiHTTP"),
                .product(name: "HTTPDeflate", package: "AemiHTTP"),
                .product(name: "HTTPServer", package: "AemiHTTP")
            ],
            swiftSettings: testSettings
        ),
        .testTarget(
            name: "EsperluetteTests",
            dependencies: [
                "AmpersandCore",
                "Esperluette",
                "EsperluetteCore",
                "EsperluetteHTML",
                "EsperluetteLocalization",
                "EsperluetteSVG",
                "EsperluetteAssets",
                "EsperluetteMarkdown",
                "EsperluettePublish",
                "EsperluetteTheme",
                .product(name: "AemiHTML", package: "AemiHTML"),
                .product(name: "AemiTestKit", package: "Aemi")
            ],
            swiftSettings: testSettings
        )
    ]
)

let aemiLockTargets: Set<String> = [
    "Ampersand", "AmpersandCore", "EsperluetteAssets", "EsperluetteCLI", "EsperluetteHTML", "EsperluettePublish",
    "EsperluetteSVG", "EsperluetteTests"
]
for target in package.targets where aemiLockTargets.contains(target.name) {
    let hasKernel = target.dependencies.contains {
        if case .productItem(name: "AemiKernel", _, _, _) = $0 { return true }
        if case .productItem(name: "Aemi", _, _, _) = $0 { return true }
        return false
    }
    if !hasKernel {
        target.dependencies.append(.product(name: "AemiKernel", package: "Aemi"))
    }
}
