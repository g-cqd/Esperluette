/// Typed scalar payload value for ``SyncMutation`` (strictly `Codable`, `Sendable`, `Hashable` —
/// zero untyped `Any` bags).
public enum SyncPayloadValue: Codable, Sendable, Hashable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case null

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    public var intValue: Int? {
        if case .int(let i) = self { return i }
        if case .double(let d) = self { return Int(d) }
        return nil
    }

    public var boolValue: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? c.decode(Int.self) {
            self = .int(i)
        } else if let d = try? c.decode(Double.self) {
            self = .double(d)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else {
            self = .null
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
            case .string(let s): try c.encode(s)
            case .int(let i): try c.encode(i)
            case .double(let d): try c.encode(d)
            case .bool(let b): try c.encode(b)
            case .null: try c.encodeNil()
        }
    }
}

/// Typed wire records for the Local-First Server-Authoritative Optimistic Rebase Sync Protocol
/// (Replicache / Zero architecture with HLC causal ordering and field-level merge/conflict detection).
public struct SyncMutation: Codable, Sendable, Hashable {
    public let id: String
    public let kind: String
    public let payload: [String: SyncPayloadValue]
    public let hlc: String
    public let baseVersion: Int

    public init(
        id: String,
        kind: String,
        payload: [String: SyncPayloadValue],
        hlc: String,
        baseVersion: Int = 0
    ) {
        self.id = id
        self.kind = kind
        self.payload = payload
        self.hlc = hlc
        self.baseVersion = baseVersion
    }
}

/// Client push request containing an ordered batch of idempotent offline/optimistic mutations.
public struct SyncPushRequest: Codable, Sendable, Hashable {
    public let tenantID: String
    public let mutations: [SyncMutation]
    public let lastSeq: Int

    public init(tenantID: String, mutations: [SyncMutation], lastSeq: Int) {
        self.tenantID = tenantID
        self.mutations = mutations
        self.lastSeq = lastSeq
    }
}

/// Explicit conflict notice emitted when a client mutation was merged/rebased against a concurrent
/// server update on the same entity (zero silent data loss).
public struct SyncConflict: Codable, Sendable, Hashable {
    public let mutationID: String
    public let entityID: String
    public let field: String
    public let resolution: String
    public let reason: String

    public init(
        mutationID: String,
        entityID: String,
        field: String,
        resolution: String,
        reason: String
    ) {
        self.mutationID = mutationID
        self.entityID = entityID
        self.field = field
        self.resolution = resolution
        self.reason = reason
    }
}

/// Pure-Swift deterministic **Optimistic Rebase & Field-Level HLC Merge Engine** shared between
/// server commits and formal property/fuzz state-machine tests.
///
/// Guarantees:
/// 1. **Idempotency:** Duplicate delivery of any `mutation.id` is a strict no-op.
/// 2. **Field-Level Causal Independence:** Concurrent offline edits to disjoint fields
///    (e.g. Technician toggles checklist while Dispatcher changes priority) merge with **zero lost edits**.
/// 3. **Deterministic Same-Field Resolution:** Concurrent edits to the *same* field resolve via
///    total HLC order (`HybridLogicalClock`) AND emit an explicit ``SyncConflict`` audit record.
public struct OptimisticRebaseEngine: Sendable {
    public struct RecordState: Codable, Sendable, Hashable {
        public var id: String
        public var version: Int
        public var fields: [String: String]
        public var fieldHLC: [String: String]

        public init(id: String, version: Int = 1, fields: [String: String] = [:], fieldHLC: [String: String] = [:]) {
            self.id = id
            self.version = version
            self.fields = fields
            self.fieldHLC = fieldHLC
        }
    }

    public private(set) var records: [String: RecordState]
    public private(set) var appliedMutationIDs: Set<String> = []
    public private(set) var clock: HybridLogicalClock
    public private(set) var sequence: Int = 0

    public init(nodeID: String = "server", initialRecords: [RecordState] = []) {
        self.clock = HybridLogicalClock(physicalMs: 1_700_000_000_000, logical: 0, nodeID: nodeID)
        var map: [String: RecordState] = [:]
        for r in initialRecords { map[r.id] = r }
        self.records = map
    }

    /// Applies `(mutationID, recordID, field, value, clientHLC)` idempotently with HLC causal merge.
    public mutating func applyFieldEdit(
        mutationID: String,
        recordID: String,
        field: String,
        value: String,
        clientHLC: HybridLogicalClock,
        nowMs: Int64
    ) -> SyncConflict? {
        guard appliedMutationIDs.insert(mutationID).inserted else {
            return nil  // Strict idempotency on duplicate retries.
        }
        _ = clock.receive(remote: clientHLC, nowMs: nowMs)
        var rec = records[recordID] ?? RecordState(id: recordID, version: 0)
        let incomingWire = clientHLC.wireString

        if let existingWire = rec.fieldHLC[field],
            let existingHLC = HybridLogicalClock.parse(existingWire),
            existingHLC > clientHLC
        {
            // Concurrent same-field conflict where server/other-peer HLC is causally greater.
            return SyncConflict(
                mutationID: mutationID,
                entityID: recordID,
                field: field,
                resolution: "server_hlc_won",
                reason: "Concurrent edit on \(field) with newer HLC \(existingWire) > \(incomingWire)"
            )
        }

        var conflict: SyncConflict?
        if let existingWire = rec.fieldHLC[field], existingWire != incomingWire, rec.fields[field] != value {
            // Same field overwritten by newer HLC — record auditable conflict note while accepting winner.
            conflict = SyncConflict(
                mutationID: mutationID,
                entityID: recordID,
                field: field,
                resolution: "client_hlc_won",
                reason: "Merged newer HLC \(incomingWire) over \(existingWire) on \(field)"
            )
        }
        rec.fields[field] = value
        rec.fieldHLC[field] = incomingWire
        rec.version += 1
        records[recordID] = rec
        sequence += 1
        return conflict
    }

    /// A single pending client field edit awaiting server confirmation.
    public struct PendingEdit: Sendable, Hashable {
        public let mutationID: String
        public let recordID: String
        public let field: String
        public let value: String
        public let hlc: HybridLogicalClock

        public init(
            mutationID: String,
            recordID: String,
            field: String,
            value: String,
            hlc: HybridLogicalClock
        ) {
            self.mutationID = mutationID
            self.recordID = recordID
            self.field = field
            self.value = value
            self.hlc = hlc
        }
    }

    /// Replays a list of pending client edits on top of a server baseline snapshot (pure optimistic rebase).
    public static func rebaseClientView(
        baseline: [String: RecordState],
        pending: [PendingEdit]
    ) -> [String: RecordState] {
        var engine = OptimisticRebaseEngine(nodeID: "client-rebase", initialRecords: Array(baseline.values))
        for item in pending {
            _ = engine.applyFieldEdit(
                mutationID: item.mutationID,
                recordID: item.recordID,
                field: item.field,
                value: item.value,
                clientHLC: item.hlc,
                nowMs: item.hlc.physicalMs
            )
        }
        return engine.records
    }
}
