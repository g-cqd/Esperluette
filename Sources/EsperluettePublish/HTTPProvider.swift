public import EsperluetteCore

/// Remote HTTP ``DataProvider`` backed by `AemiHTTP`'s pure-Swift `HTTPClient` (via
/// ``ProviderContext/fetchHTTP``) so remote APIs, headless CMSs, and external JSON/Markdown feeds
/// plug into the exact same store pipeline as local files.
public struct HTTPProvider<Value: Sendable>: DataProvider {
    public let url: String
    public let headers: [String: String]
    private let decode: @Sendable (HTTPProviderResponse) throws -> Value

    public init(
        url: String,
        headers: [String: String] = [:],
        decode: @escaping @Sendable (HTTPProviderResponse) throws -> Value
    ) {
        self.url = url
        self.headers = headers
        self.decode = decode
    }

    public var cacheKey: String { "http:\(url)" }

    public func load(in context: ProviderContext) async throws -> Value {
        let response = try await context.fetchHTTP(url, headers)
        guard response.isSuccess else {
            throw ProviderError.httpStatus(url: url, statusCode: response.statusCode)
        }
        return try decode(response)
    }

    func decodeResponse(_ response: HTTPProviderResponse) throws -> Value {
        try decode(response)
    }

    /// Fetches and decodes a JSON payload from `url` via `AemiJSON`.
    public static func json(
        _ url: String,
        headers: [String: String] = [:]
    ) -> Self where Value: Decodable {
        Self(url: url, headers: headers) { response in
            try ProviderDecoder.json(Value.self, from: response.body, source: url)
        }
    }

    /// Fetches a UTF-8 text payload from `url`.
    public static func text(
        _ url: String,
        headers: [String: String] = [:]
    ) -> Self where Value == String {
        Self(url: url, headers: headers) { response in
            try ProviderDecoder.utf8(from: response.body, source: url)
        }
    }

    /// Fetches raw bytes from `url`.
    public static func bytes(
        _ url: String,
        headers: [String: String] = [:]
    ) -> Self where Value == [UInt8] {
        Self(url: url, headers: headers) { $0.body }
    }
}
