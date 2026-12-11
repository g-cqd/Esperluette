internal import Dispatch
public import EsperluetteCore
internal import Foundation
internal import HTTPClient
internal import HTTPCore
internal import Synchronization

/// Concurrent loader that resolves all registered ``SiteStore`` providers in a `TaskGroup`
/// using `AemiHTTP`'s pure-Swift `HTTPClient` for remote requests.
public enum SiteStoreLoader {
    /// Creates a live ``ProviderContext`` backed by `AemiHTTP`'s pure-Swift ``HTTPClient``.
    public static func liveContext(
        rootDirectory: String,
        cacheDirectory: String? = nil,
        includeDrafts: Bool = false
    ) -> ProviderContext {
        ProviderContext(
            rootDirectory: rootDirectory,
            cacheDirectory: cacheDirectory,
            includeDrafts: includeDrafts,
            fetchHTTP: { url, headers in
                let client = HTTPClient()
                defer { Task { await client.shutdown() } }
                var fields = HTTPFields()
                for (name, value) in headers {
                    if let fieldName = HTTPFieldName(name), let field = HTTPField(name: fieldName, value: value) {
                        fields.append(field)
                    }
                }
                let response = try await client.get(url, headers: fields)
                var responseHeaders: [String: String] = [:]
                for field in response.headerFields {
                    responseHeaders[field.name.canonicalName] = field.value
                }
                return HTTPProviderResponse(
                    statusCode: Int(response.status.code),
                    headers: responseHeaders,
                    body: response.body
                )
            }
        )
    }

    /// Loads every registered store concurrently and returns the populated ``SiteStoreRegistry``.
    public static func load(
        _ registrations: [SiteStoreRegistration],
        in context: ProviderContext
    ) async throws -> SiteStoreRegistry {
        guard !registrations.isEmpty else { return SiteStoreRegistry() }
        return try await withThrowingTaskGroup(of: (ObjectIdentifier, any Sendable).self) { group in
            for registration in registrations {
                group.addTask {
                    let value = try await registration.load(in: context)
                    return (registration.storeTypeID, value)
                }
            }
            var registry = SiteStoreRegistry()
            for try await (typeID, value) in group {
                registry.setRaw(value, for: typeID)
            }
            return registry
        }
    }

    /// Synchronous bridge used by `SiteCLIRunner` so `Site.main()` remains compatible with
    /// synchronous main-thread workflows (such as macOS WebKit `PDFExporter`).
    static func loadBlocking(
        _ registrations: [SiteStoreRegistration],
        in context: ProviderContext
    ) throws -> SiteStoreRegistry {
        guard !registrations.isEmpty else { return SiteStoreRegistry() }
        let box = Mutex<Result<SiteStoreRegistry, any Error>?>(nil)
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            do {
                let loaded = try await load(registrations, in: context)
                box.withLock { $0 = .success(loaded) }
            } catch {
                box.withLock { $0 = .failure(error) }
            }
            semaphore.signal()
        }
        semaphore.wait()
        guard let result = box.withLock({ $0 }) else { return SiteStoreRegistry() }
        return try result.get()
    }
}
