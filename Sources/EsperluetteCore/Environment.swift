/// A key for propagating typed, `Sendable` values down a view subtree via ``EnvironmentValues``.
public protocol EnvironmentKey: Sendable {
    associatedtype Value: Sendable

    static var defaultValue: Value { get }
}

/// Copy-on-write, `Sendable` environment storage threaded explicitly through ``RenderScope``.
///
/// Designed to be backend-agnostic so the same type can be backported into `TerminalUI`.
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
}
