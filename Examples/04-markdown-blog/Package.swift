// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "MarkdownBlogSite",
    platforms: [.macOS("15.6")],
    dependencies: [
        .package(path: "../..")
    ],
    targets: [
        .executableTarget(
            name: "Site",
            dependencies: [
                .product(name: "Esperluette", package: "Esperluette")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .treatAllWarnings(as: .error),
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("InternalImportsByDefault"),
                .enableUpcomingFeature("MemberImportVisibility")
            ]
        )
    ]
)
