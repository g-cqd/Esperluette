public import Foundation

/// A key for propagating typed, `Sendable` values down a view subtree via ``EnvironmentValues``.
public protocol EnvironmentKey: Sendable {
    associatedtype Value: Sendable

    static var defaultValue: Value { get }
}

private enum LocaleOverrideKey: EnvironmentKey {
    static let defaultValue: Locale? = nil
}

private enum RouteContextKey: EnvironmentKey {
    static let defaultValue = RouteContext(siteHost: "localhost", siteBaseURL: "https://localhost", path: "/")
}

private enum RenderModeKey: EnvironmentKey {
    static let defaultValue: RenderMode = .debug
}

private enum RootDirectoryKey: EnvironmentKey {
    static let defaultValue: String = ""
}

/// Callback registered by `EsperluetteLocalization` so HTML attributes and `Text` resolve
/// `.xcstrings` keys against the active render-scope locale without cyclic module dependencies.
public struct LocalizationResolverBox: Sendable {
    public let resolve: @Sendable (String, String, [String], LocaleIdentifier) -> String

    public init(_ resolve: @escaping @Sendable (String, String, [String], LocaleIdentifier) -> String) {
        self.resolve = resolve
    }
}

private enum LocalizationResolverKey: EnvironmentKey {
    static let defaultValue: LocalizationResolverBox? = nil
}

/// Copy-on-write, `Sendable` environment storage threaded through ``RenderScope``.
public struct EnvironmentValues: Sendable {
    private var storage: [ObjectIdentifier: any Sendable] = [:]

    public init() {}

    public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value {
        get {
            guard let boxed = storage[ObjectIdentifier(key)], let typed = boxed as? K.Value else {
                return K.defaultValue
            }
            return typed
        }
        set {
            storage[ObjectIdentifier(key)] = newValue
        }
    }

    /// Active route metadata for the page being rendered (populated automatically by ``RenderScope``).
    public var route: RouteContext {
        get { self[RouteContextKey.self] }
        set { self[RouteContextKey.self] = newValue }
    }

    /// Active render mode (`.debug` or `.release`, populated automatically by ``RenderScope``).
    public var renderMode: RenderMode {
        get { self[RenderModeKey.self] }
        set { self[RenderModeKey.self] = newValue }
    }

    /// Repository root directory populated automatically by `SiteCLIRunner` so views/pages (e.g. Markdown
    /// renderers resolving local assets) do not need `rootDirectory` threaded through initializers.
    public var rootDirectory: String {
        get { self[RootDirectoryKey.self] }
        set { self[RootDirectoryKey.self] = newValue }
    }

    /// Optional `Foundation.Locale` override for a view subtree (defaults to the route's locale).
    public var locale: Locale? {
        get { self[LocaleOverrideKey.self] }
        set { self[LocaleOverrideKey.self] = newValue }
    }

    /// Effective ``LocaleIdentifier`` for the active view subtree (override or route locale).
    public var localeIdentifier: LocaleIdentifier {
        if let override = locale { return LocaleIdentifier(override.identifier) }
        return route.locale
    }

    /// Effective `Foundation.Locale` for the active view subtree (override or route locale).
    public var foundationLocale: Locale {
        locale ?? route.locale.foundationLocale
    }

    /// Registered catalog resolver closure used by `Text(localized:)` and `HTMLTextValue.localized(...)`.
    public var localizationResolver: LocalizationResolverBox? {
        get { self[LocalizationResolverKey.self] }
        set { self[LocalizationResolverKey.self] = newValue }
    }
}

/// SwiftUI-style property wrapper that reads a typed value from ``EnvironmentValues`` bound to the
/// active `@TaskLocal` ``RenderScope/current`` during rendering.
///
/// ```swift
/// struct SiteHeader: View {
///     @Environment(\.route) private var route
///     @Environment(\.localeIdentifier) private var locale
///
///     var body: some View {
///         nav { a(href: route.href(AboutPage.self)) { "About" } }
///     }
/// }
/// ```
@propertyWrapper
public struct Environment<Value: Sendable>: Sendable {
    private let read: @Sendable (EnvironmentValues) -> Value

    public init(_ keyPath: any KeyPath<EnvironmentValues, Value> & Sendable) {
        self.read = { env in env[keyPath: keyPath] }
    }

    public var wrappedValue: Value {
        guard let scope = RenderScope.current else {
            return read(EnvironmentValues())
        }
        return read(scope.environment)
    }
}

/// Internal protocol recognized by the renderer to adjust ``RenderScope/environment`` for a subtree.
public protocol EnvironmentTransformingView: View where Body == Never {
    associatedtype Inner: View

    var inner: Inner { get }
    func transform(_ environment: inout EnvironmentValues)
}

/// Applies an ``EnvironmentValues`` mutation to a view subtree.
public struct EnvironmentModifierView<Inner: View>: EnvironmentTransformingView {
    public typealias Body = Never

    public let inner: Inner
    private let mutation: @Sendable (inout EnvironmentValues) -> Void

    public init(inner: Inner, mutation: @escaping @Sendable (inout EnvironmentValues) -> Void) {
        self.inner = inner
        self.mutation = mutation
    }

    public func transform(_ environment: inout EnvironmentValues) {
        mutation(&environment)
    }
}

extension View {
    /// Sets a value in ``EnvironmentValues`` for this view and all of its descendants.
    public func environment<Value: Sendable>(
        _ keyPath: any WritableKeyPath<EnvironmentValues, Value> & Sendable,
        _ value: Value
    ) -> EnvironmentModifierView<Self> {
        EnvironmentModifierView(inner: self) { env in
            env[keyPath: keyPath] = value
        }
    }

    /// Overrides the active `Foundation.Locale` for this view subtree.
    public func locale(_ locale: Locale) -> EnvironmentModifierView<Self> {
        EnvironmentModifierView(inner: self) { env in
            env.locale = locale
        }
    }

    /// Overrides the active ``LocaleIdentifier`` for this view subtree.
    public func locale(_ locale: LocaleIdentifier) -> EnvironmentModifierView<Self> {
        EnvironmentModifierView(inner: self) { env in
            env.locale = locale.foundationLocale
        }
    }
}
