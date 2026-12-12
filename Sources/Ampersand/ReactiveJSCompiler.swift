public import AemiCSS
internal import AemiDigest
internal import AemiJSON
internal import AemiKernel

/// Compiles a tierless ``ReactiveIRModule`` + compacted `AemiCSS` `classMap` into a deterministic,
/// minified, zero-`innerHTML`, zero-`eval`, Trusted-Types-clean ES module along with its SHA-256
/// Subresource Integrity (SRI) digest.
public enum ReactiveJSCompiler {
    /// Compiled ES module JavaScript together with deterministic cryptographic integrity metadata.
    public struct CompiledModule: Sendable, Hashable {
        /// Deterministic ES module source exporting `boot(ctx = {})`.
        public let javascript: String
        /// Raw base64-encoded SHA-256 digest of ``javascript``.
        public let sha256Base64: String
        /// Subresource Integrity attribute value (`"sha256-..."`) for `<script integrity="...">`.
        public let sriIntegrity: String
        /// Content-Security-Policy hash token (`"'sha256-...'"`) for `script-src`.
        public let cspHash: String
        /// First 10 hex characters of the SHA-256 digest for cache-busted asset URLs.
        public let contentHashPrefix: String
    }

    /// Compiles `ir` into an ES module importing `createRuntime` from `kernelImportPath`.
    ///
    /// Pass the exact `classMap` from ``AmpersandThemeBundle/classMap`` so dynamic class toggles
    /// and ``ReactiveForEach`` conditional pills reference the same compacted class names as SSR HTML.
    public static func compile(
        _ ir: ReactiveIRModule,
        classMap: [CSSClass: String] = [:],
        kernelImportPath: String = "/assets/js/es-kernel.js"
    ) -> CompiledModule {
        var lines: [String] = []
        lines.append("import { createRuntime } from \(quote(kernelImportPath));")
        lines.append("export function boot(ctx = {}) {")
        lines.append("  const rt = createRuntime(ctx);")

        for sig in ir.signals {
            lines.append("  rt.defSignal(\(quote(sig.id)), \(sig.initialJSON));")
        }
        for der in ir.derived {
            lines.append("  rt.defDerived(\(quote(der.id)), () => \(emitExpr(der.expr)));")
        }
        for binding in ir.bindings {
            switch binding {
                case .text(let id, let expr):
                    lines.append("  rt.bindText(\(quote(id)), () => \(emitExpr(expr)));")
                case .attr(let id, let name, let expr):
                    lines.append("  rt.bindAttr(\(quote(id)), \(quote(name)), () => \(emitExpr(expr)));")
                case .classToggle(let id, let token, let when):
                    let compacted = classMap[token] ?? token.name
                    lines.append("  rt.bindClass(\(quote(id)), \(quote(compacted)), () => Boolean(\(emitExpr(when))));")
            }
        }
        for list in ir.listBindings {
            let slotsJS = list.slots
                .map { slot -> String in
                    var parts: [String] = [
                        "s:\(quote(slot.selector))",
                        "f:\(quote(slot.field))"
                    ]
                    if !slot.prefix.isEmpty { parts.append("pre:\(quote(slot.prefix))") }
                    if !slot.suffix.isEmpty { parts.append("suf:\(quote(slot.suffix))") }
                    if let d = slot.fixedDecimals { parts.append("d:\(d)") }
                    if let sc = slot.scale { parts.append("sc:\(sc)") }
                    if let ds = slot.datasetAttr { parts.append("ds:\(quote(ds))") }
                    if let eq = slot.classWhenEq {
                        let clsName = classMap[eq.token] ?? eq.token.name
                        parts.append("eq:\(quote(eq.value))")
                        parts.append("cls:\(quote(clsName))")
                    }
                    return "{\(parts.joined(separator: ","))}"
                }
                .joined(separator: ",")
            lines.append(
                "  rt.bindList(\(quote(list.hostID)), \(quote(list.templateID)), \(quote(list.signalID)), \(quote(list.keyField)), [\(slotsJS)]);"
            )
        }
        for handler in ir.handlers {
            let pd = handler.preventDefault ? "e.preventDefault();" : ""
            lines.append(
                "  rt.on(\(quote(handler.event)), \(quote(handler.handlerID)), (e, el) => {\(pd)\(emitStmt(handler.body))});"
            )
        }

        lines.append("  rt.start();")
        lines.append("  return rt;")
        lines.append("}")

        let js = lines.joined(separator: "\n") + "\n"
        let bytes = Array(js.utf8)
        let digest = ContentDigest.sha256(bytes)
        let b64 = String(decoding: Base64.encode(digest), as: UTF8.self)
        let hexPrefix = String(ContentDigest.sha256Hex(bytes).prefix(10))
        return CompiledModule(
            javascript: js,
            sha256Base64: b64,
            sriIntegrity: "sha256-\(b64)",
            cspHash: "'sha256-\(b64)'",
            contentHashPrefix: hexPrefix
        )
    }

    private static func emitExpr(_ expr: ReactiveExpr) -> String {
        switch expr {
            case .signal(let id):
                return "rt.get(\(quote(id)))"
            case .derived(let id):
                return "rt.get(\(quote(id)))"
            case .bool(let v):
                return v ? "true" : "false"
            case .int(let v):
                return "\(v)"
            case .double(let v):
                return "\(v)"
            case .string(let s):
                return quote(s)
            case .binary(let op, let lhs, let rhs):
                return "(\(emitExpr(lhs)) \(op.rawValue) \(emitExpr(rhs)))"
            case .not(let inner):
                return "(!(\(emitExpr(inner))))"
            case .ternary(let cond, let t, let f):
                return "((\(emitExpr(cond))) ? (\(emitExpr(t))) : (\(emitExpr(f))))"
            case .concat(let parts):
                guard !parts.isEmpty else { return "\"\"" }
                return "(" + parts.map { "String(\(emitExpr($0)))" }.joined(separator: " + ") + ")"
            case .field(let base, let key):
                return "((\(emitExpr(base)))?.[\(quote(key))])"
            case .eventValue:
                return "(el?.value ?? \"\")"
            case .eventDataset(let key):
                return "(el?.dataset?.[\(quote(key))] ?? \"\")"
        }
    }

    private static func emitStmt(_ stmt: ReactiveStmt) -> String {
        switch stmt {
            case .setSignal(let id, let val):
                return "rt.set(\(quote(id)), \(emitExpr(val)));"
            case .toggleSignal(let id):
                return "rt.set(\(quote(id)), !rt.get(\(quote(id))));"
            case .batch(let stmts):
                let inner = stmts.map(emitStmt).joined()
                return "rt.batch(() => {\(inner)});"
            case .dispatchMutation(let kind, let payload):
                return "rt.dispatchMutation(\(quote(kind)), \(emitObject(payload)));"
            case .postWorker(let type, let payload):
                return "rt.postWorker(\(quote(type)), \(emitObject(payload)));"
        }
    }

    private static func emitObject(_ map: [String: ReactiveExpr]) -> String {
        let entries = map.keys.sorted().map { k in "\(quote(k)):\(emitExpr(map[k]!))" }
        return "{\(entries.joined(separator: ","))}"
    }

    private static func quote(_ raw: String) -> String {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.escapeHTMLUnsafe = true
        guard let bytes = try? encoder.encodeToBytes(raw) else { return "\"\"" }
        return String(decoding: bytes, as: UTF8.self)
    }
}
