/// Metadata about the site and page currently being rendered.
public struct RouteContext: Sendable, Hashable {
    public let siteHost: String
    public let siteBaseURL: String
    public let path: String
    public let locale: LocaleIdentifier
    public let defaultLocale: LocaleIdentifier
    public let alternateLocales: [LocaleIdentifier: String]

    public init(
        siteHost: String,
        siteBaseURL: String,
        path: String,
        locale: LocaleIdentifier = .english,
        defaultLocale: LocaleIdentifier = .english,
        alternateLocales: [LocaleIdentifier: String] = [:]
    ) {
        self.siteHost = siteHost
        self.siteBaseURL = siteBaseURL
        self.path = path
        self.locale = locale
        self.defaultLocale = defaultLocale
        self.alternateLocales = alternateLocales
    }
}
