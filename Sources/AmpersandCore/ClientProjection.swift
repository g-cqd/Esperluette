/// Marker protocol for explicitly projected, client-safe DTOs permitted to cross the server→client
/// boundary into ``NormalizedEntityGraph``, streaming SSR state, or reactive action responses.
///
/// Internal server domain models (containing password hashes, internal hourly cost rates, tenant
/// secrets, or audit PII) intentionally do NOT conform to `ClientProjection`, so accidentally
/// attempting to serialize them to a client view fails at **compile time**.
public protocol ClientProjection: Encodable, Sendable {
    /// Stable entity type identifier used as the bucket key in ``NormalizedEntityGraph`` (e.g. `"Asset"`).
    static var entityTypeName: String { get }

    /// Unique entity identifier within `entityTypeName` (e.g. `"asset-00042"`).
    var entityID: String { get }
}
