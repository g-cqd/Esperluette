/// Composable modifier that wraps or transforms a view, matching SwiftUI's `ViewModifier`.
public protocol ViewModifier: Sendable {
    associatedtype Body: View

    @ViewBuilder
    func body(content: ModifierContent) -> Body
}

/// Placeholder representing the wrapped view inside a ``ViewModifier/body(content:)``.
public struct ModifierContent: View {
    public typealias Body = Never

    public let wrapped: any View

    public init(_ wrapped: any View) {
        self.wrapped = wrapped
    }
}

/// Applies a ``ViewModifier`` to a view.
public struct ModifiedContent<Content: View, Modifier: ViewModifier>: View {
    public let content: Content
    public let modifier: Modifier

    public init(content: Content, modifier: Modifier) {
        self.content = content
        self.modifier = modifier
    }

    public var body: Modifier.Body {
        modifier.body(content: ModifierContent(content))
    }
}

extension View {
    /// Applies a custom ``ViewModifier`` to this view.
    public func modifier<M: ViewModifier>(_ modifier: M) -> ModifiedContent<Self, M> {
        ModifiedContent(content: self, modifier: modifier)
    }
}
