public import AemiCSS
internal import AemiDigest
internal import AemiJSON
internal import AemiKernel

/// Compiles a collected ``LiveIR`` + compacted `AemiCSS` `classMap` into a deterministic,
/// zero-`innerHTML`, zero-`eval`, Trusted-Types-clean ES module along with its SHA-256 SRI/CSP hashes.
public enum AmpersandCompiler {
    /// Compiled ES module JavaScript together with cryptographic integrity metadata.
    public struct CompiledModule: Sendable, Hashable {
        public let javascript: String
        public let sha256Base64: String
        public let sriIntegrity: String
        public let cspHash: String
        public let contentHashPrefix: String
    }

    /// Compiles `ir` into an ES module importing `createRuntime` from `kernelImportPath`.
    public static func compile(
        _ ir: LiveIR,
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
            let slotsJS = emitSlots(list.slots, classMap: classMap)
            lines.append(
                "  rt.bindList(\(quote(list.hostID)), \(quote(list.templateID)), \(quote(list.signalID)), \(quote(list.keyField)), [\(slotsJS)]);"
            )
        }
        for vlist in ir.virtualListBindings {
            let slotsJS = emitSlots(vlist.slots, classMap: classMap)
            lines.append(
                "  rt.bindVirtualList(\(quote(vlist.viewportID)), \(quote(vlist.spacerID)), \(quote(vlist.listID)), \(quote(vlist.templateID)), \(quote(vlist.signalID)), \(vlist.rowHeight), [\(slotsJS)]);"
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

    private static func emitSlots(_ slots: [LiveListBinding.FieldSlot], classMap: [CSSClass: String]) -> String {
        slots
            .map { slot -> String in
                var parts: [String] = ["s:\(quote(slot.selector))", "f:\(quote(slot.field))"]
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
    }

    private static func emitExpr(_ expr: LiveExprNode) -> String {
        switch expr {
            case .signal(let id): "rt.get(\(quote(id)))"
            case .derived(let id): "rt.get(\(quote(id)))"
            case .bool(let v): v ? "true" : "false"
            case .int(let v): "\(v)"
            case .double(let v): "\(v)"
            case .string(let s): quote(s)
            case .binary(let op, let lhs, let rhs): "(\(emitExpr(lhs)) \(op.rawValue) \(emitExpr(rhs)))"
            case .not(let inner): "(!(\(emitExpr(inner))))"
            case .ternary(let cond, let t, let f): "((\(emitExpr(cond))) ? (\(emitExpr(t))) : (\(emitExpr(f))))"
            case .concat(let parts):
                parts.isEmpty ? "\"\"" : "(" + parts.map { "String(\(emitExpr($0)))" }.joined(separator: " + ") + ")"
            case .field(let base, let key): "((\(emitExpr(base)))?.[\(quote(key))])"
            case .eventValue: "(el?.value ?? \"\")"
            case .eventDataset(let key): "(el?.dataset?.[\(quote(key))] ?? \"\")"
        }
    }

    private static func emitStmt(_ stmt: LiveStmt) -> String {
        switch stmt {
            case .setSignal(let id, let val): "rt.set(\(quote(id)), \(emitExpr(val)));"
            case .toggleSignal(let id): "rt.set(\(quote(id)), !rt.get(\(quote(id))));"
            case .batch(let stmts): "rt.batch(() => {\(stmts.map(emitStmt).joined())});"
            case .dispatchMutation(let kind, let payload):
                "rt.dispatchMutation(\(quote(kind)), \(emitObject(payload)));"
            case .postWorker(let type, let payload): "rt.postWorker(\(quote(type)), \(emitObject(payload)));"
        }
    }

    private static func emitObject(_ map: [String: LiveExprNode]) -> String {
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
