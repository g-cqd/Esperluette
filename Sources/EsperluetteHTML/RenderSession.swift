public import EsperluetteCSS
public import EsperluetteCore

/// Mutable state threaded across a single HTML + Markdown page render pass.
public struct RenderSession: Sendable {
    public var html: HTMLWriter
    public var markdown: String
    public var preferences: PreferenceValues
    public var compactor: ClassCompactor
    public private(set) var externalLinks: [String] = []
    private var registeredStyleTypes: Set<ObjectIdentifier> = []

    public init() {
        self.html = HTMLWriter()
        self.markdown = ""
        self.preferences = PreferenceValues()
        self.compactor = ClassCompactor()
    }

    public mutating func registerStyles<S: StyledComponent>(for type: S.Type) {
        let id = ObjectIdentifier(type)
        guard registeredStyleTypes.insert(id).inserted else { return }
        preferences.contribute(StyleSheetPreferenceKey.self, value: S.styles.rules)
    }

    public mutating func emitClassName(for token: StyleToken, mode: RenderMode) -> String {
        preferences.contribute(UsedTokensPreferenceKey.self, value: [token])
        return compactor.resolve(token, mode: mode)
    }

    public mutating func recordExternalLink(_ href: String) {
        externalLinks.append(href)
    }
}
