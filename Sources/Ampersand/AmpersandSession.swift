internal import AemiDigest
internal import AemiJSON
public import HTTPCore

/// Stateless, HMAC-SHA256 signed `HttpOnly; SameSite=Lax` cookie session helper with constant-time
/// signature verification (`CAemiKernels/aemi_ct_memeq`) and Origin-based CSRF/CSWSH checks.
///
/// Requires zero `Foundation` or external crypto dependencies: encodes arbitrary `Codable & Sendable`
/// session payloads as base64url JSON paired with a lower-case hex HMAC-SHA256 tag.
public struct AmpersandSession: Sendable {
    public enum SameSite: String, Sendable {
        case lax = "Lax"
        case strict = "Strict"
        case none = "None"
    }

    public let cookieName: String
    private let secret: [UInt8]
    public let maxAgeSeconds: Int
    public let sameSite: SameSite
    public let secure: Bool
    public let path: String

    public init(
        cookieName: String = "amp_sid",
        secret: [UInt8],
        maxAgeSeconds: Int = 86_400,
        sameSite: SameSite = .lax,
        secure: Bool = false,
        path: String = "/"
    ) {
        self.cookieName = cookieName
        self.secret = secret
        self.maxAgeSeconds = maxAgeSeconds
        self.sameSite = sameSite
        self.secure = secure
        self.path = path
    }

    public init(
        cookieName: String = "amp_sid",
        secret: String,
        maxAgeSeconds: Int = 86_400,
        sameSite: SameSite = .lax,
        secure: Bool = false,
        path: String = "/"
    ) {
        self.init(
            cookieName: cookieName,
            secret: Array(secret.utf8),
            maxAgeSeconds: maxAgeSeconds,
            sameSite: sameSite,
            secure: secure,
            path: path
        )
    }

    /// Encodes and signs `payload` into `<base64url-json>.<hmac-sha256-hex>`.
    public func sign<Payload: Encodable>(_ payload: Payload) throws -> String {
        let jsonBytes = try AemiJSON.JSONEncoder().encodeToBytes(payload)
        let encoded = Self.base64URLEncode(jsonBytes)
        let sig = ContentDigest.hmacSHA256Hex(key: secret, message: Array(encoded.utf8))
        return "\(encoded).\(sig)"
    }

    /// Verifies `token` in constant time and decodes `Payload`, returning `nil` on tampering or malformation.
    public func verify<Payload: Decodable>(_ token: String, as type: Payload.Type) -> Payload? {
        guard let dot = token.firstIndex(of: ".") else { return nil }
        let encoded = String(token[..<dot])
        let sig = String(token[token.index(after: dot)...])
        guard !encoded.isEmpty, sig.count == 64 else { return nil }
        guard ContentDigest.verifyHMACSHA256Hex(sig, key: secret, message: Array(encoded.utf8)) else {
            return nil
        }
        guard let rawBytes = Self.base64URLDecode(encoded) else { return nil }
        return try? AemiJSON.JSONDecoder().decode(type, from: rawBytes)
    }

    /// Extracts and verifies the session cookie from an incoming `HTTPRequest`.
    public func extract<Payload: Decodable>(
        from request: HTTPRequest,
        as type: Payload.Type
    ) -> Payload? {
        guard let cookieHeader = request.headerFields[.cookie] else { return nil }
        let prefix = "\(cookieName)="
        for part in cookieHeader.split(separator: ";") {
            let trimmed = part.drop(while: { $0 == " " || $0 == "\t" })
            if trimmed.hasPrefix(prefix) {
                let token = String(trimmed.dropFirst(prefix.count))
                return verify(token, as: type)
            }
        }
        return nil
    }

    /// Builds a hardened `Set-Cookie` header value (`HttpOnly`, `SameSite`, `Max-Age`, optional `Secure`).
    public func setCookieHeader(for token: String) -> String {
        let base = "\(cookieName)=\(token); HttpOnly; Path=\(path)"
        var header = "\(base); SameSite=\(sameSite.rawValue); Max-Age=\(maxAgeSeconds)"
        if secure {
            header += "; Secure"
        }
        return header
    }

    /// Builds a `Set-Cookie` header value that expires and clears the session cookie.
    public func clearCookieHeader() -> String {
        var header = "\(cookieName)=; HttpOnly; Path=\(path); SameSite=\(sameSite.rawValue); Max-Age=0"
        if secure {
            header += "; Secure"
        }
        return header
    }

    /// Verifies the request's `Origin` header (when present) matches an allowed host for CSRF/CSWSH defense.
    ///
    /// Non-browser requests without an `Origin` header are allowed when `allowMissingOrigin` is `true`.
    public static func isAllowedOrigin(
        _ origin: String?,
        allowedHosts: Set<String> = ["localhost", "127.0.0.1", "[::1]"],
        allowMissingOrigin: Bool = true
    ) -> Bool {
        guard let origin, !origin.isEmpty else { return allowMissingOrigin }
        let utf8 = origin.utf8
        guard let colonIdx = utf8.firstIndex(of: 58) else { return false }  // ':'
        let s1 = utf8.index(after: colonIdx)
        guard s1 < utf8.endIndex, utf8[s1] == 47 else { return false }  // '/'
        let s2 = utf8.index(after: s1)
        guard s2 < utf8.endIndex, utf8[s2] == 47 else { return false }  // '/'
        let afterScheme = origin[utf8.index(after: s2)...]
        let authority = afterScheme.prefix(while: { $0 != "/" && $0 != "?" && $0 != "#" })
        let host: String
        if authority.hasPrefix("["), let closeBracket = authority.firstIndex(of: "]") {
            host = String(authority[...closeBracket]).lowercased()
        } else if let colon = authority.firstIndex(of: ":") {
            host = String(authority[..<colon]).lowercased()
        } else {
            host = String(authority).lowercased()
        }
        return allowedHosts.contains(host)
    }

    // MARK: - RFC 4648 §5 Base64URL (no padding, zero Foundation)

    private static let encodeTable: [UInt8] = Array(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_".utf8
    )

    static func base64URLEncode(_ bytes: [UInt8]) -> String {
        var out: [UInt8] = []
        out.reserveCapacity((bytes.count * 4 + 2) / 3)
        var i = 0
        while i + 3 <= bytes.count {
            let n = (UInt32(bytes[i]) << 16) | (UInt32(bytes[i + 1]) << 8) | UInt32(bytes[i + 2])
            out.append(encodeTable[Int((n >> 18) & 0x3F)])
            out.append(encodeTable[Int((n >> 12) & 0x3F)])
            out.append(encodeTable[Int((n >> 6) & 0x3F)])
            out.append(encodeTable[Int(n & 0x3F)])
            i += 3
        }
        let rem = bytes.count - i
        if rem == 1 {
            let n = UInt32(bytes[i]) << 16
            out.append(encodeTable[Int((n >> 18) & 0x3F)])
            out.append(encodeTable[Int((n >> 12) & 0x3F)])
        } else if rem == 2 {
            let n = (UInt32(bytes[i]) << 16) | (UInt32(bytes[i + 1]) << 8)
            out.append(encodeTable[Int((n >> 18) & 0x3F)])
            out.append(encodeTable[Int((n >> 12) & 0x3F)])
            out.append(encodeTable[Int((n >> 6) & 0x3F)])
        }
        return String(decoding: out, as: UTF8.self)
    }

    static func base64URLDecode(_ text: String) -> [UInt8]? {
        var out: [UInt8] = []
        out.reserveCapacity((text.utf8.count * 3) / 4)
        var buffer: UInt32 = 0
        var bits = 0
        for byte in text.utf8 {
            if byte == 61 { break }  // '='
            let val: UInt32
            switch byte {
                case 65 ... 90: val = UInt32(byte - 65)
                case 97 ... 122: val = UInt32(byte - 71)
                case 48 ... 57: val = UInt32(byte + 4)
                case 45: val = 62  // '-'
                case 95: val = 63  // '_'
                default: return nil
            }
            buffer = (buffer << 6) | val
            bits += 6
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((buffer >> bits) & 0xFF))
            }
        }
        return out
    }
}
