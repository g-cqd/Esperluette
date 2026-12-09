/// A declarative node in an Esperluette view hierarchy.
///
/// Ordinary views compose other views through ``body``. Views that read ``RenderScope`` (locale,
/// environment, route context) conform to ``ScopedView`` or wrap ``ScopeReader``. Primitive HTML
/// elements set `Body == Never`.
public protocol View: Sendable {
    associatedtype Body: View = Never

    @ViewBuilder
    var body: Body { get }
}

extension View where Body == Never {
    public var body: Never {
        preconditionFailure("Primitive view \(Self.self) does not have a body")
    }
}

/// Terminal body type for primitive views.
extension Never: View {
    public typealias Body = Never
}
