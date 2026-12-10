/// Uninhabited default anchor type for pages that do not declare named section anchors.
public enum NoAnchor: PageAnchor {
    public var rawValue: String {
        switch self {}
    }

    public init?(rawValue _: String) {
        nil
    }
}
