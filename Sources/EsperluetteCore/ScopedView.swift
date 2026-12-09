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
