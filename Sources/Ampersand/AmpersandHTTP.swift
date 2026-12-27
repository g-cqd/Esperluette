internal import AemiJSON
internal import AmpersandCore
public import HTTPCore
public import HTTPServer

/// Ergonomic `AemiHTTP` helpers for `Ampersand` apps enforcing COOP/COEP/CORP cross-origin isolation
/// (required by Chrome/Safari when serving Dedicated Workers & assets under `crossOriginIsolated`)
/// and eliminating repetitive JSON / error / header / query boilerplate.
public enum AmpersandHTTP {
    /// Serves a static asset with `nosniff`, `CORP: same-origin`, and optional `COEP: require-corp`.
    public static func asset(
        _ bytes: [UInt8],
        contentType: String,
        crossOriginIsolated: Bool = true,
        cacheControl: String? = nil
    ) -> ServerResponse {
        var fields = HTTPFields()
        _ = fields.setValue(contentType, for: .contentType)
        _ = fields.setValue("nosniff", for: .xContentTypeOptions)
        _ = fields.setValue("same-origin", for: .crossOriginResourcePolicy)
        if crossOriginIsolated {
            _ = fields.setValue("require-corp", for: .crossOriginEmbedderPolicy)
        }
        if let cacheControl {
            _ = fields.setValue(cacheControl, for: .cacheControl)
        }
        return ServerResponse(HTTPResponse(status: .ok, headerFields: fields), body: bytes)
    }

    /// Encodes `value` via `AemiJSON` with sorted keys, `no-store`, and `CORP: same-origin`.
    public static func json<T: Encodable>(_ value: T, status: HTTPStatus = .ok) -> ServerResponse {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.keyOrder = .sorted
        let bytes = (try? encoder.encodeToBytes(value)) ?? Array("{}".utf8)
        var fields = HTTPFields()
        _ = fields.setValue("application/json; charset=utf-8", for: .contentType)
        _ = fields.setValue("no-store", for: .cacheControl)
        _ = fields.setValue("same-origin", for: .crossOriginResourcePolicy)
        return ServerResponse(HTTPResponse(status: status, headerFields: fields), body: bytes)
    }

    /// Returns a structured JSON error response with `no-store`.
    public static func error(_ status: HTTPStatus, _ message: String) -> ServerResponse {
        struct ErrorBody: Encodable { let error: String }
        return json(ErrorBody(error: message), status: status)
    }

    /// Case-insensitive header lookup on `HTTPRequest`.
    public static func header(_ request: HTTPRequest, named lowerName: String) -> String? {
        for field in request.headerFields where field.name.rawName.lowercased() == lowerName {
            return field.value
        }
        return nil
    }

    /// Parses URL query parameters from `request.path` (zero Foundation dependency).
    public static func queryParameters(of request: HTTPRequest) -> [String: String] {
        let raw = request.path
        guard let qIdx = raw.firstIndex(of: "?") else { return [:] }
        var out: [String: String] = [:]
        for pair in raw[raw.index(after: qIdx)...].split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 {
                out[percentDecode(String(kv[0]))] = percentDecode(String(kv[1]))
            }
        }
        return out
    }

    private static func percentDecode(_ s: String) -> String {
        let bytes = Array(s.utf8)
        guard bytes.contains(37) || bytes.contains(43) else { return s }
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        while i < bytes.count {
            if bytes[i] == 43 {  // '+'
                out.append(32)
                i += 1
            } else if bytes[i] == 37, i + 2 < bytes.count,
                let hi = hexVal(bytes[i + 1]), let lo = hexVal(bytes[i + 2])
            {
                out.append((hi << 4) | lo)
                i += 3
            } else {
                out.append(bytes[i])
                i += 1
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func hexVal(_ b: UInt8) -> UInt8? {
        if b >= 48 && b <= 57 { return b - 48 }
        if b >= 65 && b <= 70 { return b - 55 }
        if b >= 97 && b <= 102 { return b - 87 }
        return nil
    }
}
