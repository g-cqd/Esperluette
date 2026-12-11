/// SwiftUI-style property wrapper reading a preloaded ``SiteStore`` synchronously from the active
/// ``RenderScope`` environment with zero prop drilling.
///
/// ```swift
/// @Page("/projects")
/// struct ProjectsPage: Page {
///     @Store(GitHubReposStore.self) private var repos
/// }
/// ```
@propertyWrapper
public struct Store<S: SiteStore>: Sendable {
    public init(_ _: S.Type) {}

    public var wrappedValue: S.Value {
        guard let scope = RenderScope.current else { return S.defaultValue }
        return scope.environment.stores.value(for: S.self)
    }
}
