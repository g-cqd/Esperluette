// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "AmpersandReactiveBoard",
    platforms: [.macOS("15.6")],
    dependencies: [
        .package(name: "Esperluette", path: "../.."),
        .package(url: "https://github.com/g-cqd/AemiHTTP.git", from: "0.1.6")
    ],
    targets: [
        .executableTarget(
            name: "App",
            dependencies: [
                .product(name: "Ampersand", package: "Esperluette"),
                .product(name: "Esperluette", package: "Esperluette"),
                .product(name: "HTTPCore", package: "AemiHTTP"),
                .product(name: "HTTPServer", package: "AemiHTTP"),
                .product(name: "HTTPTransport", package: "AemiHTTP")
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
