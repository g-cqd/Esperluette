public import EsperluetteCore

/// Strongly typed CSS class identifier shared between HTML views and ``CSSRule`` declarations.
///
/// In ``RenderMode/debug``, the semantic ``name`` is emitted verbatim for DevTools readability.
/// In ``RenderMode/release``, ``CSSLinker`` compacts non-preserved tokens deterministically to
/// short names (`a`, `b`, ..., `z`, `a0`, ...) across both HTML and CSS.
public struct StyleToken: Sendable, Hashable, CustomStringConvertible {
    /// Human-readable semantic class name (ASCII letters, digits, `-`, `_`).
    public let name: String

    /// When `true`, keeps ``name`` verbatim even in `--release` builds (for external hooks).
    public let preserveName: Bool

    public init(_ name: String, preserveName: Bool = false) {
        self.name = name
        self.preserveName = preserveName
    }

    public var description: String { name }

    /// Selector form (`.<name>`) for building compound CSS selectors.
    public var selector: String { ".\(name)" }
}

/// Maps ``StyleToken``s to compact, valid CSS class identifiers (`a`...`z`, `a0`...) in release.
public struct ClassCompactor: Sendable {
    private var mapping: [String: String] = [:]
    private var nextIndex: Int = 0

    // Base-52 lead alphabet (`a-z`, `A-Z`) guarantees every generated class is a valid CSS ident.
    private static let leadChars: [UInt8] = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ".utf8)
    private static let tailChars: [UInt8] = Array(
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789".utf8
    )

    public init() {}

    /// Registers `token` and returns its emitted class name for `mode`.
    public mutating func resolve(_ token: StyleToken, mode: RenderMode) -> String {
        if mode == .debug || token.preserveName {
            return token.name
        }
        if let existing = mapping[token.name] {
            return existing
        }
        let compact = Self.encode(nextIndex)
        nextIndex += 1
        mapping[token.name] = compact
        return compact
    }

    /// Returns the mapped class name for `semanticName` if already assigned.
    public func mappedName(for semanticName: String) -> String? {
        mapping[semanticName]
    }

    /// Encodes a zero-based index into the shortest valid CSS identifier (`a`...`Z`, `aa`...).
    public static func encode(_ index: Int) -> String {
        var bytes: [UInt8] = []
        let leadCount = leadChars.count
        if index < leadCount {
            bytes.append(leadChars[index])
            return String(decoding: bytes, as: UTF8.self)
        }
        var remaining = index - leadCount
        let tailCount = tailChars.count
        var tail: [UInt8] = []
        while true {
            tail.append(tailChars[remaining % tailCount])
            remaining /= tailCount
            if remaining == 0 { break }
            remaining -= 1
        }
        // Lead character uses the highest digit so identifiers never start with a digit.
        let leadIndex = tail.removeLast()
        let leadByte = leadChars[Int(leadIndex) % leadCount]
        bytes.append(leadByte)
        bytes.append(contentsOf: tail.reversed())
        return String(decoding: bytes, as: UTF8.self)
    }
}
