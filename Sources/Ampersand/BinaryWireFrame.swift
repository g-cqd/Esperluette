/// Zero-allocation little-endian binary wire frame builder & parser for high-frequency market data
/// and telemetry streams over `AemiHTTP` WebSockets (RFC 6455 opcode `0x02`, SBE/ITCH-inspired
/// fixed-layout frames decoded directly into JS `DataView` / `TypedArray` / `SharedArrayBuffer`
/// with zero `JSON.parse` object allocations per tick).
///
/// Frame header (16 bytes):
/// - `[0]`      `UInt8`  frame kind (`1 = L2Snapshot`, `2 = TradeTick`, `3 = MicroAnalytics`, `4 = BookDelta`)
/// - `[1]`      `UInt8`  flags / side (`0 = bid/buy`, `1 = ask/sell`)
/// - `[2..3]`   `UInt16` item count
/// - `[4..7]`   `UInt32` monotonic sequence number (for client gap detection)
/// - `[8..15]`  `Int64`  exchange timestamp (milliseconds since epoch)
public enum BinaryWireFrame {
    /// Wire discriminator stored in byte `0` of every 16-byte binary header.
    public enum Kind: UInt8, Sendable {
        /// Full Level-2 order book snapshot (bids and asks).
        case l2Snapshot = 1
        /// Individual executed trade tick.
        case tradeTick = 2
        /// Aggregated microstructure analytics (microprice, VWAP, OBI, VPIN).
        case microAnalytics = 3
        /// Incremental order book delta update.
        case bookDelta = 4
    }

    /// Decoded 16-byte binary wire frame header.
    public struct Header: Sendable, Hashable {
        /// Frame payload category.
        public let kind: Kind
        /// Bitflags or side discriminator (`0 = bid/buy`, `1 = ask/sell`).
        public let flags: UInt8
        /// Number of repeated payload items following the header.
        public let count: UInt16
        /// Monotonic per-stream sequence number used to detect dropped frames.
        public let sequence: UInt32
        /// Exchange or server timestamp in milliseconds since the Unix epoch.
        public let timestampMs: Int64
    }

    /// Fixed byte length of every wire frame header (`16` bytes).
    public static let headerSize = 16

    /// Little-endian binary frame encoder backed by a single pre-reserved `[UInt8]` buffer.
    public struct Builder: Sendable {
        /// Encoded frame bytes (16-byte header followed by appended payload fields).
        public private(set) var bytes: [UInt8]

        /// Begins a new binary wire frame by writing its 16-byte little-endian header.
        // swiftlint:disable:next function_parameter_count
        public init(
            kind: Kind,
            flags: UInt8 = 0,
            itemCount: UInt16 = 0,
            sequence: UInt32,
            timestampMs: Int64,
            capacity: Int = 64
        ) {
            var buf: [UInt8] = []
            buf.reserveCapacity(max(BinaryWireFrame.headerSize, capacity))
            buf.append(kind.rawValue)
            buf.append(flags)
            buf.append(UInt8(truncatingIfNeeded: itemCount))
            buf.append(UInt8(truncatingIfNeeded: itemCount >> 8))
            Self.appendUInt32(sequence, to: &buf)
            Self.appendInt64(timestampMs, to: &buf)
            self.bytes = buf
        }

        /// Appends a signed 32-bit integer in little-endian byte order.
        public mutating func appendInt32(_ value: Int32) {
            Self.appendUInt32(UInt32(bitPattern: value), to: &bytes)
        }

        /// Appends an unsigned 32-bit integer in little-endian byte order.
        public mutating func appendUInt32(_ value: UInt32) {
            Self.appendUInt32(value, to: &bytes)
        }

        /// Appends a signed 64-bit integer (for example, fixed-point ticks or lots) in little-endian order.
        public mutating func appendInt64(_ value: Int64) {
            Self.appendInt64(value, to: &bytes)
        }

        /// Appends an IEEE 754 `Double` (`Float64`) in little-endian byte order.
        public mutating func appendFloat64(_ value: Double) {
            Self.appendInt64(Int64(bitPattern: value.bitPattern), to: &bytes)
        }

        private static func appendUInt32(_ v: UInt32, to buf: inout [UInt8]) {
            buf.append(UInt8(truncatingIfNeeded: v))
            buf.append(UInt8(truncatingIfNeeded: v >> 8))
            buf.append(UInt8(truncatingIfNeeded: v >> 16))
            buf.append(UInt8(truncatingIfNeeded: v >> 24))
        }

        private static func appendInt64(_ v: Int64, to buf: inout [UInt8]) {
            let u = UInt64(bitPattern: v)
            for shift in stride(from: 0, to: 64, by: 8) {
                buf.append(UInt8(truncatingIfNeeded: u >> shift))
            }
        }
    }

    /// Reads the 16-byte header of a binary wire frame (returns `nil` if truncated or unknown kind).
    public static func readHeader(_ bytes: [UInt8]) -> Header? {
        guard bytes.count >= headerSize, let kind = Kind(rawValue: bytes[0]) else { return nil }
        let flags = bytes[1]
        let count = UInt16(bytes[2]) | (UInt16(bytes[3]) << 8)
        let seq =
            UInt32(bytes[4]) | (UInt32(bytes[5]) << 8) | (UInt32(bytes[6]) << 16)
            | (UInt32(bytes[7]) << 24)
        var ts: UInt64 = 0
        for i in 0 ..< 8 { ts |= UInt64(bytes[8 + i]) << (i * 8) }
        return Header(
            kind: kind,
            flags: flags,
            count: count,
            sequence: seq,
            timestampMs: Int64(bitPattern: ts)
        )
    }
}
