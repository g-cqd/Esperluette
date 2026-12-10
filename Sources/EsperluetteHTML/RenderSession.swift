public import AemiCSS
public import EsperluetteCSS
public import EsperluetteCore

/// Mutable state threaded across a single HTML + Markdown page render pass.
public struct RenderSession: Sendable {
    public var html: HTMLWriter
    public var markdown: String
    var twin = MarkdownTwinEmitter()
    public var preferences: PreferenceValues
    public var compactor: ClassCompactor
    public var cssClassMap: [CSSClass: String]
    public private(set) var externalLinks: [String] = []
    public private(set) var aemiComponentStyles: [AemiCSS.StyleSheet] = []
    private var registeredStyleTypes: Set<ObjectIdentifier> = []

    public init(cssClassMap: [CSSClass: String] = [:]) {
        self.html = HTMLWriter()
        self.markdown = ""
        self.preferences = PreferenceValues()
        self.compactor = ClassCompactor()
        self.cssClassMap = cssClassMap
    }

    public mutating func registerStyles<S: StyledComponent>(for type: S.Type) {
        let id = ObjectIdentifier(type)
        guard registeredStyleTypes.insert(id).inserted else { return }
        preferences.contribute(StyleSheetPreferenceKey.self, value: S.styles.rules)
    }

    public mutating func registerAemiStyles<S: AemiStyledComponent>(for type: S.Type) {
        let id = ObjectIdentifier(type)
        guard registeredStyleTypes.insert(id).inserted else { return }
        let sheet = S.styleSheet
        if !sheet.entries.isEmpty {
            aemiComponentStyles.append(sheet)
        }
    }

    public mutating func emitClassName(for token: StyleToken, mode: RenderMode) -> String {
        preferences.contribute(UsedTokensPreferenceKey.self, value: [token])
        return compactor.resolve(token, mode: mode)
    }

    public mutating func emitCSSClassName(for cssClass: CSSClass, mode: RenderMode) -> String {
        if mode == .release, !cssClass.preserveName, let mapped = cssClassMap[cssClass] {
            return mapped
        }
        return cssClass.name
    }

    public mutating func recordExternalLink(_ href: String) {
        externalLinks.append(href)
    }

    // MARK: - Markdown twin

    mutating func twinOpen(tag: String, attributes: [(String, String?)], isVoid: Bool, scope: RenderScope) {
        let resolved = Self.absolutizingLinks(attributes, scope: scope)
        markdown += twin.open(tag: tag, attributes: resolved, isVoid: isVoid)
    }

    mutating func twinClose() {
        markdown += twin.close()
    }

    /// Escaped text node (collapsed whitespace outside `<pre>`).
    mutating func twinText(_ text: String) {
        guard !twin.isSuppressed else { return }
        if twin.isPreformatted {
            markdown += text
        } else {
            markdown += MarkdownTwinEmitter.escapeText(
                MarkdownTwinEmitter.collapseWhitespace(text),
                inTable: twin.isInTable
            )
        }
    }

    /// Trusted Markdown appended verbatim (rendered-Markdown fallbacks).
    mutating func twinRaw(_ text: String) {
        guard !twin.isSuppressed, !text.isEmpty else { return }
        markdown += "\n\n" + text + "\n\n"
    }

    private static func absolutizingLinks(_ attributes: [(String, String?)], scope: RenderScope) -> [(String, String?)]
    {
        attributes.map { name, value in
            guard name == "href" || name == "src", let value else { return (name, value) }
            if value.hasPrefix("//") { return (name, "https:" + value) }
            if value.hasPrefix("/") { return (name, scope.route.siteBaseURL + value) }
            if value.hasPrefix("#") { return (name, scope.route.siteBaseURL + scope.route.path + value) }
            return (name, value)
        }
    }
}
