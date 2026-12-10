internal import Esperluette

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
