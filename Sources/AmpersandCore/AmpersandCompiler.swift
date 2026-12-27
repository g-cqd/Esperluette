public import AemiCSS
internal import AemiDigest
internal import AemiJSON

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

    /// Compiles `ir` into an ES module.
    ///
    /// - Parameters:
    ///   - ir: Collected ``LiveIR`` from ``AmpersandDocument/render`` or ``AmpersandShell/compile``.
    ///   - classMap: Compacted CSS class map from ``AmpersandThemeBundle/classMap``.
    ///   - kernelImportPath: External URL imported when `bundleKernel` is `false`.
    ///   - bundleKernel: When `true`, tree-shakes ``AmpersandKernel`` to **only** the features
    ///     used by `ir` (`ir.requiredKernelFeatures.union(extraFeatures)`) and emits a single
    ///     self-contained ES module with zero separate kernel HTTP round-trip.
    ///   - extraFeatures: Additional kernel helpers (for example `.streaming` or `.workers`) to
    ///     include alongside `ir.requiredKernelFeatures` when `bundleKernel` is `true`.
    /// - Returns: A ``CompiledModule`` containing the deterministic ES module JS and SHA-256 SRI/CSP hashes.
    public static func compile(
        _ ir: LiveIR,
        classMap: [CSSClass: String] = [:],
        kernelImportPath: String = "/assets/js/es-kernel.js",
        bundleKernel: Bool = false,
        extraFeatures: AmpersandKernel.Features = []
    ) -> CompiledModule {
        var lines: [String] = []
        if bundleKernel {
            let features = ir.requiredKernelFeatures.union(extraFeatures)
            lines.append(AmpersandKernel.source(for: features))
        } else {
            lines.append("import { createRuntime } from \(quote(kernelImportPath));")
        }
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
            let (selsJS, fnJS) = emitCompiledRowUpdater(list.slots, classMap: classMap)
            lines.append(
                "  rt.bindListFast(\(quote(list.hostID)), \(quote(list.templateID)), \(quote(list.signalID)), \(quote(list.keyField)), \(selsJS), \(fnJS));"
            )
        }
        for vlist in ir.virtualListBindings {
            let (selsJS, fnJS) = emitCompiledRowUpdater(vlist.slots, classMap: classMap)
            lines.append(
                "  rt.bindVirtualList(\(quote(vlist.viewportID)), \(quote(vlist.spacerID)), \(quote(vlist.listID)), \(quote(vlist.templateID)), \(quote(vlist.signalID)), \(vlist.rowHeight), \(selsJS), \(fnJS));"
            )
        }
        for tbl in ir.tableBindings {
            let (selsJS, fnJS) = emitCompiledRowUpdater(
                tbl.slots,
                classMap: classMap,
                includeCheckboxKey: tbl.selectable ? tbl.keyField : nil
            )
            let searchJS = "[\(tbl.searchFields.map(quote).joined(separator: ","))]"
            let hideJS = "[\(tbl.hideableCols.map(quote).joined(separator: ","))]"
            lines.append(
                "  rt.bindTable({id:\(quote(tbl.id)),tbodyID:\(quote(tbl.tbodyID)),tplID:\(quote(tbl.templateID)),sigID:\(quote(tbl.signalID)),keyField:\(quote(tbl.keyField)),searchFields:\(searchJS),hideableCols:\(hideJS),pageSize:\(tbl.pageSize),selectors:\(selsJS),applyFn:\(fnJS)});"
            )
        }
        emitCodeEditors(ir.codeEditors, classMap: classMap, into: &lines)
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
        let b64 = AmpersandKernel.base64SHA256(of: bytes)
        let hexPrefix = String(ContentDigest.sha256Hex(bytes).prefix(10))
        return CompiledModule(
            javascript: js,
            sha256Base64: b64,
            sriIntegrity: "sha256-\(b64)",
            cspHash: "'sha256-\(b64)'",
            contentHashPrefix: hexPrefix
        )
    }

    private static func emitCodeEditors(
        _ editors: [LiveCodeEditorBinding],
        classMap: [CSSClass: String],
        into lines: inout [String]
    ) {
        for ed in editors {
            let rulesJS = ed.rules
                .map { rule in
                    let cls = classMap[rule.tokenClass] ?? rule.tokenClass.name
                    return "{cls:\(quote(cls)),pattern:\(quote(rule.pattern))}"
                }
                .joined(separator: ",")
            let edArg =
                "{textareaID:\(quote(ed.textareaID)),overlayID:\(quote(ed.overlayID)),"
                + "signalID:\(quote(ed.signalID)),tabWidth:\(ed.tabWidth),rules:[\(rulesJS)]}"
            lines.append("  rt.bindCodeEditor(\(edArg));")
        }
    }

    /// Compiles a list's slot bindings into a deduplicated selector array plus a monomorphic inline
    /// JS row updater `(e, it, sel) => { ... }` — zero `slots[]` interpreter loop, zero unused branches.
    private static func emitCompiledRowUpdater(
        _ slots: [LiveListBinding.FieldSlot],
        classMap: [CSSClass: String],
        includeCheckboxKey: String? = nil
    ) -> (selectorsJS: String, fnJS: String) {
        var uniqueSelectors: [String] = []
        var selectorIndex: [String: Int] = [:]
        var stmts: [String] = []
        var textWritten: Set<Int> = []

        if let chkKey = includeCheckboxKey {
            uniqueSelectors.append("[data-es-tchk]")
            selectorIndex["[data-es-tchk]"] = 0
            stmts.append(
                "if(e[0]){const k=String(it[\(quote(chkKey))]??\"\");if(e[0].dataset.esTchk!==k)e[0].dataset.esTchk=k;e[0].checked=Boolean(sel);}"
            )
        }

        for slot in slots {
            let idx: Int
            if let existing = selectorIndex[slot.selector] {
                idx = existing
            } else {
                idx = uniqueSelectors.count
                uniqueSelectors.append(slot.selector)
                selectorIndex[slot.selector] = idx
            }
            let fAccess = "it[\(quote(slot.field))]"
            if let ds = slot.datasetAttr {
                stmts.append(
                    "if(e[\(idx)]){const s=\(fAccess)==null?\"\":String(\(fAccess));if(e[\(idx)].dataset[\(quote(ds))]!==s)e[\(idx)].dataset[\(quote(ds))]=s;}"
                )
                continue
            }
            if let eq = slot.classWhenEq {
                let clsName = classMap[eq.token] ?? eq.token.name
                stmts.append(
                    "if(e[\(idx)])e[\(idx)].classList.toggle(\(quote(clsName)),String(\(fAccess))===\(quote(eq.value)));"
                )
            }
            if !textWritten.contains(idx) {
                textWritten.insert(idx)
                var valExpr = fAccess
                if let sc = slot.scale { valExpr = "(\(valExpr)*\(sc))" }
                if let d = slot.fixedDecimals {
                    valExpr = "(typeof (\(valExpr))===\"number\"?(\(valExpr)).toFixed(\(d)):(\(valExpr)))"
                }
                let strExpr: String
                if slot.prefix.isEmpty && slot.suffix.isEmpty {
                    strExpr = "(\(valExpr)==null?\"\":String(\(valExpr)))"
                } else {
                    let pre = slot.prefix.isEmpty ? "" : "\(quote(slot.prefix))+"
                    let suf = slot.suffix.isEmpty ? "" : "+\(quote(slot.suffix))"
                    strExpr = "(\(pre)(\(valExpr)==null?\"\":String(\(valExpr)))\(suf))"
                }
                stmts.append("if(e[\(idx)]){const t=\(strExpr);if(e[\(idx)].textContent!==t)e[\(idx)].textContent=t;}")
            }
        }
        let selsJS = "[\(uniqueSelectors.map(quote).joined(separator: ","))]"
        let params = includeCheckboxKey != nil ? "(e,it,sel)" : "(e,it)"
        let fnJS = "\(params)=>{\(stmts.joined())}"
        return (selsJS, fnJS)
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
            case .invokeWasm(let inv): emitWasmInvoke(inv)
        }
    }

    private static func emitWasmInvoke(_ inv: LiveWasmInvocation) -> String {
        var fields = [
            "module:\(quote(inv.module))",
            "fn:\(quote(inv.function))",
            "resultSignal:\(quote(inv.resultSignal))",
            "memory:\(quote(inv.memoryExport))",
            "allocFn:\(quote(inv.allocExport))",
            "freeFn:\(quote(inv.freeExport))",
            "outCapacity:\(inv.outCapacity)"
        ]
        if let statusSignal = inv.statusSignal {
            fields.append("statusSignal:\(quote(statusSignal))")
        }
        if let errorSignal = inv.errorSignal {
            fields.append("errorSignal:\(quote(errorSignal))")
        }
        return "rt.invokeWasm({\(fields.joined(separator: ","))}, \(emitExpr(inv.input)));"
    }

    private static func emitObject(_ map: [String: LiveExprNode]) -> String {
        let entries = map.keys.sorted()
            .compactMap { k in
                map[k].map { "\(quote(k)):\(emitExpr($0))" }
            }
        return "{\(entries.joined(separator: ","))}"
    }

    private static func quote(_ raw: String) -> String {
        var encoder = AemiJSON.JSONEncoder()
        encoder.options.escapeHTMLUnsafe = true
        guard let bytes = try? encoder.encodeToBytes(raw) else { return "\"\"" }
        return String(decoding: bytes, as: UTF8.self)
    }
}
