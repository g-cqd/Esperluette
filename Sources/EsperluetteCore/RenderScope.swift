public import Foundation

/// Controls build output trade-offs (human-readable vs compacted release output).
public enum RenderMode: Sendable, Hashable {
    /// Readable semantic class names and uncompacted diagnostics for development.
    case debug
    /// Compact deterministic class names (`a`, `b`, ...), minified CSS & HTML, strict budgets.
    case release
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

/// Explicit, `Sendable` context passed down a view render pass.
/// Also bound to ``RenderScope/current`` via `@TaskLocal` during rendering so SwiftUI-style
/// `@Environment` property wrappers work seamlessly inside concurrent `TaskGroup` page builds.
public struct RenderScope: Sendable {
    @TaskLocal public static var current: RenderScope?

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
        var synced = environment
        synced.route = route
        synced.renderMode = mode
        self.environment = synced
        self.route = route
        self.mode = mode
        self.path = path
    }

    public func withEnvironment(_ transform: (inout EnvironmentValues) -> Void) -> RenderScope {
        var copy = self
        transform(&copy.environment)
        return copy
    }

    /// Effective `Foundation.Locale` for formatting dates, numbers, and lists inside this scope.
    public var effectiveLocale: Locale {
        environment.locale ?? route.locale.foundationLocale
    }

    /// Effective ``LocaleIdentifier`` taking subtree `.locale(...)` overrides into account.
    public var effectiveLocaleIdentifier: LocaleIdentifier {
        if let override = environment.locale {
            return LocaleIdentifier(override.identifier)
        }
        return route.locale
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
