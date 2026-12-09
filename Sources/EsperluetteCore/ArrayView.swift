/// Renders a homogeneous array of views in order.
public struct ArrayView<Element: View>: View {
    public typealias Body = Never

    public let elements: [Element]

    public init(_ elements: [Element]) {
        self.elements = elements
    }
}
