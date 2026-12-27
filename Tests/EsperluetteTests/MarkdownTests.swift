import AemiHTML
import Esperluette
import Testing

@Suite("Stage 3b · Markdown & AemiLexers Syntax Highlighting")
struct MarkdownTests {
    private static let samplePost = #"""
        ---
        title: "Bridge Note"
        date: 2024-04-10
        ---

        Using SwiftUI and UIKit together[^1] with [external docs](https://developer.apple.com) and [local](/archive).

        ```swift
        // Bridge protocol
        public struct BridgeView: Sendable {
            let title = "Hello"
        }
        ```

        | Feature | Status |
        | :--- | ---: |
        | Footnotes | Done |

        [^1]: See the [reference](https://swift.org) for details.
        *[UIKit]: Apple User Interface Kit
        """#

    @Test("Renders front matter, bidirectional footnotes, abbreviations, and external link policy")
    func markdownFootnotesAndAbbreviations() {
        let rendered = MarkdownHTMLRenderer.render(Self.samplePost, siteHost: "example.org")
        #expect(rendered.frontMatter?.contains("Bridge Note") == true)
        #expect(rendered.footnoteCount == 1)
        #expect(rendered.readingMinutes >= 1)
        #expect(rendered.html.contains(##"<sup class="fn-ref" id="fnref-1"><a href="#fn-1""##))
        #expect(rendered.html.contains(##"<li id="fn-1">"##))
        #expect(rendered.html.contains(##"class="fn-back" href="#fnref-1""##))
        #expect(rendered.html.contains(#"<abbr title="Apple User Interface Kit">UIKit</abbr>"#))
        #expect(
            rendered.html.contains(#"<a href="https://developer.apple.com" target="_blank" rel="noopener noreferrer">"#)
        )
        #expect(rendered.html.contains(#"<a href="/archive">local</a>"#))
    }

    @Test("Highlights Swift via AemiLexers, emits GFM tables, and parses cleanly with AemiHTML")
    func markdownHighlightingAndTables() {
        let rendered = MarkdownHTMLRenderer.render(Self.samplePost, siteHost: "example.org")
        #expect(rendered.html.contains(#"<span class="tok-comment">// Bridge protocol</span>"#))
        #expect(rendered.html.contains(#"<span class="tok-kw">public</span>"#))
        #expect(rendered.html.contains(#"<span class="tok-type">Sendable</span>"#))
        #expect(rendered.html.contains(#"<span class="tok-string">"Hello"</span>"#))
        #expect(rendered.html.contains("<table>"))
        let doc = HTMLParser.parse(Array("<!doctype html><html><body>\(rendered.html)</body></html>".utf8))
        #expect(doc.preorder().nodes.filter { doc.isElement($0, "table") }.count == 1)
    }

    @Test("MarkdownView embeds rendered Markdown inside a Page")
    func markdownViewInPage() {
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: "/post")
        var session = RenderSession()
        ViewRenderer.render(
            MarkdownView("Hello **world**."),
            into: &session,
            scope: RenderScope(route: route, mode: .debug)
        )
        #expect(session.html.string == #"<div class="prose"><p>Hello <strong>world</strong>.</p></div>"#)
    }

    @Test("MarkdownView(rendered:tag:) avoids double-parsing and supports .article with typed [CSSClass]")
    func markdownViewPreRenderedArticle() {
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: "/guide")
        let md = "## Overview\n\nZero-copy `Span<u8>`."
        let rendered = MarkdownHTMLRenderer.render(md, siteHost: route.siteHost)
        #expect(rendered.headings.count == 1)

        var session = RenderSession()
        let proseClass = CSSClass("doc-prose")
        ViewRenderer.render(
            MarkdownView(rendered: rendered, markdownFallback: md, tag: .article, classes: [proseClass]),
            into: &session,
            scope: RenderScope(route: route, mode: .debug)
        )
        #expect(session.html.string.hasPrefix(#"<article class="doc-prose">"#))
        #expect(session.html.string.hasSuffix("</article>"))
        #expect(session.html.string.contains("<code>Span&lt;u8&gt;</code>"))
    }

    @Test("InlineMarkdownView strips outer <p>...</p> and renders inside typed <span>")
    func inlineMarkdownViewStripsParagraph() {
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: "/docs")
        let leadClass = CSSClass("lead-copy")
        var session = RenderSession()
        ViewRenderer.render(
            InlineMarkdownView("Fast **verified** `al` with [link](/ref).", classes: [leadClass]),
            into: &session,
            scope: RenderScope(route: route, mode: .debug)
        )
        #expect(
            session.html.string
                == #"<span class="lead-copy">Fast <strong>verified</strong> <code>al</code> with <a href="/ref">link</a>.</span>"#
        )
        #expect(!session.html.string.contains("<p>"))
    }

    @Test("HighlightedCodeView and HighlightedPreView wrap CodeHighlighter with typed CSSClass")
    func highlightedCodeAndPreViews() {
        let route = RouteContext(siteHost: "example.org", siteBaseURL: "https://example.org", path: "/code")
        let src = "public struct Point { let x = 42 }"
        let preCls = CSSClass("code-block")
        let codeCls = CSSClass("code-inner")

        var inlineSession = RenderSession()
        ViewRenderer.render(
            HighlightedCodeView(src, language: "swift", classes: [codeCls]),
            into: &inlineSession,
            scope: RenderScope(route: route, mode: .debug)
        )
        #expect(inlineSession.html.string.hasPrefix(#"<code class="code-inner language-swift">"#))
        #expect(inlineSession.html.string.contains(#"<span class="tok-kw">public</span>"#))
        #expect(inlineSession.html.string.contains(#"<span class="tok-num">42</span>"#))
        #expect(inlineSession.html.string.hasSuffix("</code>"))

        var blockSession = RenderSession()
        ViewRenderer.render(
            HighlightedPreView(src, language: "swift", preClasses: [preCls], codeClasses: [codeCls]),
            into: &blockSession,
            scope: RenderScope(route: route, mode: .debug)
        )
        #expect(
            blockSession.html.string.hasPrefix(
                #"<pre class="code-block"><code class="code-inner language-swift">"#
            )
        )
        #expect(blockSession.html.string.contains(#"<span class="tok-type">Point</span>"#))
        #expect(blockSession.html.string.hasSuffix("</code></pre>"))
    }

    @Test("Blocks javascript: URLs, escapes raw HTML by default, and rejects assetsRoot path traversal")
    func markdownSecurityHardening() {
        let hostile = """
            [click](javascript:alert(1))
            [bs](/\\evil.example/x)
            ![img](javascript:alert(2))
            ![escape](asset:../../etc/passwd)
            <script>alert(3)</script>
            Inline <img src=x onerror=alert(4)> tag.
            """
        let rendered = MarkdownHTMLRenderer.render(hostile, assetsRoot: "/tmp/esperluette-assets-nonexistent")
        #expect(!rendered.html.lowercased().contains("javascript:"))
        #expect(!rendered.html.contains("/\\evil.example"))
        #expect(!rendered.html.contains("<script>"))
        #expect(rendered.html.contains("&lt;script&gt;"))
        #expect(!rendered.html.contains("onerror=alert(4)>"))
        #expect(!rendered.html.contains("/etc/passwd"))

        // Opt-in trusted raw HTML still works when explicitly enabled.
        let trusted = MarkdownHTMLRenderer.render("<aside>Note</aside>", allowRawHTML: true)
        #expect(trusted.html.contains("<aside>Note</aside>"))
    }

    @Test("Renders inline and display LaTeX math to native MathML Core without JavaScript")
    func rendersMathToMathMLCore() {
        let md = """
            Euler: $e^{i\\pi} + 1 = 0$.

            $$
            \\frac{-b \\pm \\sqrt{b^2 - 4ac}}{2a}
            $$
            """
        let rendered = MarkdownHTMLRenderer.render(md)
        #expect(rendered.html.contains("<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"inline\">"))
        #expect(rendered.html.contains("<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">"))
        #expect(rendered.html.contains("<mfrac>") && rendered.html.contains("<msqrt>"))
    }
}
