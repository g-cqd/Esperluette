/// A static binary asset attached to a specific ``Page`` via ``PageMetadata/assets``.
///
/// ``SiteBuilder`` writes each asset to a content-hashed path (e.g.
/// `/assets/wasm/<name>.<hash>.wasm`), emits precompressed `.gz`/`.zst`/`.br` siblings when
/// precompression is enabled, registers the proper MIME type (`application/wasm`) in `_headers`,
/// and automatically grants only the minimal route-scoped CSP permission (such as
/// `'wasm-unsafe-eval'` for WebAssembly modules) needed by that route.
public enum SiteAsset: Sendable, Hashable {
    /// WebAssembly binary module streamed via `WebAssembly.instantiateStreaming`.
    ///
    /// Emitted to `/assets/wasm/<stem>.<hash>.wasm` (preserving any explicit directory prefix in
    /// `path`) with `Content-Type: application/wasm` and route-scoped `'wasm-unsafe-eval'` in
    /// `script-src`. Also contributes a `<link rel="preload" href="..." as="fetch" crossorigin>`
    /// hint when `preload` is `true` and a `<meta name="es-wasm:<name>" content="<url>">`
    /// lookup tag when `identifier` is supplied.
    case wasm(
        path: String,
        bytes: [UInt8],
        identifier: String? = nil,
        preload: Bool = false
    )
}
