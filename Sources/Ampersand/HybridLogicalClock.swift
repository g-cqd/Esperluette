/// Kulkarni et al. (OPODIS 2014) **Hybrid Logical Clock (HLC)** providing total causal ordering
/// across offline clients and authoritative servers with bounded physical clock drift.
///
/// Wire encoding `"<16-hex-ms>:<8-hex-logical>:<nodeID>"` sorts identically by ASCII byte order
/// and structural comparison, matching `es-sync-worker.js` bit-for-bit.
public struct HybridLogicalClock: Sendable, Hashable, Comparable, Codable {
    public var physicalMs: Int64
    public var logical: UInt32
    public var nodeID: String

    public init(physicalMs: Int64, logical: UInt32 = 0, nodeID: String) {
        self.physicalMs = physicalMs
        self.logical = logical
        self.nodeID = nodeID
    }

    /// Advances the local HLC on a local mutation event (`nowMs`: wall clock milliseconds).
    public mutating func tick(nowMs: Int64) -> Self {
        if nowMs > physicalMs {
            physicalMs = nowMs
            logical = 0
        } else {
            logical &+= 1
        }
        return self
    }

    /// Merges a received remote HLC into the local clock, preserving causal monotonicity (`remote < result`).
    public mutating func receive(remote: Self, nowMs: Int64) -> Self {
        let maxPhysical = max(physicalMs, max(remote.physicalMs, nowMs))
        if maxPhysical == physicalMs && maxPhysical == remote.physicalMs {
            logical = max(logical, remote.logical) &+ 1
        } else if maxPhysical == physicalMs {
            logical &+= 1
        } else if maxPhysical == remote.physicalMs {
            logical = remote.logical &+ 1
        } else {
            logical = 0
        }
        physicalMs = maxPhysical
        return self
    }

    /// Canonical lexicographically sortable wire token (`"<16-hex-ms>:<8-hex-logical>:<nodeID>"`).
    public var wireString: String {
        let pHex = Self.hexPadded(UInt64(bitPattern: max(0, physicalMs)), width: 16)
        let lHex = Self.hexPadded(UInt64(logical), width: 8)
        return "\(pHex):\(lHex):\(nodeID)"
    }

    /// Parses a wire string produced by ``wireString`` or `es-sync-worker.js`.
    public static func parse(_ raw: String) -> Self? {
        let parts = raw.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3,
            let phys = UInt64(parts[0], radix: 16),
            let log = UInt32(parts[1], radix: 16)
        else {
            return nil
        }
        return Self(physicalMs: Int64(bitPattern: phys), logical: log, nodeID: String(parts[2]))
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.physicalMs != rhs.physicalMs { return lhs.physicalMs < rhs.physicalMs }
        if lhs.logical != rhs.logical { return lhs.logical < rhs.logical }
        return lhs.nodeID < rhs.nodeID
    }

    private static func hexPadded(_ value: UInt64, width: Int) -> String {
        let raw = String(value, radix: 16, uppercase: false)
        if raw.count >= width { return raw }
        return String(repeating: "0", count: width - raw.count) + raw
    }
}
