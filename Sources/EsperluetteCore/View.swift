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

/// A view that composes its body with explicit, zero-global access to ``RenderScope``.
public protocol ScopedView: View where Body == Never {
    associatedtype ScopedBody: View

    @ViewBuilder
    func body(in scope: RenderScope) -> ScopedBody
}

/// Inline escape hatch to read ``RenderScope`` inside a plain ``View``'s `body`.
public struct ScopeReader<Content: View>: ScopedView {
    private let build: @Sendable (RenderScope) -> Content

    public init(@ViewBuilder content: @escaping @Sendable (RenderScope) -> Content) {
        self.build = content
    }

    public func body(in scope: RenderScope) -> Content {
        build(scope)
    }
}

/// Renders nothing.
public struct EmptyView: View {
    public typealias Body = Never

    public init() {}
}

/// Branching view produced by `if`/`else` and `switch` in ``ViewBuilder``.
public enum Either<First: View, Second: View>: View {
    public typealias Body = Never

    case first(First)
    case second(Second)
}

/// Renders a homogeneous array of views in order.
public struct ArrayView<Element: View>: View {
    public typealias Body = Never

    public let elements: [Element]

    public init(_ elements: [Element]) {
        self.elements = elements
    }
}

/// Maps a sequence of data values into a list of views.
public struct ForEach<Data: Sequence & Sendable, Content: View>: View where Data.Element: Sendable {
    public typealias Body = Never

    public let data: Data
    public let content: @Sendable (Data.Element) -> Content

    public init(_ data: Data, @ViewBuilder content: @escaping @Sendable (Data.Element) -> Content) {
        self.data = data
        self.content = content
    }
}
