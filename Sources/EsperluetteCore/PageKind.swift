/// Discriminates regular clean-URL pages from HTTP error pages emitted as `<code>.html`.
public enum PageKind: Sendable, Hashable {
    case page
    case error(ErrorPageStatus)

    public var isError: Bool {
        if case .error = self { return true }
        return false
    }

    public var errorRoutePath: String {
        switch self {
            case .page: "/"
            case .error(let status): status.routePath
        }
    }
}
