---
title: "Capabilities, Offline Sync & Binary Streams"
summary: "Unforgeable Authorized<Cap> RBAC, Hybrid Logical Clocks, OptimisticRebaseEngine, SyncWorkerRuntime, and zero-GC BinaryWireFrame WebSockets."
order: 9
category: "Ampersand"
---
Interactive applications eventually run into three hard systems problems: **authorization bugs** (forgetting a permission check on one endpoint), **offline/concurrent edits** (two people editing the same record while one loses Wi-Fi), and **high-frequency data streams** (thousands of ticks per second overwhelming `JSON.parse`).

Ampersand ships focused, zero-dependency Swift building blocks for all three.

## Unforgeable Object-Capability RBAC (`Authorized<Cap>`)

A common security failure in backend code is relying on convention ("remember to call `checkRole()` at the top of every handler"). If a single route forgets that check, privilege escalation ships silently.

Ampersand applies the **object-capability pattern** directly in Swift's type system:

1. Define a marker type conforming to `Capability`.
2. Require `auth: Authorized<MyCapability>` as a parameter on every privileged actor/store method.
3. `Authorized<Cap>.init` is `fileprivate` inside `Ampersand`, so **the only way to construct one** is through `CapabilityAuthority.authorize(...)`.

```swift
enum SubmitOrderCapability: Capability {
    static var capabilityName: String { "trading.order.submit" }
}

// Privileged domain method: impossible to call without passing the authorization gate.
func submitOrder(
    _ order: OrderRequest,
    auth: Authorized<SubmitOrderCapability>
) -> OrderResult {
    // auth.tenantID, auth.subjectID, and auth.role are already verified.
    ...
}

// HTTP route handler:
guard let auth = CapabilityAuthority.authorize(
    tenantID: accountID,
    subjectID: userID,
    role: role,
    as: SubmitOrderCapability.self,
    verifying: { _, _, r in r == "trader" || r == "admin" }
) else {
    return AmpersandHTTP.error(.forbidden, "Missing trading.order.submit capability")
}
let result = await exchange.submitOrder(order, auth: auth)
```

If a developer adds a new endpoint and forgets to call `CapabilityAuthority.authorize`, the project does not merely fail a test — it **fails to compile**.

## Offline-First Sync: Hybrid Logical Clocks & Optimistic Rebase

Why can't distributed apps simply compare `Date.now()` timestamps when merging offline edits? Because device clocks drift — a laptop whose clock is 30 seconds fast would silently overwrite newer server edits for half a minute.

### 1. `HybridLogicalClock`

Ampersand implements the Kulkarni et al. (2014) **Hybrid Logical Clock (HLC)** combining three fields: `(physicalMs, logical, nodeID)`.

- `tick(nowMs:)` advances wall time when `nowMs` moves forward, or increments `logical` when multiple events occur within the same millisecond (or when a clock jumps backward).
- `receive(remote:nowMs:)` merges a peer's clock while guaranteeing strict causal monotonicity (`remote < result`).
- `wireString` formats the clock as `"<16-hex-ms>:<8-hex-logical>:<nodeID>"`, which sorts **identically** by plain ASCII byte order and by Swift's `Comparable`, matching `SyncWorkerRuntime` (`es-sync-worker.js`) bit-for-bit.

### 2. `OptimisticRebaseEngine`

When a user clicks a button offline, the UI should update immediately (`< 2 ms`), store the pending `SyncMutation` durably in IndexedDB, and reconcile cleanly when connectivity returns:

- **Strict idempotency:** retrying the exact same `mutationID` after a dropped network packet is a guaranteed no-op.
- **Zero lost disjoint edits:** if Technician A updates `status` while Dispatcher B concurrently updates `priority` on the same record, both edits merge cleanly without overwriting each other.
- **Auditable same-field conflicts:** if two peers edit the *same* field concurrently, total HLC order resolves the winner deterministically **and** returns an explicit `SyncConflict` record (zero silent data loss).

```swift
var engine = OptimisticRebaseEngine(nodeID: "server")
var clientA = HybridLogicalClock(physicalMs: 1_700_000_100_000, nodeID: "tablet-a")
var clientB = HybridLogicalClock(physicalMs: 1_700_000_100_000, nodeID: "desk-b")

let c1 = engine.applyFieldEdit(
    mutationID: "mut-1",
    recordID: "WO-42",
    field: "status",
    value: "IN_PROGRESS",
    clientHLC: clientA.tick(nowMs: 1_700_000_100_005),
    nowMs: 1_700_000_100_010
)
let c2 = engine.applyFieldEdit(
    mutationID: "mut-2",
    recordID: "WO-42",
    field: "priority",
    value: "HIGH",
    clientHLC: clientB.tick(nowMs: 1_700_000_100_006),
    nowMs: 1_700_000_100_011
)
// Both fields survive; c1 == nil && c2 == nil.
```

`OptimisticRebaseEngine.rebaseClientView(baseline:pending:)` replays unconfirmed local `PendingEdit`s on top of a canonical server snapshot. On the browser side, `SyncWorkerRuntime.source` (`es-sync-worker.js`, ~3.4 KB gzipped) runs this loop inside a Dedicated Web Worker backed by IndexedDB + Server-Sent Events (SSE) deltas so the main UI thread never stalls.

## Zero-GC Binary WebSockets (`BinaryWireFrame`)

JSON is great for configuration and form submissions, but decoding thousands of JSON objects per second on a live market feed or telemetry stream triggers frequent JavaScript garbage-collection pauses and dropped frames.

`BinaryWireFrame` encodes fixed-layout little-endian binary messages for RFC 6455 WebSocket binary frames (`opcode 0x02`) that a Web Worker reads directly through a `DataView` with zero per-tick object allocations:

| Byte Offset | Type | Field |
| --- | --- | --- |
| `0` | `UInt8` | `kind`: `1 = l2Snapshot`, `2 = tradeTick`, `3 = microAnalytics`, `4 = bookDelta` |
| `1` | `UInt8` | `flags` (for example side: `0 = bid/buy`, `1 = ask/sell`) |
| `2..3` | `UInt16` | `itemCount` |
| `4..7` | `UInt32` | `sequence` (monotonic counter for client gap detection) |
| `8..15` | `Int64` | `timestampMs` (Unix epoch milliseconds) |
| `16...` | Payload | Little-endian `Int32`, `UInt32`, `Int64`, and `Float64` fields |

### Encoding in Swift

```swift
var frame = BinaryWireFrame.Builder(
    kind: .tradeTick,
    flags: 0, // buy
    itemCount: 1,
    sequence: nextSequence,
    timestampMs: nowMs,
    capacity: 40
)
frame.appendInt64(priceTicks)  // exact fixed-point Int64 (no floating-point penny drift)
frame.appendInt64(sizeLots)
frame.appendInt64(tradeID)

// Send `frame.bytes` over an AemiHTTP WebSocket binary frame, or inspect on receipt:
if let header = BinaryWireFrame.readHeader(frame.bytes) {
    print(header.kind, header.sequence, header.timestampMs)
}
```

### Decoding in a Browser Worker (`DataView`)

```javascript
ws.binaryType = "arraybuffer";
ws.onmessage = (ev) => {
  const view = new DataView(ev.data);
  if (view.byteLength < 16) return;
  const kind = view.getUint8(0);
  const side = view.getUint8(1);
  const seq = view.getUint32(4, true);
  if (lastSeq > 0 && seq > lastSeq + 1) seqGaps += seq - lastSeq - 1;
  lastSeq = seq;
  if (kind === 2 && view.byteLength >= 40) {
    const price = Number(view.getBigInt64(16, true)) / 100;
    const qty = Number(view.getBigInt64(24, true)) / 1000;
    // Render directly into OffscreenCanvas on requestAnimationFrame.
  }
};
```

Combined with `createTrustedWorker` and `observeCanvasResize`, this keeps main-thread frame times smooth even during multi-thousand-tick bursts.
