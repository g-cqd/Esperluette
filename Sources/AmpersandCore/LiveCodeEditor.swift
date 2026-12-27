public import AemiCSS
public import EsperluetteCore
public import EsperluetteHTML

/// Specification for invoking a client-side WebAssembly export from a ``LiveStmt/invokeWasm(_:)``
/// event handler via `WebAssembly.instantiateStreaming` and linear-memory string buffers.
public struct LiveWasmInvocation: Sendable, Hashable {
    /// Either a root-relative `.wasm` URL (e.g. `"/assets/wasm/al.wasm"`) or a `SiteAsset.wasm`
    /// `identifier` resolved automatically from `<meta name="es-wasm:<identifier>" content="...">`.
    public let module: String
    /// Exported WebAssembly function name (`(inPtr, inLen, outPtr, outCap) -> outLen`).
    public let function: String
    /// Input expression encoded as UTF-8 into WASM linear memory.
    public let input: LiveExprNode
    /// Target ``Signal`` ID receiving the UTF-8 output string (or return value string).
    public let resultSignal: String
    /// Optional ``Signal`` ID updated to `"ok"` or `"error"`.
    public let statusSignal: String?
    /// Optional ``Signal`` ID receiving caught error messages.
    public let errorSignal: String?
    /// Exported linear memory name (defaults to `"memory"`).
    public let memoryExport: String
    /// Optional exported allocator function `(size) -> ptr` (defaults to `"alloc"`).
    public let allocExport: String
    /// Optional exported deallocator function `(ptr, size) -> void` (defaults to `"dealloc"`).
    public let freeExport: String
    /// Output buffer capacity in bytes (defaults to `65_536`).
    public let outCapacity: Int

    public init(
        module: String,
        function: String,
        input: LiveExprNode,
        resultSignal: String,
        statusSignal: String? = nil,
        errorSignal: String? = nil,
        memoryExport: String = "memory",
        allocExport: String = "alloc",
        freeExport: String = "dealloc",
        outCapacity: Int = 65_536
    ) {
        self.module = module
        self.function = function
        self.input = input
        self.resultSignal = resultSignal
        self.statusSignal = statusSignal
        self.errorSignal = errorSignal
        self.memoryExport = memoryExport
        self.allocExport = allocExport
        self.freeExport = freeExport
        self.outCapacity = outCapacity
    }
}

/// One regex tokenization rule for ``LiveCodeEditor`` (rendered strictly via `DocumentFragment` +
/// `createElement("span")` + `textContent`, zero `innerHTML`!).
public struct CodeTokenRule: Sendable, Hashable {
    /// CSS class token applied to matched `<span class="...">` elements (preserved & compacted by `AemiCSSOptimizer`).
    public let tokenClass: CSSClass
    /// Sticky (`y`-flag) JavaScript regex pattern matching a single token at the current cursor.
    public let pattern: String

    public init(tokenClass: CSSClass, pattern: String) {
        self.tokenClass = tokenClass
        self.pattern = pattern
    }

    /// Standard built-in syntax highlighting rules (`tok-comment`, `tok-string`, `tok-keyword`, `tok-type`, `tok-number`, `tok-attr`).
    public static func defaultRules(
        keywords: [String] = [
            "fun", "let", "var", "struct", "enum", "protocol", "if", "else", "for", "while",
            "switch", "case", "default", "return", "yield", "mut", "inout", "pub", "private",
            "mod", "use", "spec", "requires", "ensures", "effects", "test", "unsafe", "linear",
            "local", "proven", "seam", "async", "await", "try", "catch", "throw", "defer", "true", "false"
        ]
    ) -> [Self] {
        let kwAlt = keywords.joined(separator: "|")
        return [
            Self(tokenClass: CSSClass("tok-comment"), pattern: #"\/\/[^\n]*|\/\*[\s\S]*?\*\/"#),
            Self(tokenClass: CSSClass("tok-string"), pattern: #"b?"(?:\\.|[^"\\])*""#),
            Self(tokenClass: CSSClass("tok-attr"), pattern: #"@[A-Za-z_][A-Za-z0-9_]*"#),
            Self(tokenClass: CSSClass("tok-keyword"), pattern: #"\b(?:\#(kwAlt))\b"#),
            Self(tokenClass: CSSClass("tok-type"), pattern: #"\b[A-Z][A-Za-z0-9_]*\b"#),
            Self(tokenClass: CSSClass("tok-number"), pattern: #"\b(?:0x[0-9a-fA-F_]+|[0-9][0-9_]*(?:\.[0-9_]+)?)\b"#)
        ]
    }
}

/// Compiled binding metadata for ``LiveCodeEditor`` collected into ``LiveIR/codeEditors``.
public struct LiveCodeEditorBinding: Sendable, Hashable {
    public let textareaID: String
    public let overlayID: String
    public let signalID: String
    public let tabWidth: Int
    public let rules: [CodeTokenRule]

    public init(
        textareaID: String,
        overlayID: String,
        signalID: String,
        tabWidth: Int = 4,
        rules: [CodeTokenRule]
    ) {
        self.textareaID = textareaID
        self.overlayID = overlayID
        self.signalID = signalID
        self.tabWidth = tabWidth
        self.rules = rules
    }
}

/// Zero-`innerHTML`, Trusted-Types-clean highlighted code editor primitive backed by an
/// accessible `<textarea>` synced (input, scroll, Tab indentation) to a `<pre aria-hidden="true">`
/// overlay painted exclusively via `DocumentFragment` + `<span class="tok-*">` + `textContent`.
public struct LiveCodeEditor: HTMLPrimitive {
    public typealias Body = Never

    public let id: String
    public let signal: Signal<String>
    public let label: String
    public let tabWidth: Int
    public let rules: [CodeTokenRule]
    public let containerClasses: [CSSClass]
    public let textareaClasses: [CSSClass]
    public let overlayClasses: [CSSClass]

    public init(
        id: String,
        code: Signal<String>,
        label: String = "Source code editor",
        tabWidth: Int = 4,
        rules: [CodeTokenRule] = CodeTokenRule.defaultRules(),
        containerClasses: [CSSClass] = [],
        textareaClasses: [CSSClass] = [],
        overlayClasses: [CSSClass] = []
    ) {
        self.id = id
        self.signal = code
        self.label = label
        self.tabWidth = tabWidth
        self.rules = rules
        self.containerClasses = containerClasses
        self.textareaClasses = textareaClasses
        self.overlayClasses = overlayClasses
    }

    public func renderHTML(into session: inout RenderSession, scope: RenderScope) {
        let taID = "\(id)-input"
        let ovID = "\(id)-overlay"
        if scope.environment[CollectLiveIREnvironmentKey.self] {
            let dynClasses = Set(rules.map(\.tokenClass))
            let binding = LiveCodeEditorBinding(
                textareaID: taID,
                overlayID: ovID,
                signalID: signal.id,
                tabWidth: tabWidth,
                rules: rules
            )
            session.preferences.contribute(
                LiveIRPreferenceKey.self,
                value: LiveIR(
                    signals: [signal.decl],
                    codeEditors: [binding],
                    dynamicClasses: dynClasses
                )
            )
        }

        session.openLiveTag("div", attrs: [("id", id)], classes: containerClasses, mode: scope.mode)
        session.openLiveTag(
            "pre",
            attrs: [("id", ovID), ("aria-hidden", "true")],
            classes: overlayClasses,
            mode: scope.mode
        )
        ViewRenderer.render(Text(signal.initial), into: &session, scope: scope)
        session.html.closeTag("pre")
        session.openLiveTag(
            "textarea",
            attrs: [
                ("id", taID),
                ("aria-label", label),
                ("spellcheck", "false"),
                ("autocapitalize", "off"),
                ("autocomplete", "off")
            ],
            classes: textareaClasses,
            mode: scope.mode
        )
        ViewRenderer.render(Text(signal.initial), into: &session, scope: scope)
        session.html.closeTag("textarea")
        session.html.closeTag("div")
    }
}
