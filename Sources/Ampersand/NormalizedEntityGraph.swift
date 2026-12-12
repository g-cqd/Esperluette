internal import AemiHTML
internal import AemiJSON

/// Deduplicated normalized entity graph serialized ONCE into `<script type="application/json" id="__es_state">`
/// (eliminating duplicated `data-props` JSON across repeated DOM nodes and enforcing ``ClientProjection``
/// at compile time so internal server models can never leak onto the wire).
public struct NormalizedEntityGraph: Sendable {
    /// `entities[entityTypeName][entityID]` = pre-encoded canonical JSON object string.
    private var entities: [String: [String: String]] = [:]
    /// Named root values (e.g. initial signal values, sequence cursors, active tenant ID).
    private var roots: [String: String] = [:]

    public init() {}

    /// Inserts a ``ClientProjection`` entity, deduplicating by `(entityTypeName, entityID)`.
    public mutating func insert<P: ClientProjection>(_ entity: P) throws {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        let json = String(decoding: try encoder.encodeToBytes(entity), as: UTF8.self)
        entities[P.entityTypeName, default: [:]][entity.entityID] = json
    }

    /// Inserts a batch of ``ClientProjection`` entities.
    public mutating func insert<P: ClientProjection>(contentsOf items: [P]) throws {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        var bucket = entities[P.entityTypeName] ?? [:]
        for item in items {
            bucket[item.entityID] = String(decoding: try encoder.encodeToBytes(item), as: UTF8.self)
        }
        entities[P.entityTypeName] = bucket
    }

    /// Records a named root scalar/array/object value (`Encodable`).
    public mutating func setRoot<V: Encodable & Sendable>(_ key: String, value: V) throws {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        roots[key] = String(decoding: try encoder.encodeToBytes(value), as: UTF8.self)
    }

    /// Total deduplicated entity count across all entity buckets.
    public var entityCount: Int {
        entities.values.reduce(0) { $0 + $1.count }
    }

    /// Serializes the normalized graph as HTML5-safe JSON (`<!--`, `<script`, `</script` escaped via
    /// `AemiHTML.HTMLScriptEscape`) ready for `<script type="application/json" id="__es_state">`.
    public func serializedJSON() -> String {
        var out = "{\"entities\":{"
        let sortedTypes = entities.keys.sorted()
        for (tIdx, typeName) in sortedTypes.enumerated() {
            if tIdx > 0 { out.append(",") }
            out.append(Self.quote(typeName))
            out.append(":{")
            if let bucket = entities[typeName] {
                let sortedIDs = bucket.keys.sorted()
                for (iIdx, id) in sortedIDs.enumerated() {
                    if iIdx > 0 { out.append(",") }
                    out.append(Self.quote(id))
                    out.append(":")
                    out.append(bucket[id] ?? "null")
                }
            }
            out.append("}")
        }
        out.append("},\"roots\":{")
        let sortedRoots = roots.keys.sorted()
        for (rIdx, key) in sortedRoots.enumerated() {
            if rIdx > 0 { out.append(",") }
            out.append(Self.quote(key))
            out.append(":")
            out.append(roots[key] ?? "null")
        }
        out.append("}}")
        return HTMLScriptEscape.escapeScript(out)
    }

    /// Wraps ``serializedJSON()`` in a non-executable JSON data island (requires zero `script-src` permission).
    public func scriptTagHTML(id: String = "__es_state") -> String {
        "<script type=\"application/json\" id=\"\(id)\">\(serializedJSON())</script>"
    }

    private static func quote(_ raw: String) -> String {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.escapeHTMLUnsafe = true
        guard let bytes = try? encoder.encodeToBytes(raw) else { return "\"\"" }
        return String(decoding: bytes, as: UTF8.self)
    }
}
