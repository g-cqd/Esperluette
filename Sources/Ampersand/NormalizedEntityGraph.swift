internal import AemiHTML
internal import AemiJSON

/// Deduplicated normalized entity graph serialized ONCE into `<script type="application/json" id="__es_state">`
/// (eliminating duplicated `data-props` JSON across repeated DOM nodes and enforcing ``ClientProjection``
/// at compile time so internal server models can never leak onto the wire).
public struct NormalizedEntityGraph: Sendable {
    /// `entities[entityTypeName][entityID]` = pre-encoded canonical JSON UTF-8 bytes.
    private var entities: [String: [String: [UInt8]]] = [:]
    /// Named root values (e.g. initial signal values, sequence cursors, active tenant ID).
    private var roots: [String: [UInt8]] = [:]

    public init() {}

    /// Inserts a ``ClientProjection`` entity, deduplicating by `(entityTypeName, entityID)`.
    public mutating func insert<P: ClientProjection>(_ entity: P) throws {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        entities[P.entityTypeName, default: [:]][entity.entityID] = try encoder.encodeToBytes(entity)
    }

    /// Inserts a batch of ``ClientProjection`` entities using one shared encoder.
    public mutating func insert<P: ClientProjection>(contentsOf items: [P]) throws {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        var bucket = entities[P.entityTypeName] ?? [:]
        bucket.reserveCapacity(bucket.count + items.count)
        for item in items {
            bucket[item.entityID] = try encoder.encodeToBytes(item)
        }
        entities[P.entityTypeName] = bucket
    }

    /// Records a named root scalar/array/object value (`Encodable`).
    public mutating func setRoot<V: Encodable & Sendable>(_ key: String, value: V) throws {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        roots[key] = try encoder.encodeToBytes(value)
    }

    /// Total deduplicated entity count across all entity buckets.
    public var entityCount: Int {
        entities.values.reduce(0) { $0 + $1.count }
    }

    /// Serializes the normalized graph into UTF-8 bytes escaped against HTML5 `<script>` breakouts.
    public func serializedJSONBytes() -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(256 + entityCount * 96 + roots.count * 64)
        out.append(contentsOf: #"{"entities":{"#.utf8)
        let sortedTypes = entities.keys.sorted()
        for (tIdx, typeName) in sortedTypes.enumerated() {
            if tIdx > 0 { out.append(44) }  // ','
            Self.appendQuoted(typeName, to: &out)
            out.append(58)  // ':'
            out.append(123)  // '{'
            if let bucket = entities[typeName] {
                let sortedIDs = bucket.keys.sorted()
                for (iIdx, id) in sortedIDs.enumerated() {
                    if iIdx > 0 { out.append(44) }
                    Self.appendQuoted(id, to: &out)
                    out.append(58)
                    if let bytes = bucket[id] {
                        out.append(contentsOf: bytes)
                    } else {
                        out.append(contentsOf: "null".utf8)
                    }
                }
            }
            out.append(125)  // '}'
        }
        out.append(contentsOf: #"},"roots":{"#.utf8)
        let sortedRoots = roots.keys.sorted()
        for (rIdx, key) in sortedRoots.enumerated() {
            if rIdx > 0 { out.append(44) }
            Self.appendQuoted(key, to: &out)
            out.append(58)
            if let bytes = roots[key] {
                out.append(contentsOf: bytes)
            } else {
                out.append(contentsOf: "null".utf8)
            }
        }
        out.append(125)
        out.append(125)
        // Fast check: only run HTMLScriptEscape when '<' (60) or '-' (45) appears.
        if out.contains(60) {
            return Array(HTMLScriptEscape.escapeScript(String(decoding: out, as: UTF8.self)).utf8)
        }
        return out
    }

    /// Serializes the normalized graph as HTML5-safe JSON (`<!--`, `<script`, `</script` escaped via
    /// `AemiHTML.HTMLScriptEscape`) ready for `<script type="application/json" id="__es_state">`.
    public func serializedJSON() -> String {
        String(decoding: serializedJSONBytes(), as: UTF8.self)
    }

    /// Wraps ``serializedJSON()`` in a non-executable JSON data island (requires zero `script-src` permission).
    public func scriptTagHTML(id: String = "__es_state") -> String {
        "<script type=\"application/json\" id=\"\(id)\">\(serializedJSON())</script>"
    }

    /// Appends `<script type="application/json" id="...">...</script>` directly into `bytes` with zero intermediate strings.
    public func appendScriptTagBytes(to bytes: inout [UInt8], id: String = "__es_state") {
        bytes.append(contentsOf: #"<script type="application/json" id=""#.utf8)
        bytes.append(contentsOf: id.utf8)
        bytes.append(contentsOf: #"">"#.utf8)
        bytes.append(contentsOf: serializedJSONBytes())
        bytes.append(contentsOf: "</script>".utf8)
    }

    /// Pre-serializes the complete `<script type="application/json">` tag into an immutable UTF-8 buffer
    /// once so repeated HTTP requests can copy it in O(1) without re-sorting keys or re-scanning bytes.
    public func freeze(id: String = "__es_state") -> FrozenEntityGraph {
        var bytes: [UInt8] = []
        bytes.reserveCapacity(256 + entityCount * 96 + roots.count * 64)
        appendScriptTagBytes(to: &bytes, id: id)
        return FrozenEntityGraph(scriptTagBytes: bytes)
    }

    private static func appendQuoted(_ raw: String, to out: inout [UInt8]) {
        out.append(34)  // '"'
        for b in raw.utf8 {
            switch b {
                case 34: out.append(contentsOf: #"\"#.utf8)
                case 92: out.append(contentsOf: #"\\"#.utf8)
                case 60: out.append(contentsOf: #"\u003c"#.utf8)
                case 62: out.append(contentsOf: #"\u003e"#.utf8)
                case 38: out.append(contentsOf: #"\u0026"#.utf8)
                default: out.append(b)
            }
        }
        out.append(34)
    }
}

/// Pre-encoded, HTML5-escaped `<script type="application/json">` UTF-8 buffer produced by
/// ``NormalizedEntityGraph/freeze(id:)`` for zero-rescan per-request SSR responses.
public struct FrozenEntityGraph: Sendable, Hashable {
    public let scriptTagBytes: [UInt8]

    public init(scriptTagBytes: [UInt8]) {
        self.scriptTagBytes = scriptTagBytes
    }

    /// Empty frozen entity graph (`{"entities":{},"roots":{}}`).
    public static let empty: Self = NormalizedEntityGraph().freeze()
}
