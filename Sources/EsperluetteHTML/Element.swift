public import EsperluetteCSS
public import EsperluetteCore

/// Generic, extensible HTML5 element primitive that powers both built-in semantic views and
/// custom components authored in consuming sites.
public struct Element<Content: View>: HTMLPrimitive {
    public typealias Body = Never

    public let tag: String
    public var attributes: [(String, String?)]
    public var styleTokens: [StyleToken]
    public let content: Content

    public init(
        _ tag: String,
        attributes: [(String, String?)] = [],
        classes: [StyleToken] = [],
        @ViewBuilder content: () -> Content
    ) {
        self.tag = tag
        self.attributes = attributes
        self.styleTokens = classes
        self.content = content()
    }

    public init(_ tag: String, attributes: [(String, String?)] = [], classes: [StyleToken] = [])
    where Content == EmptyView {
        self.tag = tag
        self.attributes = attributes
        self.styleTokens = classes
        self.content = EmptyView()
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        var resolvedAttributes = attributes
        if !styleTokens.isEmpty {
            let classNames = styleTokens.map { session.emitClassName(for: $0, mode: scope.mode) }
            let joined = classNames.joined(separator: " ")
            if let existingIndex = resolvedAttributes.firstIndex(where: { $0.0 == "class" }),
                let existing = resolvedAttributes[existingIndex].1
            {
                resolvedAttributes[existingIndex].1 = "\(existing) \(joined)"
            } else {
                resolvedAttributes.append(("class", joined))
            }
        }
        let isVoid = HTMLWriter.isVoidTag(tag)
        session.html.openTag(tag, attributes: resolvedAttributes)
        session.twinOpen(tag: tag, attributes: resolvedAttributes, isVoid: isVoid, scope: scope)
        if !isVoid {
            ViewRenderer.render(content, into: &session, scope: scope)
            session.html.closeTag(tag)
            session.twinClose()
        }
    }

    // MARK: - Fluent Modifiers

    public func attribute(_ name: String, _ value: String?) -> Element {
        var copy = self
        copy.attributes.append((name, value))
        return copy
    }

    public func id(_ value: String) -> Element {
        attribute("id", value)
    }

    public func styleClass(_ token: StyleToken) -> Element {
        var copy = self
        copy.styleTokens.append(token)
        return copy
    }

    public func styleClasses(_ tokens: StyleToken...) -> Element {
        var copy = self
        copy.styleTokens.append(contentsOf: tokens)
        return copy
    }

    public func lang(_ locale: LocaleIdentifier) -> Element {
        attribute("lang", locale.code)
    }

    public func aria(_ name: String, _ value: String) -> Element {
        attribute("aria-\(name)", value)
    }

    public func role(_ value: String) -> Element {
        attribute("role", value)
    }

    public func data(_ name: String, _ value: String) -> Element {
        attribute("data-\(name)", value)
    }
}
