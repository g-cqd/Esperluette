internal import AemiKernel
internal import Dispatch
public import EsperluetteCore
internal import Foundation

#if canImport(FoundationNetworking)
    internal import FoundationNetworking
#endif

/// Concurrent loader that resolves all registered ``SiteStore`` providers in a `TaskGroup`
/// using `URLSession` for remote requests without pulling `HTTPClient`/BoringSSL into static site builds.
public enum SiteStoreLoader {
    private struct RequestError: Error, CustomStringConvertible {
        let description: String
    }

    /// Creates a live ``ProviderContext`` backed by `URLSession` (or an injected custom `fetchHTTP` closure).
    public static func liveContext(
        rootDirectory: String,
        cacheDirectory: String? = nil,
        includeDrafts: Bool = false
    ) -> ProviderContext {
        ProviderContext(
            rootDirectory: rootDirectory,
            cacheDirectory: cacheDirectory,
            includeDrafts: includeDrafts,
            fetchHTTP: { urlString, headers in
                guard let url = URL(string: urlString) else {
                    throw RequestError(description: "Invalid URL: \(urlString)")
                }
                var request = URLRequest(url: url)
                request.httpMethod = "GET"
                for (name, value) in headers {
                    request.setValue(value, forHTTPHeaderField: name)
                }
                let (data, response) = try await URLSession.shared.data(for: request)
                let http = response as? HTTPURLResponse
                var responseHeaders: [String: String] = [:]
                if let rawHeaders = http?.allHeaderFields {
                    for (key, value) in rawHeaders {
                        responseHeaders[String(describing: key).lowercased()] = String(describing: value)
                    }
                }
                return HTTPProviderResponse(
                    statusCode: http?.statusCode ?? 200,
                    headers: responseHeaders,
                    body: Array(data)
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
        let box = Lock<Result<SiteStoreRegistry, any Error>?>(nil)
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
