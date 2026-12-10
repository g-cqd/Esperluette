public import EsperluetteCore

/// Implemented by primitive HTML views (`Body == Never`) to write directly into ``RenderSession``.
public protocol HTMLPrimitive: View where Body == Never {
    func renderHTML(into session: inout RenderSession, scope: RenderScope)
}

/// Walks any ``View`` tree, propagating ``RenderScope`` and collecting styles/preferences.
public enum ViewRenderer {
    public static func render<V: View>(_ view: V, into session: inout RenderSession, scope: RenderScope) {
        if RenderScope.current == nil {
            RenderScope.$current.withValue(scope) {
                renderBound(view, into: &session, scope: scope)
            }
        } else {
            renderBound(view, into: &session, scope: scope)
        }
    }

    private static func renderBound<V: View>(_ view: V, into session: inout RenderSession, scope: RenderScope) {
        if let aemiStyled = view as? any AemiStyledComponent {
            registerAemiStyled(aemiStyled, into: &session)
        }
        if let primitive = view as? any HTMLPrimitive {
            primitive.renderHTML(into: &session, scope: scope)
            return
        }
        if let envView = view as? any EnvironmentTransformingView {
            renderEnvironment(envView, into: &session, scope: scope)
            return
        }
        if let prefView = view as? any PreferenceContributingView {
            renderPreference(prefView, into: &session, scope: scope)
            return
        }
        if let scoped = view as? any ScopedView {
            renderScoped(scoped, into: &session, scope: scope)
            return
        }
        if let container = view as? any ContainerRenderable {
            container.renderChildren(into: &session, scope: scope)
            return
        }
        if V.Body.self == Never.self { return }
        renderBound(view.body, into: &session, scope: scope)
    }

    private static func registerAemiStyled<S: AemiStyledComponent>(_ styled: S, into session: inout RenderSession) {
        session.registerAemiStyles(for: S.self)
    }

    private static func renderEnvironment<E: EnvironmentTransformingView>(
        _ view: E,
        into session: inout RenderSession,
        scope: RenderScope
    ) {
        let nextScope = scope.withEnvironment { view.transform(&$0) }
        RenderScope.$current.withValue(nextScope) {
            renderBound(view.inner, into: &session, scope: nextScope)
        }
    }

    private static func renderPreference<P: PreferenceContributingView>(
        _ view: P,
        into session: inout RenderSession,
        scope: RenderScope
    ) {
        view.contribute(into: &session.preferences)
        renderBound(view.inner, into: &session, scope: scope)
    }

    private static func renderScoped<S: ScopedView>(
        _ view: S,
        into session: inout RenderSession,
        scope: RenderScope
    ) {
        renderBound(view.body(in: scope), into: &session, scope: scope)
    }
}

/// Internal protocol implemented by core structural containers (`TupleView`, `Either`, `ForEach`,
/// `ArrayView`, `ModifierContent`) so ``ViewRenderer`` stays free of reflection.
protocol ContainerRenderable {
    func renderChildren(into session: inout RenderSession, scope: RenderScope)
}

extension EmptyView: ContainerRenderable {
    func renderChildren(into session: inout RenderSession, scope: RenderScope) {}
}

extension ModifierContent: ContainerRenderable {
    func renderChildren(into session: inout RenderSession, scope: RenderScope) {
        renderExistential(wrapped, into: &session, scope: scope)
    }
}

extension AnyView: ContainerRenderable {
    func renderChildren(into session: inout RenderSession, scope: RenderScope) {
        renderExistential(wrapped, into: &session, scope: scope)
    }
}

extension Either: ContainerRenderable {
    func renderChildren(into session: inout RenderSession, scope: RenderScope) {
        switch self {
            case .first(let v): ViewRenderer.render(v, into: &session, scope: scope.child(0))
            case .second(let v): ViewRenderer.render(v, into: &session, scope: scope.child(1))
        }
    }
}

extension ArrayView: ContainerRenderable {
    func renderChildren(into session: inout RenderSession, scope: RenderScope) {
        for (idx, element) in elements.enumerated() {
            ViewRenderer.render(element, into: &session, scope: scope.child(UInt32(idx)))
        }
    }
}

extension ForEach: ContainerRenderable {
    func renderChildren(into session: inout RenderSession, scope: RenderScope) {
        var idx: UInt32 = 0
        for item in data {
            ViewRenderer.render(content(item), into: &session, scope: scope.child(idx))
            idx += 1
        }
    }
}

extension TupleView: ContainerRenderable {
    func renderChildren(into session: inout RenderSession, scope: RenderScope) {
        var collected: [any View] = []
        visitChildren { collected.append($0) }
        for (idx, child) in collected.enumerated() {
            renderExistential(child, into: &session, scope: scope.child(UInt32(idx)))
        }
    }
}

private func renderExistential<V: View>(_ view: V, into session: inout RenderSession, scope: RenderScope) {
    ViewRenderer.render(view, into: &session, scope: scope)
}
