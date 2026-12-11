/// Declarative result builder for registering ``SiteStore`` types on a `Site`.
@resultBuilder
public enum SiteStoreBuilder: ArrayCombiningResultBuilder {
    public typealias ResultElement = SiteStoreRegistration

    public static func buildExpression(_ registration: SiteStoreRegistration) -> [SiteStoreRegistration] {
        [registration]
    }

    public static func buildExpression(_ registrations: [SiteStoreRegistration]) -> [SiteStoreRegistration] {
        registrations
    }

    public static func buildExpression<S: SiteStore>(_ storeType: S.Type) -> [SiteStoreRegistration] {
        [SiteStoreRegistration(storeType)]
    }

    public static func buildExpression<S: SiteStore>(_ _: S) -> [SiteStoreRegistration] {
        [SiteStoreRegistration(S.self)]
    }
}
