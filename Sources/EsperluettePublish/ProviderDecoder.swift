internal import EsperluetteCore
internal import Foundation

enum ProviderDecoder {
    static func json<Value: Decodable>(_ type: Value.Type, from data: Data, source: String) throws -> Value {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw ProviderError.decodingFailed(source: source, detail: String(describing: error))
        }
    }

    static func utf8(from data: Data, source: String) throws -> String {
        guard let text = String(data: data, encoding: .utf8) else {
            throw ProviderError.decodingFailed(source: source, detail: "Invalid UTF-8")
        }
        return text
    }
}
