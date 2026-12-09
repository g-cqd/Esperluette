/// Branching view produced by `if`/`else` and `switch` in ``ViewBuilder``.
public enum Either<First: View, Second: View>: View {
    public typealias Body = Never

    case first(First)
    case second(Second)
}
