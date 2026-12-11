public import EsperluetteCore
public import Foundation

/// ``DataProvider`` loading and decoding a bundled SwiftPM resource (e.g. `Bundle.module`).
public struct BundleResourceProvider<Value: Sendable>: DataProvider {
    public let name: String
    public let fileExtension: String
    private let bundlePath: String
    private let decode: @Sendable (Data, String) throws -> Value

    public init(
        name: String,
        extension fileExtension: String,
        bundle: Bundle,
        decode: @escaping @Sendable (Data, String) throws -> Value
    ) {
        self.name = name
        self.fileExtension = fileExtension
        self.bundlePath = bundle.bundlePath
        self.decode = decode
    }

    public var cacheKey: String { "bundle:\(bundlePath):\(name).\(fileExtension)" }

    public func load(in _: ProviderContext) async throws -> Value {
        guard let bundle = Bundle(path: bundlePath),
            let url = bundle.url(forResource: name, withExtension: fileExtension)
        else {
            throw ProviderError.bundleResourceNotFound(name: name, extension: fileExtension)
        }
        let data = try Data(contentsOf: url)
        return try decode(data, "\(name).\(fileExtension)")
    }

    /// Decodes a JSON resource from `bundle` (e.g. `BundleResourceProvider.json("catalog", in: .module)`).
    public static func json(
        _ name: String,
        extension fileExtension: String = "json",
        in bundle: Bundle
    ) -> Self where Value: Decodable {
        Self(name: name, extension: fileExtension, bundle: bundle) { data, source in
            try ProviderDecoder.json(Value.self, from: data, source: source)
        }
    }

    /// Reads a UTF-8 text resource from `bundle`.
    public static func text(
        _ name: String,
        extension fileExtension: String,
        in bundle: Bundle
    ) -> Self where Value == String {
        Self(name: name, extension: fileExtension, bundle: bundle) { data, source in
            try ProviderDecoder.utf8(from: data, source: source)
        }
    }
}
