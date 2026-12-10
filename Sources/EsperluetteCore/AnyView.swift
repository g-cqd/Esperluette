/// A type-erased ``View`` wrapper allowing dynamic style or branch implementations to satisfy
/// `some View` requirements cleanly (for example inside ``AnyComponentStyle``).
public struct AnyView: View {
    public typealias Body = Never

    public let wrapped: any View

    public init<V: View>(_ view: V) {
        self.wrapped = view
    }

    public init(erasing view: any View) {
        self.wrapped = view
    }
}
