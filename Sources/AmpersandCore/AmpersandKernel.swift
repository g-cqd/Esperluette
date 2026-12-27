internal import Foundation

/// Composable, tree-shakeable, zero-`innerHTML`, Trusted-Types-clean Ampersand browser kernel.
///
/// Instead of shipping every runtime capability to every page, call ``source(for:)`` (or pass
/// `bundleKernel: true` to ``AmpersandCompiler/compile(_:classMap:kernelImportPath:bundleKernel:extraFeatures:)``)
/// to emit **only** the slices actually used by that specific route's ``LiveIR``:
/// - **Core only (signals + `LiveText` / `LiveToggle`):** `~1.0 KB` gzipped.
/// - **Core + Keyed LIS lists (`LiveList`):** `~2.0 KB` gzipped.
/// - **Core + Virtual list (`LiveVirtualList`):** `~2.1 KB` gzipped.
/// - **Core + Full `LiveTable`:** `~3.4 KB` gzipped.
public enum AmpersandKernel {
    /// Fine-grained runtime slices tree-shaken per page based on actual ``LiveIR`` usage.
    public struct Features: OptionSet, Sendable, Hashable {
        public let rawValue: UInt16
        public init(rawValue: UInt16) { self.rawValue = rawValue }

        /// Keyed Longest Increasing Subsequence (LIS) reconciler + `bindListFast` / `bindList`.
        public static let lists = Self(rawValue: 1 << 0)
        /// Recycled-DOM $O(\text{viewport})$ `mountVirtualList` + `bindVirtualList`.
        public static let virtualList = Self(rawValue: 1 << 1)
        /// Zero-custom-JS `LiveTable` search/facet/sort/pagination controller (`bindTable`).
        public static let table = Self(rawValue: 1 << 2)
        /// O(1) document-level event delegation (`rt.on(...)`).
        public static let delegation = Self(rawValue: 1 << 3)
        /// Native `<dialog>` open/close/backdrop click delegation (`LiveDialog`).
        public static let dialogs = Self(rawValue: 1 << 4)
        /// Out-of-order streaming SSR `<template data-es-slot>` adopter (`swapStreamingSlots`).
        public static let streaming = Self(rawValue: 1 << 5)
        /// Trusted Types Dedicated Worker & Retina Canvas `ResizeObserver` helpers.
        public static let workers = Self(rawValue: 1 << 6)
        /// `<script type="application/json" id="__es_state">` JSON reader (`readInitialState`).
        public static let stateReader = Self(rawValue: 1 << 7)
        /// Soft SPA router + audited Trusted Types HTML fragment swapper (`createRouter`, `parseServerFragment`).
        public static let router = Self(rawValue: 1 << 8)
        /// Bidirectional Signal ↔ `URLSearchParams` + `popstate` sync (`rt.syncURL`).
        public static let urlSync = Self(rawValue: 1 << 9)
        /// Declarative single/multi-step HTML5 JSON forms with `422`/`403` error banner binding (`mountForms`).
        public static let forms = Self(rawValue: 1 << 10)
        /// Document-delegated HTML5 Drag-and-Drop (`bindDragDrop`).
        public static let dragDrop = Self(rawValue: 1 << 11)
        /// Keyboard-driven `⌘K` / `Ctrl+K` command palette (`mountCommandPalette`).
        public static let commandPalette = Self(rawValue: 1 << 12)
        /// Auto-reconnecting WebSocket client + optimistic update with rollback (`connectWS`, `optimisticUpdate`).
        public static let wsSync = Self(rawValue: 1 << 13)
        /// Streaming client-side WebAssembly module loader & linear-memory invocation (`invokeWasm`).
        public static let wasm = Self(rawValue: 1 << 14)
        /// Zero-`innerHTML` token-span overlay code editor (`bindCodeEditor`).
        public static let codeEditor = Self(rawValue: 1 << 15)

        /// Standard single-page reactive kernel (signals, lists, virtual list, tables, dialogs, streaming, workers).
        public static let standard: Self = [
            .lists, .virtualList, .table, .delegation, .dialogs, .streaming, .workers, .stateReader
        ]

        /// Complete kernel containing every slice including multi-page router, URL sync, forms,
        /// drag-and-drop, command palette, and WebSocket optimistic sync (used by `/assets/js/es-kernel.js`).
        public static let all: Self = [
            .lists, .virtualList, .table, .delegation, .dialogs, .streaming, .workers, .stateReader,
            .router, .urlSync, .forms, .dragDrop, .commandPalette, .wsSync
        ]
    }

    static func loadBundledJS(_ name: String) -> String {
        guard
            let url = Bundle.module.url(forResource: name, withExtension: "js", subdirectory: "Resources"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else {
            preconditionFailure("Missing bundled Ampersand JS resource: \(name).js")
        }
        return text
    }

    private static let coreDAGSource = loadBundledJS("es-core")
    private static let ttPolicySource = loadBundledJS("es-tt")
    private static let keyedReconcilerSource = loadBundledJS("es-lists")
    private static let virtualListSource = loadBundledJS("es-vlist")
    private static let streamingSwapSource = loadBundledJS("es-streaming")
    private static let slotPathResolverSource = loadBundledJS("es-paths")
    private static let tableMountSource = loadBundledJS("es-table")
    private static let workersAndCanvasSource = loadBundledJS("es-workers")
    private static let stateReaderSource = loadBundledJS("es-state")
    private static let routerSliceSource = loadBundledJS("es-router")
    private static let formsSliceSource = loadBundledJS("es-forms")
    private static let dragDropSliceSource = loadBundledJS("es-dnd")
    private static let commandPaletteSliceSource = loadBundledJS("es-cmd")
    private static let wsSyncSliceSource = loadBundledJS("es-ws")
    private static let wasmSliceSource = loadBundledJS("es-wasm")
    private static let codeEditorSliceSource = loadBundledJS("es-editor")

    /// Assembles a tree-shaken ES module containing **only** the slices requested in `features`.
    public static func source(for features: Features) -> String {
        var f = features
        if f.contains(.table) { f.insert(.lists) }
        let needsPaths = f.contains(.lists) || f.contains(.virtualList) || f.contains(.table)
        let needsTTPolicy = f.contains(.router) || f.contains(.workers)

        var chunks: [String] = [coreDAGSource]
        if needsTTPolicy { chunks.append(ttPolicySource) }
        if f.contains(.lists) { chunks.append(keyedReconcilerSource) }
        if f.contains(.virtualList) { chunks.append(virtualListSource) }
        if f.contains(.streaming) { chunks.append(streamingSwapSource) }
        if needsPaths { chunks.append(slotPathResolverSource) }
        if f.contains(.wasm) { chunks.append(wasmSliceSource) }
        if f.contains(.codeEditor) { chunks.append(codeEditorSliceSource) }
        chunks.append(runtimeSource(for: f))
        if f.contains(.workers) { chunks.append(workersAndCanvasSource) }
        if f.contains(.stateReader) { chunks.append(stateReaderSource) }
        if f.contains(.router) { chunks.append(routerSliceSource) }
        if f.contains(.forms) { chunks.append(formsSliceSource) }
        if f.contains(.dragDrop) { chunks.append(dragDropSliceSource) }
        if f.contains(.commandPalette) { chunks.append(commandPaletteSliceSource) }
        if f.contains(.wsSync) { chunks.append(wsSyncSliceSource) }
        return chunks.joined(separator: "\n")
    }

    /// Full kernel source (all features enabled) for apps serving a shared `/assets/js/es-kernel.js`.
    public static let source: String = source(for: .all)

    /// Pre-encoded UTF-8 bytes of ``source`` for zero-copy `AmpersandHTTP.asset` serving.
    public static let bytes: [UInt8] = Array(source.utf8)

    public static let sha256Base64: String = base64SHA256(of: bytes)
    public static let sriIntegrity: String = "sha256-\(sha256Base64)"
    public static let cspHash: String = "'sha256-\(sha256Base64)'"

    private static func runtimeSource(for f: Features) -> String {
        var defs: [String] = [
            "export function createRuntime(ctx={}){",
            "  const signals=new Map(),bindings=[],disposers=[],delegated=[];",
            "  function defSignal(id,init){if(!signals.has(id))signals.set(id,signal(init));return signals.get(id);}",
            "  function defDerived(id,fn){const c=computed(fn);signals.set(id,c);return c;}",
            "  function get(id){const s=signals.get(id);return s?s():undefined;}",
            "  function set(id,v){const s=signals.get(id);if(s&&s.set)s.set(v);else defSignal(id,v);}",
            "  function bindText(id,fn){bindings.push({kind:\"text\",id,fn});}",
            "  function bindAttr(id,name,fn){bindings.push({kind:\"attr\",id,name,fn});}",
            "  function bindClass(id,cls,fn){bindings.push({kind:\"class\",id,cls,fn});}"
        ]
        var apiKeys = [
            "defSignal", "defDerived", "get", "set", "batch", "bindText", "bindAttr", "bindClass", "start", "destroy"
        ]
        if f.contains(.lists) {
            defs.append("  const lists=[];")
            defs.append(
                "  function bindListFast(hostID,tplID,sigID,keyField,selectors,applyFn){lists.push({hostID,tplID,sigID,keyField,selectors,applyFn});}"
            )
            defs.append(
                #"  function bindList(hostID,tplID,sigID,keyField,slots){lists.push({hostID,tplID,sigID,keyField,selectors:slots.map(s=>s.s),applyFn:(els,item)=>{for(let i=0;i<slots.length;i++){const el=els[i];if(!el)continue;const sl=slots[i];let v=item?.[sl.f];if(sl.ds){const sv=v==null?"":String(v);if(el.dataset[sl.ds]!==sv)el.dataset[sl.ds]=sv;continue;}if(sl.cls)el.classList.toggle(sl.cls,String(v)===sl.eq);if(sl.sc!=null&&typeof v==="number")v=v*sl.sc;if(sl.d!=null&&typeof v==="number")v=v.toFixed(sl.d);const txt=(sl.pre||"")+(v==null?"":String(v))+(sl.suf||"");if(el.textContent!==txt)el.textContent=txt;}}});}"#
            )
            apiKeys.append(contentsOf: ["bindList", "bindListFast"])
        }
        if f.contains(.virtualList) {
            defs.append("  const vlists=[];")
            defs.append(
                "  function bindVirtualList(vpID,spID,listID,tplID,sigID,rowHeight,selectors,applyFn){vlists.push({vpID,spID,listID,tplID,sigID,rowHeight,selectors,applyFn});}"
            )
            apiKeys.append("bindVirtualList")
        }
        if f.contains(.table) {
            defs.append("  const tables=[];")
            defs.append("  function bindTable(cfg){tables.push(cfg);}")
            defs.append(tableMountSource)
            apiKeys.append("bindTable")
        }
        if f.contains(.delegation) {
            defs.append("  const handlersByEvent=new Map();")
            defs.append(
                "  function on(ev,hid,fn){if(!handlersByEvent.has(ev))handlersByEvent.set(ev,new Map());handlersByEvent.get(ev).set(hid,fn);}"
            )
            apiKeys.append("on")
        }
        if f.contains(.urlSync) {
            defs.append("  const urlBindings=[];")
            defs.append(
                #"  function syncURL(map,defaults={}){urlBindings.push({map,defaults});const hydrate=()=>{const sp=new URLSearchParams(location.search);batch(()=>{for(const[sigID,param]of Object.entries(map)){const v=sp.get(param);set(sigID,v!==null?v:(defaults[sigID]??""));}});};hydrate();const onPop=()=>hydrate();window.addEventListener("popstate",onPop);delegated.push([window,"popstate",onPop]);disposers.push(effect(()=>{const sp=new URLSearchParams(location.search);for(const[sigID,param]of Object.entries(map)){const val=get(sigID);const def=defaults[sigID]??"";if(val&&val!==def)sp.set(param,String(val));else sp.delete(param);}const qs=sp.toString();const next=qs?`${location.pathname}?${qs}`:location.pathname;if(next!==location.pathname+location.search)history.replaceState(null,"",next);}));}"#
            )
            apiKeys.append("syncURL")
        }
        if f.contains(.codeEditor) {
            defs.append("  const editors=[];")
            defs.append("  function bindCodeEditor(cfg){editors.push(cfg);}")
            apiKeys.append("bindCodeEditor")
        }
        if f.contains(.wasm) {
            defs.append("  function invokeWasm(cfg,input){return invokeWasmExport(cfg,input,set);}")
            apiKeys.append("invokeWasm")
        }
        appendRuntimeStart(for: f, to: &defs)
        defs.append(
            "  function destroy(){for(const d of disposers)d();disposers.length=0;for(const[r,e,f]of delegated)r.removeEventListener(e,f);delegated.length=0;}"
        )
        defs.append(
            "  return{\(apiKeys.joined(separator: ",")),dispatchMutation:(k,p)=>ctx.dispatchMutation?.(k,p),postWorker:(t,p)=>ctx.postWorker?.(t,p)};"
        )
        defs.append("}")
        return defs.joined(separator: "\n")
    }
}
