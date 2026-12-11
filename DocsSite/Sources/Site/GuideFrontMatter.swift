struct GuideFrontMatter: Decodable, Sendable, Hashable {
    let title: String
    let summary: String
    let order: Int
    let category: String
}
