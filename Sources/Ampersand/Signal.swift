internal import AemiJSON

/// Self-tracking expression carrying both the compiled ``LiveExprNode`` AST and every upstream
/// ``Signal`` / ``Derived`` declaration it references, so views register dependencies automatically.
public struct LiveExpr: Sendable, Hashable,
    ExpressibleByStringLiteral, ExpressibleByStringInterpolation,
    ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral, ExpressibleByBooleanLiteral
{
    public let expr: LiveExprNode
    public let signals: [LiveIR.SignalDecl]
    public let derived: [LiveIR.DerivedDecl]

    public init(
        _ expr: LiveExprNode,
        signals: [LiveIR.SignalDecl] = [],
        derived: [LiveIR.DerivedDecl] = []
    ) {
        self.expr = expr
        self.signals = signals
        self.derived = derived
    }

    public init(stringLiteral value: String) { self.init(.string(value)) }
    public init(integerLiteral value: Int) { self.init(.int(value)) }
    public init(floatLiteral value: Double) { self.init(.double(value)) }
    public init(booleanLiteral value: Bool) { self.init(.bool(value)) }

    /// Enables Swift string interpolation like `"\(openCount) open"` directly inside ``Derived``.
    public struct StringInterpolation: StringInterpolationProtocol {
        var parts: [LiveExprNode] = []
        var signals: [LiveIR.SignalDecl] = []
        var derived: [LiveIR.DerivedDecl] = []

        public init(literalCapacity: Int, interpolationCount: Int) {
            parts.reserveCapacity(literalCapacity + interpolationCount)
        }

        public mutating func appendLiteral(_ literal: String) {
            if !literal.isEmpty { parts.append(.string(literal)) }
        }

        public mutating func appendInterpolation<V: Encodable & Sendable>(_ signal: Signal<V>) {
            parts.append(signal.node)
            signals.append(signal.decl)
        }

        public mutating func appendInterpolation<V: Sendable>(_ derivedValue: Derived<V>) {
            parts.append(derivedValue.node)
            signals.append(contentsOf: derivedValue.upstreamSignals)
            derived.append(contentsOf: derivedValue.upstreamDerived)
            derived.append(derivedValue.decl)
        }

        public mutating func appendInterpolation(_ expr: LiveExpr) {
            parts.append(expr.expr)
            signals.append(contentsOf: expr.signals)
            derived.append(contentsOf: expr.derived)
        }
    }

    public init(stringInterpolation: StringInterpolation) {
        let ast: LiveExprNode =
            switch stringInterpolation.parts.count {
                case 0: .string("")
                case 1: stringInterpolation.parts[0]
                default: .concat(stringInterpolation.parts)
            }
        self.init(ast, signals: stringInterpolation.signals, derived: stringInterpolation.derived)
    }

    /// Conditional expression (`self ? trueBranch : falseBranch`), merging all upstream dependencies.
    public func when(then trueBranch: Self, else falseBranch: Self) -> Self {
        Self(
            .ternary(cond: expr, then: trueBranch.expr, else: falseBranch.expr),
            signals: signals + trueBranch.signals + falseBranch.signals,
            derived: derived + trueBranch.derived + falseBranch.derived
        )
    }

    /// Contributes all tracked upstream signals and derived formulas as a ``LiveIR``.
    public var dependencyIR: LiveIR {
        LiveIR(signals: signals, derived: derived)
    }
}

/// Typed handle for mutable client state (`Signal("openCount", initial: 0)`).
///
/// Signals compose with regular Swift operators (`+`, `-`, `*`, `>`, `<`, `==~`, `!`) and string
/// interpolation (`"\(openCount) open"`), and register themselves automatically when passed to
/// ``LiveText`` or ``LiveToggle``.
public struct Signal<Value: Encodable & Sendable>: Sendable, Hashable {
    public let id: String
    public let initial: Value
    public let initialJSON: String

    public init(_ id: String, initial: Value) {
        self.id = id
        self.initial = initial
        if let i = initial as? Int {
            self.initialJSON = String(i)
        } else if let b = initial as? Bool {
            self.initialJSON = b ? "true" : "false"
        } else if let d = initial as? Double, d.isFinite {
            self.initialJSON = String(d)
        } else {
            var encoder = AemiJSON.JSONEncoder()
            encoder.options.keyOrder = .sorted
            if let bytes = try? encoder.encodeToBytes(initial) {
                self.initialJSON = String(decoding: bytes, as: UTF8.self)
            } else {
                self.initialJSON = "null"
            }
        }
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.initialJSON == rhs.initialJSON
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(initialJSON)
    }

    public var node: LiveExprNode { .signal(id) }
    public var live: LiveExpr { LiveExpr(.signal(id), signals: [decl]) }
    public var decl: LiveIR.SignalDecl { .init(id: id, initialJSON: initialJSON) }
    public var initialText: String { "\(initial)" }
}

/// Typed handle for a lazy, glitch-free formula computed from upstream signals.
public struct Derived<Value: Sendable>: Sendable, Hashable {
    public let id: String
    public let expression: LiveExprNode
    public let upstreamSignals: [LiveIR.SignalDecl]
    public let upstreamDerived: [LiveIR.DerivedDecl]

    public init(_ id: String, _ liveExpr: LiveExpr) {
        self.id = id
        self.expression = liveExpr.expr
        self.upstreamSignals = liveExpr.signals
        self.upstreamDerived = liveExpr.derived
    }

    public var node: LiveExprNode { .derived(id) }
    public var live: LiveExpr {
        LiveExpr(.derived(id), signals: upstreamSignals, derived: upstreamDerived + [decl])
    }
    public var decl: LiveIR.DerivedDecl { .init(id: id, expr: expression) }

    /// Conditional expression (`self ? trueBranch : falseBranch`).
    public func when(then trueBranch: LiveExpr, else falseBranch: LiveExpr) -> LiveExpr {
        live.when(then: trueBranch, else: falseBranch)
    }
}

infix operator ==~ : ComparisonPrecedence
infix operator !=~ : ComparisonPrecedence

extension LiveExpr {
    public static func + (lhs: Self, rhs: Self) -> Self { binary(.add, lhs, rhs) }
    public static func - (lhs: Self, rhs: Self) -> Self { binary(.sub, lhs, rhs) }
    public static func * (lhs: Self, rhs: Self) -> Self { binary(.mul, lhs, rhs) }
    public static func ==~ (lhs: Self, rhs: Self) -> Self { binary(.eq, lhs, rhs) }
    public static func !=~ (lhs: Self, rhs: Self) -> Self { binary(.neq, lhs, rhs) }
    public static func < (lhs: Self, rhs: Self) -> Self { binary(.lt, lhs, rhs) }
    public static func <= (lhs: Self, rhs: Self) -> Self { binary(.lte, lhs, rhs) }
    public static func > (lhs: Self, rhs: Self) -> Self { binary(.gt, lhs, rhs) }
    public static func >= (lhs: Self, rhs: Self) -> Self { binary(.gte, lhs, rhs) }
    public static func && (lhs: Self, rhs: Self) -> Self { binary(.and, lhs, rhs) }
    public static func || (lhs: Self, rhs: Self) -> Self { binary(.or, lhs, rhs) }
    public static prefix func ! (value: Self) -> Self {
        Self(.not(value.expr), signals: value.signals, derived: value.derived)
    }

    private static func binary(_ op: LiveExprNode.BinaryOp, _ lhs: Self, _ rhs: Self) -> Self {
        Self(
            .binary(op, lhs.expr, rhs.expr),
            signals: lhs.signals + rhs.signals,
            derived: lhs.derived + rhs.derived
        )
    }
}

extension Signal {
    public static func + <Other>(lhs: Self, rhs: Signal<Other>) -> LiveExpr { lhs.live + rhs.live }
    public static func + (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live + rhs }
    public static func + (lhs: LiveExpr, rhs: Self) -> LiveExpr { lhs + rhs.live }
    public static func - <Other>(lhs: Self, rhs: Signal<Other>) -> LiveExpr { lhs.live - rhs.live }
    public static func - (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live - rhs }
    public static func - (lhs: LiveExpr, rhs: Self) -> LiveExpr { lhs - rhs.live }
    public static func * <Other>(lhs: Self, rhs: Signal<Other>) -> LiveExpr { lhs.live * rhs.live }
    public static func * (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live * rhs }
    public static func * (lhs: LiveExpr, rhs: Self) -> LiveExpr { lhs * rhs.live }
    public static func > (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live > rhs }
    public static func >= (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live >= rhs }
    public static func < (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live < rhs }
    public static func <= (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live <= rhs }
    public static func ==~ (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live ==~ rhs }
    public static func !=~ (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live !=~ rhs }
    public static func == (lhs: Self, rhs: Int) -> LiveExpr { lhs.live ==~ .init(integerLiteral: rhs) }
    public static func != (lhs: Self, rhs: Int) -> LiveExpr { lhs.live !=~ .init(integerLiteral: rhs) }
    public static func == (lhs: Self, rhs: Bool) -> LiveExpr { lhs.live ==~ .init(booleanLiteral: rhs) }
    public static func != (lhs: Self, rhs: Bool) -> LiveExpr { lhs.live !=~ .init(booleanLiteral: rhs) }
    public static func == (lhs: Self, rhs: String) -> LiveExpr { lhs.live ==~ .init(stringLiteral: rhs) }
    public static func != (lhs: Self, rhs: String) -> LiveExpr { lhs.live !=~ .init(stringLiteral: rhs) }
    public static func == (lhs: Self, rhs: Double) -> LiveExpr { lhs.live ==~ .init(floatLiteral: rhs) }
    public static func != (lhs: Self, rhs: Double) -> LiveExpr { lhs.live !=~ .init(floatLiteral: rhs) }
    public static func == (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live ==~ rhs }
    public static func != (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live !=~ rhs }
    public static func && (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live && rhs }
    public static func || (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live || rhs }
    public static prefix func ! (value: Self) -> LiveExpr { !value.live }
}

extension Derived {
    public static func + <Other>(lhs: Self, rhs: Signal<Other>) -> LiveExpr { lhs.live + rhs.live }
    public static func - <Other>(lhs: Self, rhs: Signal<Other>) -> LiveExpr { lhs.live - rhs.live }
    public static func + (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live + rhs }
    public static func - (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live - rhs }
    public static func > (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live > rhs }
    public static func >= (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live >= rhs }
    public static func < (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live < rhs }
    public static func <= (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live <= rhs }
    public static func == (lhs: Self, rhs: Int) -> LiveExpr { lhs.live ==~ .init(integerLiteral: rhs) }
    public static func != (lhs: Self, rhs: Int) -> LiveExpr { lhs.live !=~ .init(integerLiteral: rhs) }
    public static func == (lhs: Self, rhs: Bool) -> LiveExpr { lhs.live ==~ .init(booleanLiteral: rhs) }
    public static func != (lhs: Self, rhs: Bool) -> LiveExpr { lhs.live !=~ .init(booleanLiteral: rhs) }
    public static func == (lhs: Self, rhs: String) -> LiveExpr { lhs.live ==~ .init(stringLiteral: rhs) }
    public static func != (lhs: Self, rhs: String) -> LiveExpr { lhs.live !=~ .init(stringLiteral: rhs) }
    public static func == (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live ==~ rhs }
    public static func != (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live !=~ rhs }
    public static func && (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live && rhs }
    public static func || (lhs: Self, rhs: LiveExpr) -> LiveExpr { lhs.live || rhs }
    public static prefix func ! (value: Self) -> LiveExpr { !value.live }
}
