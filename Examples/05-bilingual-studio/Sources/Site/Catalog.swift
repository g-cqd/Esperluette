internal import Esperluette
internal import Foundation

struct StudioApp: Codable, Sendable {
    let slug: String
    let name: String
    let category: String
    let stars: Int
    let summaryEN: String
    let summaryFR: String

    func summary(for locale: LocaleIdentifier) -> String {
        locale.languageCode == "fr" ? summaryFR : summaryEN
    }
}

/// Resolves Xcode 26 `.xcstrings` entries for metadata strings outside a `View` body.
enum L10n {
    private static let registry: StringCatalogRegistry = {
        var reg = StringCatalogRegistry()
        let candidates: [URL] = [
            Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Sources/Site/Resources/Localizable.xcstrings")
        ]
        .compactMap(\.self)
        for url in candidates {
            if let data = try? Data(contentsOf: url), let catalog = try? StringCatalog.decode(from: Array(data)) {
                reg.register(catalog)
                break
            }
        }
        return reg
    }()

    static func string(_ resource: LocalizedResource, locale: LocaleIdentifier) -> String {
        registry.resolve(resource, locale: locale)
    }
}
