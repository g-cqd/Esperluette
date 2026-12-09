/// Result builder that turns declarative Swift blocks into static view trees.
@resultBuilder
public enum ViewBuilder {
    public static func buildBlock() -> EmptyView {
        EmptyView()
    }

    public static func buildBlock<V: View>(_ content: V) -> V {
        content
    }

    public static func buildBlock<each Content: View>(_ content: repeat each Content) -> TupleView<repeat each Content>
    {
        TupleView(repeat each content)
    }

    public static func buildOptional<Content: View>(_ content: Content?) -> Either<Content, EmptyView> {
        if let content {
            return .first(content)
        }
        return .second(EmptyView())
    }

    public static func buildEither<First: View, Second: View>(first component: First) -> Either<First, Second> {
        .first(component)
    }

    public static func buildEither<First: View, Second: View>(second component: Second) -> Either<First, Second> {
        .second(component)
    }

    public static func buildArray<Element: View>(_ components: [Element]) -> ArrayView<Element> {
        ArrayView(components)
    }

    public static func buildLimitedAvailability<Content: View>(_ component: Content) -> Content {
        component
    }
}
