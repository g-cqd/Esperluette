/// Controls build output trade-offs (human-readable vs compacted release output).
public enum RenderMode: Sendable, Hashable {
    /// Readable semantic class names and uncompacted diagnostics for development.
    case debug
    /// Compact deterministic class names (`a`, `b`, ...), minified CSS & HTML, strict budgets.
    case release
}

/// BCP-47 language tag (e.g. `"en"`, `"fr"`, `"en-GB"`) used for routing and localization.
public struct LocaleIdentifier: Sendable, Hashable, CustomStringConvertible {
    public let code: String

    public init(_ code: String) {
        self.code = code
    }

    public var description: String { code }

    /// Primary language subtag before the first `-` or `_` (e.g. `"fr"` from `"fr-FR"`).
    public var languageCode: String {
        if let separator = code.firstIndex(where: { $0 == "-" || $0 == "_" }) {
            return String(code[..<separator]).lowercased()
        }
        return code.lowercased()
    }

    public static let english = LocaleIdentifier("en")
    public static let french = LocaleIdentifier("fr")
}

/// Deterministic structural path through a view tree (foundation for stable IDs & future islands).
public struct StructuralPath: Sendable, Hashable {
    public private(set) var segments: [UInt32]

    public init(_ segments: [UInt32] = []) {
        self.segments = segments
    }

    public func appending(_ index: UInt32) -> StructuralPath {
        var copy = segments
        copy.append(index)
        return StructuralPath(copy)
    }
}

/// Metadata about the site and page currently being rendered.
public struct RouteContext: Sendable, Hashable {
    public let siteHost: String
    public let siteBaseURL: String
    public let path: String
    public let locale: LocaleIdentifier
    public let defaultLocale: LocaleIdentifier
    public let alternateLocales: [LocaleIdentifier: String]

    public init(
        siteHost: String,
        siteBaseURL: String,
        path: String,
        locale: LocaleIdentifier = .english,
        defaultLocale: LocaleIdentifier = .english,
        alternateLocales: [LocaleIdentifier: String] = [:]
    ) {
        self.siteHost = siteHost
        self.siteBaseURL = siteBaseURL
        self.path = path
        self.locale = locale
        self.defaultLocale = defaultLocale
        self.alternateLocales = alternateLocales
    }
}

/// Explicit, `Sendable` context passed down a view render pass (zero thread-local globals).
public struct RenderScope: Sendable {
    public var environment: EnvironmentValues
    public let route: RouteContext
    public let mode: RenderMode
    public let path: StructuralPath

    public init(
        environment: EnvironmentValues = EnvironmentValues(),
        route: RouteContext,
        mode: RenderMode = .debug,
        path: StructuralPath = StructuralPath()
    ) {
        self.environment = environment
        self.route = route
        self.mode = mode
        self.path = path
    }

    public func withEnvironment(_ transform: (inout EnvironmentValues) -> Void) -> RenderScope {
        var copy = self
        transform(&copy.environment)
        return copy
    }

    public func child(_ index: UInt32) -> RenderScope {
        RenderScope(
            environment: environment,
            route: route,
            mode: mode,
            path: path.appending(index)
        )
    }
}
