internal import EsperluetteCSS
public import EsperluetteCore
internal import EsperluetteHTML

/// Configuration passed to ``ActionButton``'s ``ComponentStyle`` so sites can supersede buttons.
public struct ActionButtonConfiguration: Sendable {
    public let label: String
    public let href: String
    public let isPrimary: Bool

    public init(label: String, href: String, isPrimary: Bool) {
        self.label = label
        self.href = href
        self.isPrimary = isPrimary
    }
}

/// Default capsule button style shipped by `EsperluetteTheme`.
public struct DefaultActionButtonStyle: ComponentStyle {
    public init() {}

    public func makeBody(configuration: ActionButtonConfiguration) -> some View {
        let classes =
            configuration.isPrimary
            ? [ThemeTokens.button, ThemeTokens.buttonPrimary]
            : [ThemeTokens.button]
        return Link(configuration.label, href: configuration.href, classes: classes)
    }
}

private enum ActionButtonStyleKey: EnvironmentKey {
    static let defaultValue = AnyComponentStyle(DefaultActionButtonStyle())
}

extension EnvironmentValues {
    public var actionButtonStyle: AnyComponentStyle<ActionButtonConfiguration> {
        get { self[ActionButtonStyleKey.self] }
        set { self[ActionButtonStyleKey.self] = newValue }
    }
}

/// Generic, style-extensible call-to-action button component.
public struct ActionButton: ScopedView {
    public let label: String
    public let href: String
    public let isPrimary: Bool

    public init(_ label: String, href: String, isPrimary: Bool = false) {
        self.label = label
        self.href = href
        self.isPrimary = isPrimary
    }

    public func body(in scope: RenderScope) -> some View {
        ModifierContent(
            scope.environment.actionButtonStyle.makeBody(
                configuration: ActionButtonConfiguration(label: label, href: href, isPrimary: isPrimary)
            )
        )
    }
}
