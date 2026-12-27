public import AemiCSS
public import EsperluetteCore

/// Typed client expression AST compiled by ``AmpersandCompiler`` into glitch-free signal reads
/// (zero `eval`, zero `innerHTML`, deterministic ES module output).
public indirect enum LiveExprNode: Sendable, Hashable {
    public enum BinaryOp: String, Sendable, Hashable {
        case eq = "==="
        case neq = "!=="
        case lt = "<"
        case lte = "<="
        case gt = ">"
        case gte = ">="
        case and = "&&"
        case or = "||"
        case add = "+"
        case sub = "-"
        case mul = "*"
    }

    case signal(String)
    case derived(String)
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case binary(BinaryOp, LiveExprNode, LiveExprNode)
    case not(LiveExprNode)
    case ternary(cond: LiveExprNode, then: LiveExprNode, else: LiveExprNode)
    case concat([LiveExprNode])
    case field(LiveExprNode, String)
    case eventValue
    case eventDataset(String)
}

/// Typed client statement compiled into a document-delegated event handler.
public indirect enum LiveStmt: Sendable, Hashable {
    case setSignal(id: String, value: LiveExprNode)
    case toggleSignal(id: String)
    case batch([LiveStmt])
    case dispatchMutation(kind: String, payload: [String: LiveExprNode])
    case postWorker(type: String, payload: [String: LiveExprNode])
    /// Streams a WebAssembly module (`WebAssembly.instantiateStreaming`), passes UTF-8 `input`
    /// through linear memory to the exported function, and writes the output into `resultSignal`.
    case invokeWasm(LiveWasmInvocation)
}

/// Compiled DOM binding attached to an SSR element via `data-es-b="<bindingID>"`.
public enum LiveDOMBinding: Sendable, Hashable {
    case text(bindingID: String, expr: LiveExprNode)
    case attr(bindingID: String, name: String, expr: LiveExprNode)
    case classToggle(bindingID: String, token: CSSClass, when: LiveExprNode)

    public static func text(id: String, expr: LiveExprNode) -> Self {
        .text(bindingID: id, expr: expr)
    }

    public static func attr(id: String, name: String, expr: LiveExprNode) -> Self {
        .attr(bindingID: id, name: name, expr: expr)
    }

    public static func classToggle(id: String, token: CSSClass, when: LiveExprNode) -> Self {
        .classToggle(bindingID: id, token: token, when: when)
    }
}

/// Document-delegated O(1) event handler bound via `data-es-on-<event>="<handlerID>"`.
public struct LiveDelegatedHandler: Sendable, Hashable {
    public let handlerID: String
    public let event: String
    public let preventDefault: Bool
    public let body: LiveStmt

    public init(handlerID: String, event: String, preventDefault: Bool = false, body: LiveStmt) {
        self.handlerID = handlerID
        self.event = event
        self.preventDefault = preventDefault
        self.body = body
    }
}

/// Compiled keyed-LIS `<template>` list binding collected automatically by ``LiveList``.
public struct LiveListBinding: Sendable, Hashable {
    public struct FieldSlot: Sendable, Hashable {
        public let selector: String
        public let field: String
        public let prefix: String
        public let suffix: String
        public let fixedDecimals: Int?
        public let scale: Double?
        public let datasetAttr: String?
        public let classWhenEq: (value: String, token: CSSClass)?

        public init(
            selector: String,
            field: String,
            prefix: String = "",
            suffix: String = "",
            fixedDecimals: Int? = nil,
            scale: Double? = nil,
            datasetAttr: String? = nil,
            classWhenEq: (value: String, token: CSSClass)? = nil
        ) {
            self.selector = selector
            self.field = field
            self.prefix = prefix
            self.suffix = suffix
            self.fixedDecimals = fixedDecimals
            self.scale = scale
            self.datasetAttr = datasetAttr
            self.classWhenEq = classWhenEq
        }

        public static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.selector == rhs.selector && lhs.field == rhs.field && lhs.prefix == rhs.prefix
                && lhs.suffix == rhs.suffix && lhs.fixedDecimals == rhs.fixedDecimals
                && lhs.scale == rhs.scale && lhs.datasetAttr == rhs.datasetAttr
                && lhs.classWhenEq?.value == rhs.classWhenEq?.value
                && lhs.classWhenEq?.token == rhs.classWhenEq?.token
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(selector)
            hasher.combine(field)
            hasher.combine(prefix)
            hasher.combine(suffix)
            hasher.combine(fixedDecimals)
            hasher.combine(scale)
            hasher.combine(datasetAttr)
            hasher.combine(classWhenEq?.value)
            hasher.combine(classWhenEq?.token)
        }
    }

    public let hostID: String
    public let templateID: String
    public let signalID: String
    public let keyField: String
    public let slots: [FieldSlot]

    public init(
        hostID: String,
        templateID: String,
        signalID: String,
        keyField: String,
        slots: [FieldSlot]
    ) {
        self.hostID = hostID
        self.templateID = templateID
        self.signalID = signalID
        self.keyField = keyField
        self.slots = slots
    }
}

/// Compiled virtualized list binding collected automatically by ``LiveVirtualList``.
public struct LiveVirtualListBinding: Sendable, Hashable {
    public let viewportID: String
    public let spacerID: String
    public let listID: String
    public let templateID: String
    public let signalID: String
    public let rowHeight: Int
    public let slots: [LiveListBinding.FieldSlot]

    public init(
        viewportID: String,
        spacerID: String,
        listID: String,
        templateID: String,
        signalID: String,
        rowHeight: Int,
        slots: [LiveListBinding.FieldSlot]
    ) {
        self.viewportID = viewportID
        self.spacerID = spacerID
        self.listID = listID
        self.templateID = templateID
        self.signalID = signalID
        self.rowHeight = rowHeight
        self.slots = slots
    }
}

/// Compiled interactive table binding collected automatically by ``LiveTable``.
public struct LiveTableBinding: Sendable, Hashable {
    public let id: String
    public let tbodyID: String
    public let templateID: String
    public let signalID: String
    public let keyField: String
    public let searchFields: [String]
    public let hideableCols: [String]
    public let pageSize: Int
    public let selectable: Bool
    public let slots: [LiveListBinding.FieldSlot]

    public init(
        id: String,
        tbodyID: String,
        templateID: String,
        signalID: String,
        keyField: String,
        searchFields: [String],
        hideableCols: [String],
        pageSize: Int,
        selectable: Bool,
        slots: [LiveListBinding.FieldSlot]
    ) {
        self.id = id
        self.tbodyID = tbodyID
        self.templateID = templateID
        self.signalID = signalID
        self.keyField = keyField
        self.searchFields = searchFields
        self.hideableCols = hideableCols
        self.pageSize = pageSize
        self.selectable = selectable
        self.slots = slots
    }
}

/// Complete client binding IR collected automatically during a Swift `View` render pass.
public struct LiveIR: Sendable, Hashable {
    /// Alias for ``LiveDOMBinding`` matching `LiveIR.Binding.text(id:expr:)` ergonomics.
    public typealias Binding = LiveDOMBinding

    public struct SignalDecl: Sendable, Hashable {
        public let id: String
        public let initialJSON: String

        public init(id: String, initialJSON: String) {
            self.id = id
            self.initialJSON = initialJSON
        }
    }

    public struct DerivedDecl: Sendable, Hashable {
        public let id: String
        public let expr: LiveExprNode

        public init(id: String, expr: LiveExprNode) {
            self.id = id
            self.expr = expr
        }
    }

    public var signals: [SignalDecl] = []
    public var derived: [DerivedDecl] = []
    public var bindings: [LiveDOMBinding] = []
    public var listBindings: [LiveListBinding] = []
    public var virtualListBindings: [LiveVirtualListBinding] = []
    public var tableBindings: [LiveTableBinding] = []
    public var codeEditors: [LiveCodeEditorBinding] = []
    public var handlers: [LiveDelegatedHandler] = []
    /// Automatically set when a ``LiveDialog`` is rendered so the kernel's dialog click handler
    /// is tree-shaken out of pages that do not use modals.
    public var hasDialogs: Bool = false
    /// Automatically extracted from every ``LiveToggle``, ``LiveList``, ``LiveTable``, and
    /// ``LiveCodeEditor`` so `AemiCSSOptimizer` never prunes CSS classes toggled on the client.
    public var dynamicClasses: Set<CSSClass> = []

    public init(
        signals: [SignalDecl] = [],
        derived: [DerivedDecl] = [],
        bindings: [LiveDOMBinding] = [],
        listBindings: [LiveListBinding] = [],
        virtualListBindings: [LiveVirtualListBinding] = [],
        tableBindings: [LiveTableBinding] = [],
        codeEditors: [LiveCodeEditorBinding] = [],
        handlers: [LiveDelegatedHandler] = [],
        hasDialogs: Bool = false,
        dynamicClasses: Set<CSSClass> = []
    ) {
        self.signals = signals
        self.derived = derived
        self.bindings = bindings
        self.listBindings = listBindings
        self.virtualListBindings = virtualListBindings
        self.tableBindings = tableBindings
        self.codeEditors = codeEditors
        self.handlers = handlers
        self.hasDialogs = hasDialogs
        self.dynamicClasses = dynamicClasses
    }

    public var isEmpty: Bool {
        signals.isEmpty && derived.isEmpty && bindings.isEmpty && listBindings.isEmpty
            && virtualListBindings.isEmpty && tableBindings.isEmpty && codeEditors.isEmpty
            && handlers.isEmpty && !hasDialogs
    }

    /// Exact minimal set of ``AmpersandKernel/Features`` required by this page's rendered view tree.
    public var requiredKernelFeatures: AmpersandKernel.Features {
        var f: AmpersandKernel.Features = []
        if !listBindings.isEmpty || !tableBindings.isEmpty { f.insert(.lists) }
        if !virtualListBindings.isEmpty { f.insert(.virtualList) }
        if !tableBindings.isEmpty { f.insert(.table) }
        if !codeEditors.isEmpty { f.insert(.codeEditor) }
        if !handlers.isEmpty { f.insert(.delegation) }
        if handlers.contains(where: { Self.stmtUsesWasm($0.body) }) { f.insert(.wasm) }
        if hasDialogs { f.insert(.dialogs) }
        if !listBindings.isEmpty || !virtualListBindings.isEmpty || !tableBindings.isEmpty {
            f.insert(.stateReader)
        }
        return f
    }

    private static func stmtUsesWasm(_ stmt: LiveStmt) -> Bool {
        switch stmt {
            case .invokeWasm: true
            case .batch(let stmts): stmts.contains(where: stmtUsesWasm)
            case .setSignal, .toggleSignal, .dispatchMutation, .postWorker: false
        }
    }

    public mutating func merge(_ other: Self) {
        var seenSig = Set(signals.map(\.id))
        for s in other.signals where seenSig.insert(s.id).inserted { signals.append(s) }
        var seenDer = Set(derived.map(\.id))
        for d in other.derived where seenDer.insert(d.id).inserted { derived.append(d) }
        bindings.append(contentsOf: other.bindings)
        var seenList = Set(listBindings.map(\.hostID))
        for l in other.listBindings where seenList.insert(l.hostID).inserted { listBindings.append(l) }
        var seenVList = Set(virtualListBindings.map(\.viewportID))
        for v in other.virtualListBindings where seenVList.insert(v.viewportID).inserted {
            virtualListBindings.append(v)
        }
        var seenTable = Set(tableBindings.map(\.id))
        for t in other.tableBindings where seenTable.insert(t.id).inserted { tableBindings.append(t) }
        var seenEd = Set(codeEditors.map(\.textareaID))
        for ed in other.codeEditors where seenEd.insert(ed.textareaID).inserted { codeEditors.append(ed) }
        var seenH = Set(handlers.map(\.handlerID))
        for h in other.handlers where seenH.insert(h.handlerID).inserted { handlers.append(h) }
        hasDialogs = hasDialogs || other.hasDialogs
        dynamicClasses.formUnion(other.dynamicClasses)
    }
}

/// Environment flag controlling whether live views collect ``LiveIR`` metadata during rendering
/// (`true` during boot/compilation, `false` on hot per-request HTML renders).
public enum CollectLiveIREnvironmentKey: EnvironmentKey {
    public static let defaultValue: Bool = true
}

/// Upward-bubbling `PreferenceKey` collecting ``LiveIR`` from every live view rendered in a Swift view tree.
public enum LiveIRPreferenceKey: PreferenceKey {
    public typealias Value = LiveIR

    public static var defaultValue: LiveIR { LiveIR() }

    public static func reduce(value: inout LiveIR, nextValue: () -> LiveIR) {
        value.merge(nextValue())
    }
}
