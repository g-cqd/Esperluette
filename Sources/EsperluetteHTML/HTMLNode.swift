public import AemiCSS
public import EsperluetteCore

/// Internal, type-erased renderable tree node backing all compile-time WHATWG HTML5 DSL categories.
public indirect enum HTMLTreeEntry: Sendable {
    case element(
        tag: String,
        isVoid: Bool,
        isAnchor: Bool,
        attributes: [HTMLAttribute],
        children: [HTMLTreeEntry]
    )
    case text(HTMLTextValue)
    case rawHTML(String, markdownFallback: String)
    case svg(SVGNode)
    case view(any View)
    case environment(mutation: @Sendable (inout EnvironmentValues) -> Void, children: [HTMLTreeEntry])

    public func render(into session: inout RenderSession, scope: RenderScope) {
        switch self {
            case .text(let value):
                let resolved = value.resolve(in: scope)
                session.html.appendEscapedText(resolved)
                session.twinText(resolved)
            case .rawHTML(let html, let md):
                session.html.appendRaw(html)
                session.twinRaw(md)
            case .svg(let svgNode):
                svgNode.renderHTML(into: &session, scope: scope)
            case .view(let anyView):
                renderExistentialView(anyView, into: &session, scope: scope)
            case .environment(let mutation, let children):
                let childScope = scope.withEnvironment(mutation)
                RenderScope.$current.withValue(childScope) {
                    for child in children { child.render(into: &session, scope: childScope) }
                }
            case .element(let tag, let isVoid, let isAnchor, let attributes, let children):
                let resolvedAttrs = Self.resolveAttributes(
                    attributes,
                    isAnchor: isAnchor,
                    session: &session,
                    scope: scope
                )
                session.html.openTag(tag, attributes: resolvedAttrs)
                session.twinOpen(tag: tag, attributes: resolvedAttrs, isVoid: isVoid, scope: scope)
                if !isVoid {
                    for child in children { child.render(into: &session, scope: scope) }
                    session.html.closeTag(tag)
                    session.twinClose()
                }
        }
    }

    private static func resolveAttributes(
        _ attributes: [HTMLAttribute],
        isAnchor: Bool,
        session: inout RenderSession,
        scope: RenderScope
    ) -> [(String, String?)] {
        var resolved: [(String, String?)] = []
        var classes: [String] = []
        var relTokens: [String] = []
        var hrefValue: String?
        var hasTarget = false

        for attr in attributes {
            switch attr.kind {
                case .classList(let list):
                    for entry in list.entries {
                        switch entry {
                            case .cssClass(let c):
                                classes.append(session.emitCSSClassName(for: c, mode: scope.mode))
                            case .raw(let s):
                                classes.append(s)
                        }
                    }
                case .rel(let tokens):
                    for t in tokens where !relTokens.contains(t.rawValue) {
                        relTokens.append(t.rawValue)
                    }
                case .named(let name, let val):
                    let str = val?.resolve(in: scope)
                    if name == "class", let str {
                        classes.append(contentsOf: str.split(whereSeparator: \.isWhitespace).map(String.init))
                    } else if name == "rel", let str {
                        for part in str.split(whereSeparator: \.isWhitespace).map(String.init)
                        where !relTokens.contains(part) {
                            relTokens.append(part)
                        }
                    } else {
                        if name == "href" { hrefValue = str }
                        if name == "target" { hasTarget = true }
                        resolved.append((name, str))
                    }
            }
        }

        if isAnchor, let href = hrefValue,
            scope.environment.externalLinkPolicy.openInNewTab,
            ExternalLinkPolicy.isExternal(href: href, siteHost: scope.route.siteHost)
        {
            session.recordExternalLink(href)
            if !hasTarget { resolved.append(("target", "_blank")) }
            for required in ["noopener", "noreferrer"] where !relTokens.contains(required) {
                relTokens.append(required)
            }
        }

        if !classes.isEmpty {
            resolved.append(("class", classes.joined(separator: " ")))
        }
        if !relTokens.isEmpty {
            resolved.append(("rel", relTokens.joined(separator: " ")))
        }
        return resolved
    }
}

private func renderExistentialView<V: View>(_ view: V, into session: inout RenderSession, scope: RenderScope) {
    ViewRenderer.render(view, into: &session, scope: scope)
}

/// Shared protocol for every compile-time WHATWG HTML5 content-category node (`HTMLFlow`,
/// `HTMLPhrasing`, `HTMLInteractiveSafe`, `HTMLListItems`, `HTMLDescriptionItems`,
/// `HTMLHead`, etc.), supplying SwiftUI-style trailing modifiers and `View` conformance.
public protocol HTMLCategoryNode: HTMLPrimitive {
    var entries: [HTMLTreeEntry] { get }
    init(_ entries: [HTMLTreeEntry])
}

extension HTMLCategoryNode {
    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        for entry in entries { entry.render(into: &session, scope: scope) }
    }

    /// Appends a typed ``HTMLAttribute`` to the most recently added element in this node chain.
    public func attr(_ attribute: HTMLAttribute) -> Self {
        guard let last = entries.last else { return self }
        guard case .element(let tag, let isVoid, let isAnchor, let attrs, let children) = last else {
            return self
        }
        let updated = HTMLTreeEntry.element(
            tag: tag,
            isVoid: isVoid,
            isAnchor: isAnchor,
            attributes: attrs + [attribute],
            children: children
        )
        return Self(Array(entries.dropLast()) + [updated])
    }

    public func attr(when condition: Bool, _ attribute: HTMLAttribute) -> Self {
        condition ? attr(attribute) : self
    }

    public func id(_ value: String) -> Self { attr(.id(value)) }
    public func `class`(_ cssClasses: CSSClass...) -> Self { attr(.classes(ClassList(cssClasses))) }
    public func `class`(when condition: Bool, _ cssClasses: CSSClass...) -> Self {
        condition ? attr(.classes(ClassList(cssClasses))) : self
    }
    public func classes(_ list: ClassList) -> Self { attr(.classes(list)) }
    public func classes(_ cssClasses: CSSClass...) -> Self { attr(.classes(ClassList(cssClasses))) }
    public func role(_ role: ARIARole) -> Self { attr(.role(role)) }
    public func aria(_ attribute: ARIAAttribute, _ value: HTMLTextValue) -> Self { attr(.aria(attribute, value)) }
    public func ariaLabel(_ value: HTMLTextValue) -> Self { attr(.aria(.label, value)) }
    public func ariaLabel(_ verbatim: String) -> Self { attr(.aria(.label, .verbatim(verbatim))) }
    public func ariaLabelledBy(_ id: String) -> Self { attr(.aria(.labelledby, .verbatim(id))) }
    public func ariaDescribedBy(_ id: String) -> Self { attr(.aria(.describedby, .verbatim(id))) }
    public func ariaCurrent(_ value: ARIACurrent?) -> Self { value.map { attr(.ariaCurrent($0)) } ?? self }
    public func ariaHidden(_ value: Bool = true) -> Self { attr(.ariaHidden(value)) }
    public func tabIndex(_ value: Int) -> Self { attr(.tabIndex(value)) }
    public func title(_ value: HTMLTextValue) -> Self { attr(.title(value)) }
    public func title(_ verbatim: String) -> Self { attr(.title(.verbatim(verbatim))) }
    public func data(_ key: String, _ value: String) -> Self { attr(.data(key, value)) }
    public func markdownSkip() -> Self { attr(.data("markdown", "skip")) }
    public func lang(_ locale: LocaleIdentifier) -> Self { attr(.lang(locale)) }
    public func hreflang(_ locale: LocaleIdentifier) -> Self { attr(.custom("hreflang", locale.languageCode)) }
    public func target(_ target: HTMLTarget) -> Self { attr(.target(target)) }
    public func download(_ filename: String? = nil) -> Self { attr(.download(filename)) }
    public func loading(_ mode: String) -> Self { attr(.custom("loading", mode)) }
    public func lazy() -> Self { attr(.custom("loading", "lazy")) }
    public func name(_ value: String) -> Self { attr(.custom("name", value)) }
    public func value(_ value: String) -> Self { attr(.value(value)) }
    public func checked(_ isChecked: Bool = true) -> Self { isChecked ? attr(.custom("checked", nil)) : self }
    public func `for`(_ target: String) -> Self { attr(.for(target)) }
    public func rel(_ rels: HTMLLinkRel...) -> Self {
        var copy = self
        for r in rels { copy = copy.attr(.rel(r)) }
        return copy
    }
}

/// `@dynamicMemberLookup` scoped CSS class accessor synthesized by `@Component`, allowing
/// `parts.header`, `parts.badge`, etc. without declaring a boilerplate class enum.
@dynamicMemberLookup
public struct ComponentParts: Sendable, Hashable {
    public let prefix: String

    public init(prefix: String) {
        self.prefix = prefix
    }

    public subscript(dynamicMember name: String) -> CSSClass {
        CSSClass("\(prefix)-\(name)")
    }
}

/// Protocol adopted by `@Component` views carrying co-located `AemiCSS.StyleSheet` rules
/// automatically collected during page rendering and optimized by `AemiCSSOptimizer`.
public protocol AemiStyledComponent: View {
    static var scopedClass: CSSClass { get }
    static var parts: ComponentParts { get }
    static var styleSheet: StyleSheet { get }
}

extension AemiStyledComponent {
    public static var parts: ComponentParts { ComponentParts(prefix: scopedClass.name) }
    public static var styleSheet: StyleSheet { StyleSheet() }
}

/// Helper to build a single element entry with optional `id`, `classes`, and variadic attributes.
public func makeElementEntry(
    tag: String,
    isVoid: Bool = false,
    isAnchor: Bool = false,
    id: String? = nil,
    classes: ClassList = ClassList(),
    extra: [HTMLAttribute] = [],
    attrs: [HTMLAttribute] = [],
    children: [HTMLTreeEntry] = []
) -> HTMLTreeEntry {
    var all: [HTMLAttribute] = []
    if let id { all.append(.id(id)) }
    if !classes.isEmpty { all.append(.classes(classes)) }
    all.append(contentsOf: extra)
    all.append(contentsOf: attrs)
    if tag == "img",
        !all.contains(where: {
            if case .named("decoding", _) = $0.kind { true } else { false }
        })
    {
        all.append(.custom("decoding", "async"))
    }
    return .element(tag: tag, isVoid: isVoid, isAnchor: isAnchor, attributes: all, children: children)
}
