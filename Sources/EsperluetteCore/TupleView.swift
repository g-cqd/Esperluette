/// Variadic tuple view for sibling children inside a ``ViewBuilder`` block.
public struct TupleView<each Content: View>: View {
    public typealias Body = Never
    public let children: (repeat each Content)

    public init(_ children: repeat each Content) {
        self.children = (repeat each children)
    }

    /// Visits each child in declaration order without copying the parameter pack.
    public func visitChildren(_ visit: (any View) -> Void) {
        withExtendedLifetime(self) {
            repeat visitChild(each children, visit)
        }
    }
}

private func visitChild<Child: View>(_ child: Child, _ visit: (any View) -> Void) {
    visit(child)
}
