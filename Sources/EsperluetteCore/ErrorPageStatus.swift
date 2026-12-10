/// Typed HTTP status for static error pages (e.g. `@Page(error: .notFound)` -> emits `404.html`).
public enum ErrorPageStatus: Sendable, Hashable {
    case badRequest
    case unauthorized
    case forbidden
    case notFound
    case gone
    case internalServerError
    case serviceUnavailable
    case custom(Int)

    /// Numeric HTTP status code (e.g. `404`).
    public var code: Int {
        switch self {
            case .badRequest: 400
            case .unauthorized: 401
            case .forbidden: 403
            case .notFound: 404
            case .gone: 410
            case .internalServerError: 500
            case .serviceUnavailable: 503
            case .custom(let status): status
        }
    }

    /// Static filename expected by hosting platforms (e.g. `"404.html"`).
    public var outputFileName: String { "\(code).html" }

    /// Extensionless logical route path (e.g. `"/404"`).
    public var routePath: String { "/\(code)" }
}
