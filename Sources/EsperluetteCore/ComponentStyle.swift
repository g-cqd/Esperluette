/// Base protocol for SwiftUI-style component superseding (e.g., `ActionButtonStyle`, `CardStyle`).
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
    private let build: @Sendable (Configuration) -> AnyView

    public init<S: ComponentStyle>(_ style: S) where S.Configuration == Configuration {
        self.build = { configuration in
            AnyView(style.makeBody(configuration: configuration))
        }
    }

    public func makeBody(configuration: Configuration) -> AnyView {
        build(configuration)
    }
}
