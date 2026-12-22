// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "AmpersandLiveBoard",
    platforms: [.macOS("15.6")],
    dependencies: [
        .package(name: "Esperluette", path: "../.."),
        .package(url: "https://github.com/g-cqd/AemiCSS.git", from: "1.3.6"),
        .package(url: "https://github.com/g-cqd/AemiHTTP.git", from: "0.1.19"),
        .package(url: "https://github.com/g-cqd/AemiJSON.git", from: "0.2.12")
    ],
    targets: [
        .executableTarget(
            name: "App",
            dependencies: [
                .product(name: "Ampersand", package: "Esperluette"),
                .product(name: "EsperluetteCore", package: "Esperluette"),
                .product(name: "EsperluetteHTML", package: "Esperluette"),
                .product(name: "EsperluetteTheme", package: "Esperluette"),
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiJSON", package: "AemiJSON"),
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
