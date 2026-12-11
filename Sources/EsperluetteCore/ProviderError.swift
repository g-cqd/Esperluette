/// Error thrown by filesystem or remote ``DataProvider`` implementations.
public enum ProviderError: Error, Sendable, Equatable, CustomStringConvertible {
    case fileNotFound(path: String)
    case bundleResourceNotFound(name: String, extension: String)
    case httpStatus(url: String, statusCode: Int)
    case transportUnavailable(url: String)
    case decodingFailed(source: String, detail: String)

    public var description: String {
        switch self {
            case .fileNotFound(let path):
                "DataProvider file not found: \(path)"
            case .bundleResourceNotFound(let name, let ext):
                "Bundle resource not found: \(name).\(ext)"
            case .httpStatus(let url, let statusCode):
                "HTTP request to \(url) returned status \(statusCode)"
            case .transportUnavailable(let url):
                "No HTTP transport configured to fetch \(url)"
            case .decodingFailed(let source, let detail):
                "Failed to decode \(source): \(detail)"
        }
    }
}
