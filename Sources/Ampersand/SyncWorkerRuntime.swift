/// Dedicated Web Worker sync runtime (`es-sync-worker.js`), served over `/assets/js/es-sync-worker.js`
/// under strict Trusted Types (`createScriptURL` allow-list) and `Cross-Origin-Resource-Policy: same-origin`.
///
/// Manages offline IndexedDB outbox queuing (with automatic fallback to in-memory storage when
/// IndexedDB is unavailable), monotonic Hybrid Logical Clock generation, exponential-backoff push/pull
/// against `/api/sync/push` and `/api/sync/pull`, and binary/JSON live frame forwarding.
public enum SyncWorkerRuntime {
    /// Complete zero-dependency ES module source for the Dedicated Sync Worker (`<= 4 KB` gzipped).
    public static let source: String = AmpersandKernel.loadBundledJS("es-sync-worker")

    /// Pre-encoded UTF-8 bytes of ``source`` for zero-copy `AmpersandHTTP.asset` serving.
    public static let bytes: [UInt8] = Array(source.utf8)

    public static let sha256Base64: String = AmpersandKernel.base64SHA256(of: bytes)
    public static let sriIntegrity: String = "sha256-\(sha256Base64)"
}
