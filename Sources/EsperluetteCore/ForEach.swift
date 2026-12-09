/// Maps a sequence of data values into a list of views.
public struct ForEach<Data: Sequence & Sendable, Content: View>: View where Data.Element: Sendable {
    public typealias Body = Never

    public let data: Data
    public let content: @Sendable (Data.Element) -> Content

    public init(_ data: Data, @ViewBuilder content: @escaping @Sendable (Data.Element) -> Content) {
        self.data = data
        self.content = content
    }
}
