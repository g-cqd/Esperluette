/// A key for bubbling typed metadata upward from descendant views during rendering
/// (for example: `<head>` tags, JSON-LD, footnotes, referenced assets, or symbol dependencies).
public protocol PreferenceKey: Sendable {
    associatedtype Value: Sendable

    static var defaultValue: Value { get }
    static func reduce(value: inout Value, nextValue: () -> Value)
}

/// Convenience base for ``PreferenceKey``s that accumulate an ordered array of items.
public protocol ArrayPreferenceKey: PreferenceKey where Value == [Element] {
    associatedtype Element: Sendable
}

extension ArrayPreferenceKey {
    public static var defaultValue: [Element] { [] }

    public static func reduce(value: inout [Element], nextValue: () -> [Element]) {
        value.append(contentsOf: nextValue())
    }
}

/// Convenience base for ``PreferenceKey``s that accumulate a set of unique items.
public protocol SetPreferenceKey: PreferenceKey where Value == Set<Element> {
    associatedtype Element: Sendable & Hashable
}

extension SetPreferenceKey {
    public static var defaultValue: Set<Element> { [] }

    public static func reduce(value: inout Set<Element>, nextValue: () -> Set<Element>) {
        value.formUnion(nextValue())
    }
}

/// Mutable upward-collection store owned by a single render pass.
public struct PreferenceValues: Sendable {
    private var storage: [ObjectIdentifier: any Sendable] = [:]

    public init() {}

    public func value<K: PreferenceKey>(for key: K.Type) -> K.Value {
        guard let boxed = storage[ObjectIdentifier(key)], let typed = boxed as? K.Value else {
            return K.defaultValue
        }
        return typed
    }

    public mutating func contribute<K: PreferenceKey>(_ key: K.Type, value next: K.Value) {
        var current = value(for: key)
        K.reduce(value: &current) { next }
        storage[ObjectIdentifier(key)] = current
    }
}

/// Internal protocol recognized by the renderer to record a preference contribution.
public protocol PreferenceContributingView: View where Body == Never {
    associatedtype Inner: View

    var inner: Inner { get }
    func contribute(into preferences: inout PreferenceValues)
}

/// Contributes a ``PreferenceKey`` value while rendering `inner`.
public struct PreferenceModifierView<Inner: View, Key: PreferenceKey>: PreferenceContributingView {
    public typealias Body = Never

    public let inner: Inner
    public let value: Key.Value

    public init(inner: Inner, value: Key.Value) {
        self.inner = inner
        self.value = value
    }

    public func contribute(into preferences: inout PreferenceValues) {
        preferences.contribute(Key.self, value: value)
    }
}

extension View {
    /// Contributes a preference value upward to the enclosing page render pass.
    public func preference<K: PreferenceKey>(
        key: K.Type,
        value: K.Value
    ) -> PreferenceModifierView<Self, K> {
        PreferenceModifierView(inner: self, value: value)
    }
}
