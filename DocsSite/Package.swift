// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "EsperluetteDocsSite",
    defaultLocalization: "en",
    platforms: [.macOS("15.6")],
    dependencies: [
        .package(name: "Esperluette", path: "..")
    ],
    targets: [
        .executableTarget(
            name: "Site",
            dependencies: [
                .product(name: "Esperluette", package: "Esperluette")
            ],
            resources: [
                .process("Resources/Localizable.xcstrings")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .treatAllWarnings(as: .error),
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("InternalImportsByDefault"),
                .enableUpcomingFeature("MemberImportVisibility")
            ],
            plugins: [
                .plugin(name: "EsperluetteLocalizationPlugin", package: "Esperluette")
            ]
        )
    ]
)
