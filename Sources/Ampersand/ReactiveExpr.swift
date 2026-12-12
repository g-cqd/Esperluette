public import AemiCSS

/// Typed reactive client expression AST compiled by ``ReactiveJSCompiler`` into fine-grained
/// push-pull signal reads (zero `eval`, zero `innerHTML`, deterministic ES module output).
public indirect enum ReactiveExpr: Sendable, Hashable {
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
    case binary(BinaryOp, ReactiveExpr, ReactiveExpr)
    case not(ReactiveExpr)
    case ternary(cond: ReactiveExpr, then: ReactiveExpr, else: ReactiveExpr)
    case concat([ReactiveExpr])
    case field(ReactiveExpr, String)
    case eventValue
    case eventDataset(String)
}

/// Typed reactive statement compiled into an O(1) document-delegated event handler.
public indirect enum ReactiveStmt: Sendable, Hashable {
    case setSignal(id: String, value: ReactiveExpr)
    case toggleSignal(id: String)
    case batch([ReactiveStmt])
    case dispatchMutation(kind: String, payload: [String: ReactiveExpr])
    case postWorker(type: String, payload: [String: ReactiveExpr])
}

/// Compiled DOM binding attached to an SSR element via `data-es-b="<bindingID>"`.
public enum ReactiveDOMBinding: Sendable, Hashable {
    case text(bindingID: String, expr: ReactiveExpr)
    case attr(bindingID: String, name: String, expr: ReactiveExpr)
    case classToggle(bindingID: String, token: CSSClass, when: ReactiveExpr)
}

/// Document-delegated O(1) resumable event handler bound via `data-es-on="<event>:<handlerID>"`.
public struct ReactiveDelegatedHandler: Sendable, Hashable {
    public let handlerID: String
    public let event: String
    public let preventDefault: Bool
    public let body: ReactiveStmt

    public init(handlerID: String, event: String, preventDefault: Bool = false, body: ReactiveStmt) {
        self.handlerID = handlerID
        self.event = event
        self.preventDefault = preventDefault
        self.body = body
    }
}

/// Compiled keyed-LIS `<template>` list binding registered automatically by ``ReactiveForEach``.
public struct ReactiveListBinding: Sendable, Hashable {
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

/// Complete tierless reactive IR collected automatically from a Swift `View` render pass.
public struct ReactiveIRModule: Sendable, Hashable {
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
        public let expr: ReactiveExpr

        public init(id: String, expr: ReactiveExpr) {
            self.id = id
            self.expr = expr
        }
    }

    public var signals: [SignalDecl] = []
    public var derived: [DerivedDecl] = []
    public var bindings: [ReactiveDOMBinding] = []
    public var listBindings: [ReactiveListBinding] = []
    public var handlers: [ReactiveDelegatedHandler] = []
    /// Mechanically extracted from every `ReactiveClassToggle` / `ReactiveForEach` — fed into
    /// `AemiCSSOptimizer` so dynamic client CSS classes can NEVER be wrongly pruned (POPL 2015).
    public var dynamicClasses: Set<CSSClass> = []

    public init(
        signals: [SignalDecl] = [],
        derived: [DerivedDecl] = [],
        bindings: [ReactiveDOMBinding] = [],
        listBindings: [ReactiveListBinding] = [],
        handlers: [ReactiveDelegatedHandler] = [],
        dynamicClasses: Set<CSSClass> = []
    ) {
        self.signals = signals
        self.derived = derived
        self.bindings = bindings
        self.listBindings = listBindings
        self.handlers = handlers
        self.dynamicClasses = dynamicClasses
    }

    public var isEmpty: Bool {
        signals.isEmpty && derived.isEmpty && bindings.isEmpty && listBindings.isEmpty && handlers.isEmpty
    }

    public mutating func merge(_ other: Self) {
        var seenSig = Set(signals.map(\.id))
        for s in other.signals where seenSig.insert(s.id).inserted { signals.append(s) }
        var seenDer = Set(derived.map(\.id))
        for d in other.derived where seenDer.insert(d.id).inserted { derived.append(d) }
        bindings.append(contentsOf: other.bindings)
        var seenList = Set(listBindings.map(\.hostID))
        for l in other.listBindings where seenList.insert(l.hostID).inserted { listBindings.append(l) }
        var seenH = Set(handlers.map(\.handlerID))
        for h in other.handlers where seenH.insert(h.handlerID).inserted { handlers.append(h) }
        dynamicClasses.formUnion(other.dynamicClasses)
    }
}
