/// Value-type HTTP response returned by ``ProviderContext/fetchHTTP``.
public struct HTTPProviderResponse: Sendable, Hashable {
    public let statusCode: Int
    public let headers: [String: String]
    public let body: [UInt8]

    public init(statusCode: Int, headers: [String: String] = [:], body: [UInt8]) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
    }

    public var isSuccess: Bool { (200 ..< 300).contains(statusCode) }
}
