import AemiHTML
import Esperluette
import Testing

// MARK: - Test Fixtures (Site-Level Extension Paradigm)

private struct BadgeConfiguration: Sendable {
    let label: String
}

private struct DefaultBadgeStyle: ComponentStyle {
    static let cssClass = CSSClass("badge")

    func makeBody(configuration: BadgeConfiguration) -> some View {
        span(configuration.label).class(Self.cssClass)
    }
}

private struct PillBadgeStyle: ComponentStyle {
    static let cssClass = CSSClass("pill-badge")

    func makeBody(configuration: BadgeConfiguration) -> some View {
        span("• \(configuration.label)").class(Self.cssClass)
    }
}

extension EnvironmentValues {
    @Entry fileprivate var badgeStyle: AnyComponentStyle<BadgeConfiguration> = AnyComponentStyle(DefaultBadgeStyle())
}

@Component
private struct Badge: View {
    @Environment(\.badgeStyle) private var badgeStyle
    let label: String

    @Style
    static var style: StyleSheet {
        StyleSheet {
            Layer(.components) {
                Rule(DefaultBadgeStyle.cssClass) {
                    borderRadius(999.px)
                    fontSize(0.75.rem)
                }
                Rule(PillBadgeStyle.cssClass) {
                    borderRadius(999.px)
                    fontSize(0.75.rem)
                }
                Rule(CSSClass("unused-ghost")) {
                    display(.none)
                }
            }
        }
    }

    var body: some View {
        ModifierContent(badgeStyle.makeBody(configuration: BadgeConfiguration(label: label)))
    }
}

@Page("/")
private struct SamplePage {
    static let pageClass = CSSClass("page")

    var metadata: PageMetadata {
        PageMetadata(title: "Example Site", description: "Static site fixture.")
    }

    var body: some View {
        main {
            h1("Example Site")
            p("Swift & Web.")
            Badge(label: "Soon")
            a("Archive", href: "/archive")
            a("Partner", href: "https://partner.example")
            a("Fediverse", href: "https://social.example/@user").rel(.me)
            a("Email", href: "mailto:hello@example.org")
            ObfuscatedText("+1 555 010 2030", ariaLabel: "Phone")
        }
        .class(Self.pageClass)
        .preference(key: HeadPreferenceKey.self, value: [.jsonLD("{\"@type\":\"Person\"}")])
    }
}

// MARK: - Tests

@Suite("Stage 1 · Core, AemiCSS & HTML5")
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

    @Test("ObfuscatedText keeps raw phone digits out of HTML source and contributes AemiCSS rules")
    func obfuscatedContact() {
        let rendered = PageRenderer.render(
            SamplePage(),
            scope: RenderScope(route: route, mode: .debug)
        )
        #expect(!rendered.html.contains("555 010"))
        #expect(!rendered.html.contains("2030"))
        let combinedCSS = rendered.aemiComponentStyles.map { CSSSerializer.serialize($0.flattened()) }.joined()
        #expect(combinedCSS.contains("::before{content:"))
        #expect(combinedCSS.contains("::after{content:"))
    }

    @Test("Rendered release document parses cleanly with AemiHTML and compacts class names via AemiCSS")
    func renderedHTML5DOMAndCompaction() {
        let map: [CSSClass: String] = [SamplePage.pageClass: "a", DefaultBadgeStyle.cssClass: "b"]
        let rendered = PageRenderer.render(
            SamplePage(),
            scope: RenderScope(route: route, mode: .release),
            cssClassMap: map,
            inlineCSS: ".a{margin-inline:auto}.b{border-radius:999px}"
        )
        #expect(rendered.html.contains(#"<main class="a">"#))
        #expect(rendered.html.contains(#"<span class="b">Soon</span>"#))
        #expect(rendered.styleCSPHash?.hasPrefix("'sha256-") == true)

        let doc = HTMLParser.parse(Array(rendered.html.utf8))
        let nodes = doc.preorder().nodes
        #expect(nodes.filter { doc.isElement($0, "h1") }.count == 1)
        #expect(nodes.filter { doc.isElement($0, "main") }.count == 1)
    }

    @Test("ComponentStyle supersedes component markup via @Entry EnvironmentValues")
    func componentStyleSuperseding() {
        var session = RenderSession()
        let scope = RenderScope(route: route, mode: .debug)
        let view = Badge(label: "Beta")
            .environment(\.badgeStyle, AnyComponentStyle(PillBadgeStyle()))
        ViewRenderer.render(view, into: &session, scope: scope)
        #expect(session.html.string == #"<span class="pill-badge">• Beta</span>"#)
    }
}
