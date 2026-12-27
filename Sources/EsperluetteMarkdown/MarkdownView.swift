public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Semantic HTML container element emitted by ``MarkdownView``.
public enum MarkdownContainerTag: Sendable, Hashable {
    case div
    case article
}

/// Declarative SwiftUI-like view that renders Markdown source (or a pre-rendered
/// ``RenderedMarkdown`` artifact) through `AemiMarkdown` + `AemiLexers` while respecting the
/// enclosing `@Environment` route host and external link policy.
public struct MarkdownView: View {
    @Environment(\.route) private var route
    @Environment(\.externalLinkPolicy) private var externalLinkPolicy

    public let source: String
    public let rendered: RenderedMarkdown?
    public let tag: MarkdownContainerTag
    public let classes: ClassList
    public let allowRawHTML: Bool

    public init(
        _ source: String,
        tag: MarkdownContainerTag = .div,
        classes: ClassList = "prose",
        allowRawHTML: Bool = false
    ) {
        self.source = source
        self.rendered = nil
        self.tag = tag
        self.classes = classes
        self.allowRawHTML = allowRawHTML
    }

    public init(
        _ source: String,
        tag: MarkdownContainerTag = .div,
        classes: [CSSClass],
        allowRawHTML: Bool = false
    ) {
        self.init(source, tag: tag, classes: ClassList(classes), allowRawHTML: allowRawHTML)
    }

    /// Renders a pre-computed ``RenderedMarkdown`` without parsing the Markdown source a second
    /// time (ideal when a page already extracted `rendered.headings` or `rendered.readingMinutes`).
    public init(
        rendered: RenderedMarkdown,
        markdownFallback: String = "",
        tag: MarkdownContainerTag = .div,
        classes: ClassList = ClassList()
    ) {
        self.source = markdownFallback
        self.rendered = rendered
        self.tag = tag
        self.classes = classes
        self.allowRawHTML = false
    }

    /// Renders a pre-computed ``RenderedMarkdown`` with typed `[CSSClass]` classes.
    public init(
        rendered: RenderedMarkdown,
        markdownFallback: String = "",
        tag: MarkdownContainerTag = .div,
        classes: [CSSClass]
    ) {
        self.init(
            rendered: rendered,
            markdownFallback: markdownFallback,
            tag: tag,
            classes: ClassList(classes)
        )
    }

    public var body: some View {
        let artifact =
            rendered
            ?? MarkdownHTMLRenderer.render(
                source,
                siteHost: route.siteHost,
                openExternalInNewTab: externalLinkPolicy.openInNewTab,
                allowRawHTML: allowRawHTML
            )
        switch tag {
            case .div:
                div(classes: classes) {
                    rawHTML(artifact.html, markdownFallback: source)
                }
            case .article:
                article(classes: classes) {
                    rawHTML(artifact.html, markdownFallback: source)
                }
        }
    }
}

/// Declarative view that renders a single inline Markdown snippet (emphasis, inline code, links,
/// inline math) inside a semantic `<span>` without outer `<p>...</p>` paragraph wrappers.
public struct InlineMarkdownView: HTMLPrimitive {
    public typealias Body = Never

    public let source: String
    public let classes: ClassList
    public let allowRawHTML: Bool

    public init(
        _ source: String,
        classes: ClassList = ClassList(),
        allowRawHTML: Bool = false
    ) {
        self.source = source
        self.classes = classes
        self.allowRawHTML = allowRawHTML
    }

    public init(
        _ source: String,
        classes: [CSSClass],
        allowRawHTML: Bool = false
    ) {
        self.init(source, classes: ClassList(classes), allowRawHTML: allowRawHTML)
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let rendered = MarkdownHTMLRenderer.render(
            source,
            siteHost: scope.route.siteHost,
            openExternalInNewTab: scope.environment.externalLinkPolicy.openInNewTab,
            allowRawHTML: allowRawHTML
        )
        let inlineHTML = Self.unwrapSingleParagraph(rendered.html)
        let entry = makeElementEntry(
            tag: "span",
            classes: classes,
            children: [.rawHTML(inlineHTML, markdownFallback: source)]
        )
        entry.render(into: &session, scope: scope)
    }

    private static func unwrapSingleParagraph(_ html: String) -> String {
        let trimmed = trimWhitespace(html)
        guard trimmed.hasPrefix("<p>"), trimmed.hasSuffix("</p>") else { return trimmed }
        let inner = String(trimmed.dropFirst(3).dropLast(4))
        // Keep multiple paragraphs intact; only unwrap when the whole fragment is a single `<p>...</p>`.
        guard !inner.contains("</p>") else { return trimmed }
        return inner
    }

    private static func trimWhitespace(_ s: String) -> String {
        var start = s.startIndex
        var end = s.endIndex
        while start < end, s[start].isWhitespace || s[start].isNewline {
            start = s.index(after: start)
        }
        while end > start {
            let prev = s.index(before: end)
            guard s[prev].isWhitespace || s[prev].isNewline else { break }
            end = prev
        }
        return String(s[start ..< end])
    }
}

/// Declarative typed `<code>` view highlighted at build time via ``CodeHighlighter`` (`AemiLexers`)
/// with zero `rawHTML(...)` calls at consumer call sites.
public struct HighlightedCodeView: HTMLPrimitive {
    public typealias Body = Never

    public let source: String
    public let language: String
    public let classes: ClassList

    public init(_ source: String, language: String, classes: ClassList = ClassList()) {
        self.source = source
        self.language = language
        self.classes = classes
    }

    public init(_ source: String, language: String, classes: [CSSClass]) {
        self.init(source, language: language, classes: ClassList(classes))
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let highlighted = Self.renderHighlightedHTML(source, language: language)
        let resolvedClasses = Self.mergedCodeClasses(classes, language: language)
        let entry = makeElementEntry(
            tag: "code",
            classes: resolvedClasses,
            children: [.rawHTML(highlighted, markdownFallback: source)]
        )
        entry.render(into: &session, scope: scope)
    }

    static func renderHighlightedHTML(_ source: String, language: String) -> String {
        var writer = HTMLWriter()
        CodeHighlighter.highlight(source, infoString: language, into: &writer)
        return writer.string
    }

    static func mergedCodeClasses(_ classes: ClassList, language: String) -> ClassList {
        let langToken =
            language.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "," }).first.map(String.init) ?? ""
        guard !langToken.isEmpty else { return classes }
        let langClass = "language-\(langToken)"
        let alreadyPresent = classes.entries.contains { entry in
            switch entry {
                case .cssClass(let c): c.name == langClass
                case .raw(let r): r == langClass
            }
        }
        guard !alreadyPresent else { return classes }
        return ClassList(classes.entries + [.raw(langClass)])
    }
}

/// Declarative typed `<pre><code>` block highlighted at build time via ``CodeHighlighter``
/// (`AemiLexers`), preserving Markdown twin fenced code blocks (` ```lang ... ``` `) and zero
/// caller `rawHTML(...)`.
public struct HighlightedPreView: HTMLPrimitive {
    public typealias Body = Never

    public let source: String
    public let language: String
    public let preClasses: ClassList
    public let codeClasses: ClassList

    public init(
        _ source: String,
        language: String,
        preClasses: ClassList = ClassList(),
        codeClasses: ClassList = ClassList()
    ) {
        self.source = source
        self.language = language
        self.preClasses = preClasses
        self.codeClasses = codeClasses
    }

    public init(
        _ source: String,
        language: String,
        preClasses: [CSSClass] = [],
        codeClasses: [CSSClass] = []
    ) {
        self.init(
            source,
            language: language,
            preClasses: ClassList(preClasses),
            codeClasses: ClassList(codeClasses)
        )
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let highlighted = HighlightedCodeView.renderHighlightedHTML(source, language: language)
        let resolvedCodeClasses = HighlightedCodeView.mergedCodeClasses(codeClasses, language: language)
        let mdFence = "```\(language)\n\(source)\n```"
        let codeEntry = makeElementEntry(
            tag: "code",
            classes: resolvedCodeClasses,
            children: [.rawHTML(highlighted, markdownFallback: mdFence)]
        )
        let preEntry = makeElementEntry(
            tag: "pre",
            classes: preClasses,
            children: [codeEntry]
        )
        preEntry.render(into: &session, scope: scope)
    }
}
