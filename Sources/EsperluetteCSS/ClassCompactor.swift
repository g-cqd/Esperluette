public import EsperluetteCore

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
        let leadIndex = tail.removeLast()
        let leadByte = leadChars[Int(leadIndex) % leadCount]
        bytes.append(leadByte)
        bytes.append(contentsOf: tail.reversed())
        return String(decoding: bytes, as: UTF8.self)
    }
}
