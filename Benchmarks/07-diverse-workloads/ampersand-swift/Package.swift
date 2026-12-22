// swift-tools-version: 6.4
import PackageDescription

let aemiHTTPDep: Package.Dependency =
    if let local = Context.environment["AEMIHTTP_LOCAL_PATH"], !local.isEmpty {
        .package(name: "AemiHTTP", path: local)
    } else {
        .package(url: "https://github.com/g-cqd/AemiHTTP.git", from: "0.1.19")
    }

let package = Package(
    name: "DiverseWorkloadsAmpersand",
    platforms: [.macOS("15.6")],
    dependencies: [
        .package(name: "Esperluette", path: "../../.."),
        .package(url: "https://github.com/g-cqd/AemiCSS.git", from: "1.3.6"),
        aemiHTTPDep,
        .package(url: "https://github.com/g-cqd/AemiJSON.git", from: "0.2.12"),
        .package(url: "https://github.com/apple/swift-crypto.git", from: "5.2.0")
    ],
    targets: [
        .executableTarget(
            name: "DiverseApp",
            dependencies: [
                .product(name: "Ampersand", package: "Esperluette"),
                .product(name: "EsperluetteCore", package: "Esperluette"),
                .product(name: "EsperluetteHTML", package: "Esperluette"),
                .product(name: "AemiCSS", package: "AemiCSS"),
                .product(name: "AemiJSON", package: "AemiJSON"),
                .product(name: "HTTPCore", package: "AemiHTTP"),
                .product(name: "HTTPServer", package: "AemiHTTP"),
                .product(name: "WebSocket", package: "AemiHTTP"),
                .product(name: "Crypto", package: "swift-crypto")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .enableUpcomingFeature("ExistentialAny"),
                .enableUpcomingFeature("InternalImportsByDefault")
            ],
            linkerSettings: [.linkedLibrary("sqlite3")]
        )
    ]
)
