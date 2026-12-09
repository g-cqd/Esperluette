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

/// Base protocol for SwiftUI-style component superseding (e.g., `ButtonStyle`, `CardStyle`).
///
/// Built-in or theme components read their style from ``EnvironmentValues`` so consuming sites can
/// replace or wrap any component globally or per subtree without forking `EsperluetteTheme`.
public protocol ComponentStyle: Sendable {
    associatedtype Configuration: Sendable
    associatedtype Body: View

    @ViewBuilder
    func makeBody(configuration: Configuration) -> Body
}

/// Type-erased box allowing any ``ComponentStyle`` for a given `Configuration` to live in
/// ``EnvironmentValues``.
public struct AnyComponentStyle<Configuration: Sendable>: Sendable {
    private let build: @Sendable (Configuration) -> any View

    public init<S: ComponentStyle>(_ style: S) where S.Configuration == Configuration {
        self.build = { configuration in
            style.makeBody(configuration: configuration)
        }
    }

    public func makeBody(configuration: Configuration) -> any View {
        build(configuration)
    }
}
