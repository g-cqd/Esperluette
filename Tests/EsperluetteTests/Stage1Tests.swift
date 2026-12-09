import AemiHTML
import Esperluette
import EsperluetteCSS
import Testing

// MARK: - Test Fixtures (Site-Level Extension Paradigm)

private struct BadgeConfiguration: Sendable {
    let label: String
}

private struct DefaultBadgeStyle: ComponentStyle {
    static let token = StyleToken("badge")

    func makeBody(configuration: BadgeConfiguration) -> some View {
        Element("span", classes: [Self.token]) {
            Text(configuration.label)
        }
    }
}

private struct PillBadgeStyle: ComponentStyle {
    static let token = StyleToken("pill-badge")

    func makeBody(configuration: BadgeConfiguration) -> some View {
        Element("span", classes: [Self.token]) {
            Text("• \(configuration.label)")
        }
    }
}

private enum BadgeStyleKey: EnvironmentKey {
    static let defaultValue = AnyComponentStyle(DefaultBadgeStyle())
}

extension EnvironmentValues {
    fileprivate var badgeStyle: AnyComponentStyle<BadgeConfiguration> {
        get { self[BadgeStyleKey.self] }
        set { self[BadgeStyleKey.self] = newValue }
    }
}

private struct Badge: ScopedView, StyledComponent {
    let label: String

    static var styles: EsperluetteCSS.StyleSheet {
        EsperluetteCSS.StyleSheet {
            CSSRule.styled(
                layer: .components,
                token: DefaultBadgeStyle.token,
                declarations: [
                    EsperluetteCSS.CSSDeclaration("border-radius", "999px"),
                    EsperluetteCSS.CSSDeclaration("font-size", "0.75rem")
                ]
            )
            CSSRule.styled(
                layer: .overrides,
                token: PillBadgeStyle.token,
                declarations: [
                    EsperluetteCSS.CSSDeclaration("border-radius", "999px"),
                    EsperluetteCSS.CSSDeclaration("font-size", "0.75rem")
                ]
            )
            // Intentionally unused token to verify dead-rule tree-shaking.
            CSSRule.styled(
                layer: .components,
                token: StyleToken("unused-ghost"),
                declarations: [EsperluetteCSS.CSSDeclaration("display", "none")]
            )
        }
    }

    func body(in scope: RenderScope) -> some View {
        ModifierContent(scope.environment.badgeStyle.makeBody(configuration: BadgeConfiguration(label: label)))
    }
}

private struct SamplePage: Page {
    static let routePath = "/"

    var metadata: PageMetadata {
        PageMetadata(title: "Example Site", description: "Static site fixture.")
    }

    var body: some View {
        Element("main", classes: [StyleToken("page")]) {
            Heading(1, "Example Site")
            Paragraph("Swift & Web.")
            Badge(label: "Soon")
            Link("Archive", href: "/archive")
            Link("Partner", href: "https://partner.example")
            Link("Fediverse", href: "https://social.example/@user", rel: ["me"])
            Link("Email", href: "mailto:hello@example.org")
            ObfuscatedText("+1 555 010 2030", ariaLabel: "Phone")
        }
        .preference(key: HeadPreferenceKey.self, value: [.jsonLD("{\"@type\":\"Person\"}")])
    }
}

// MARK: - Tests

@Suite("Stage 1 · Core, CSS Linker & HTML5")
struct Stage1Tests {
    private let route = RouteContext(
        siteHost: "example.org",
        siteBaseURL: "https://example.org",
        path: "/",
        locale: .english,
        alternateLocales: [.english: "/", .french: "/fr/"]
    )

    @Test("SIMD HTMLWriter escapes hostile text and attribute payloads")
    func simdEscaping() {
        var writer = HTMLWriter()
        writer.element("a", attributes: [("title", #"x" 'y' <z> & w"#)]) {
            $0.appendEscapedText("<script>alert(\"a & b\")</script>")
        }
        #expect(
            writer.string
                == #"<a title="x&quot; &#39;y&#39; &lt;z&gt; &amp; w">&lt;script&gt;alert("a &amp; b")&lt;/script&gt;</a>"#
        )
    }

    @Test("External and cross-domain links receive target=_blank while preserving rel=me")
    func externalLinksPolicy() {
        let rendered = PageRenderer.render(
            SamplePage(),
            scope: RenderScope(route: route, mode: .debug)
        )
        #expect(rendered.html.contains(#"<a href="/archive">Archive</a>"#))
        #expect(rendered.html.contains(#"<a href="mailto:hello@example.org">Email</a>"#))
        #expect(
            rendered.html.contains(#"<a href="https://partner.example" target="_blank" rel="noopener noreferrer">"#)
        )
        #expect(
            rendered.html.contains(
                #"<a href="https://social.example/@user" target="_blank" rel="me noopener noreferrer">"#
            )
        )
        #expect(rendered.externalLinks.count == 2)
    }

    @Test("ObfuscatedText keeps raw phone digits out of HTML source")
    func obfuscatedContact() {
        let rendered = PageRenderer.render(
            SamplePage(),
            scope: RenderScope(route: route, mode: .debug)
        )
        #expect(!rendered.html.contains("555 010"))
        #expect(!rendered.html.contains("2030"))
        #expect(rendered.linkedCSS.css.contains("::before{content:"))
        #expect(rendered.linkedCSS.css.contains("::after{content:"))
    }

    @Test("Debug build preserves semantic class names, tree-shakes unused rules, and hashes inline CSP")
    func cssLinkingDebugTreeShake() {
        let baseStyles: [CSSRule] = [
            .styled(layer: .layout, token: StyleToken("page"), declarations: [CSSDeclaration("margin-inline", "auto")]),
            .styled(layer: .components, token: StyleToken("card"), declarations: [CSSDeclaration("padding", "1rem")])
        ]
        let rendered = PageRenderer.render(
            SamplePage(),
            scope: RenderScope(route: route, mode: .debug),
            baseStyles: baseStyles
        )
        #expect(rendered.html.contains(#"class="page""#))
        #expect(rendered.html.contains(#"class="badge""#))
        #expect(!rendered.linkedCSS.css.contains("unused-ghost"))
        #expect(!rendered.linkedCSS.css.contains(".card"))
        #expect(rendered.linkedCSS.prunedRuleCount >= 2)
        #expect(rendered.styleCSPHash?.hasPrefix("'sha256-") == true)
    }

    @Test("Release build compacts class names across HTML & CSS")
    func cssReleaseCompaction() {
        let baseStyles: [CSSRule] = [
            .styled(layer: .layout, token: StyleToken("page"), declarations: [CSSDeclaration("margin-inline", "auto")])
        ]
        let rendered = PageRenderer.render(
            SamplePage(),
            scope: RenderScope(route: route, mode: .release),
            baseStyles: baseStyles
        )
        #expect(!rendered.html.contains(#"class="page""#))
        #expect(!rendered.html.contains(#"class="badge""#))
        #expect(rendered.linkedCSS.classMap["page"] == "a")
        #expect(rendered.linkedCSS.classMap["badge"] == "b")
        #expect(rendered.html.contains(#"class="a""#))
        #expect(rendered.linkedCSS.css.contains(".a{margin-inline:auto}"))
        #expect(rendered.linkedCSS.css.contains(".b{border-radius:999px;font-size:0.75rem}"))
    }

    @Test("Rendered release document parses cleanly with AemiHTML")
    func renderedHTML5DOM() {
        let rendered = PageRenderer.render(SamplePage(), scope: RenderScope(route: route, mode: .release))
        let doc = HTMLParser.parse(Array(rendered.html.utf8))
        let nodes = doc.preorder().nodes
        #expect(nodes.filter { doc.isElement($0, "h1") }.count == 1)
        #expect(nodes.filter { doc.isElement($0, "main") }.count == 1)
    }

    @Test("ComponentStyle supersedes component markup and CSS via EnvironmentValues")
    func componentStyleSuperseding() {
        var session = RenderSession()
        let scope = RenderScope(route: route, mode: .debug)
        let view = Badge(label: "Beta")
            .environment(\.badgeStyle, AnyComponentStyle(PillBadgeStyle()))
        ViewRenderer.render(view, into: &session, scope: scope)
        #expect(session.html.string == #"<span class="pill-badge">• Beta</span>"#)
    }

    @Test("CSSLinker merges selectors with identical declarations inside the same layer")
    func selectorDeduplication() {
        let a = StyleToken("alpha")
        let b = StyleToken("beta")
        var compactor = ClassCompactor()
        _ = compactor.resolve(a, mode: .release)
        _ = compactor.resolve(b, mode: .release)
        let rules: [CSSRule] = [
            .styled(layer: .components, token: a, declarations: [CSSDeclaration("display", "grid")]),
            .styled(layer: .components, token: b, declarations: [CSSDeclaration("display", "grid")])
        ]
        let linked = CSSLinker.link(rules: rules, usedTokens: [a, b], mode: .release, compactor: compactor)
        #expect(linked.mergedSelectorCount == 1)
        #expect(linked.css.contains(".a,.b{display:grid}"))
    }
}
