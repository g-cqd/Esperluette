public import EsperluetteCore

/// Upward-bubbling ``PreferenceKey`` collecting the tierless ``ReactiveIRModule`` (signals,
/// derived expressions, DOM bindings, delegated handlers, and dynamic `CSSClass` witnesses)
/// from every reactive view rendered anywhere in a Swift ``View`` tree.
public enum ReactiveIRPreferenceKey: PreferenceKey {
    public typealias Value = ReactiveIRModule

    public static var defaultValue: ReactiveIRModule { ReactiveIRModule() }

    public static func reduce(value: inout ReactiveIRModule, nextValue: () -> ReactiveIRModule) {
        value.merge(nextValue())
    }
}
