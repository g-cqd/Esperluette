internal import AemiJSON
internal import AemiTOML
internal import AemiYAML
internal import EsperluetteCore
internal import Foundation

enum ProviderDecoder {
    static func json<Value: Decodable>(_ type: Value.Type, from data: Data, source: String) throws -> Value {
        try wrapDecode(source: source) { try AemiJSON.JSONDecoder().decode(type, from: data) }
    }

    static func json<Value: Decodable>(_ type: Value.Type, from bytes: [UInt8], source: String) throws -> Value {
        try wrapDecode(source: source) { try AemiJSON.JSONDecoder().decode(type, from: bytes) }
    }

    static func yaml<Value: Decodable>(_ type: Value.Type, from bytes: [UInt8], source: String) throws -> Value {
        try wrapDecode(source: source) { try YAMLDecoder().decode(type, from: bytes) }
    }

    static func toml<Value: Decodable>(_ type: Value.Type, from bytes: [UInt8], source: String) throws -> Value {
        try wrapDecode(source: source) { try TOMLDecoder().decode(type, from: bytes) }
    }

    static func utf8(from data: Data, source: String) throws -> String {
        try utf8(from: Array(data), source: source)
    }

    static func utf8(from bytes: [UInt8], source: String) throws -> String {
        guard let text = String(bytes: bytes, encoding: .utf8) else {
            throw ProviderError.decodingFailed(source: source, detail: "Invalid UTF-8")
        }
        return text
    }

    private static func wrapDecode<Value>(source: String, _ work: () throws -> Value) throws -> Value {
        do {
            return try work()
        } catch {
            throw ProviderError.decodingFailed(source: source, detail: String(describing: error))
        }
    }
}
