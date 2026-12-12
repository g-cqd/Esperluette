---
title: "Permissions, Offline Sync & Binary Streams"
summary: "Compile-time Authorized<Cap> permissions, offline-first HLC merging (OptimisticRebaseEngine), and fast BinaryWireFrame WebSockets."
order: 9
category: "Ampersand"
---
You do not need any of the tools on this page to build a simple dashboard or form. Reach for them when your app hits one of three harder problems: **access control that cannot be forgotten**, **users editing data offline**, or **thousands of live updates per second over WebSockets**.

## Compile-Time Permissions (`Authorized<Cap>`)

Most web backends rely on memory: "remember to call `checkRole()` at the top of every POST route." If one route forgets that check, anyone can call it.

Ampersand turns that check into a Swift type requirement:

1. Declare a `Capability` marker type.
2. Require `auth: Authorized<MyCapability>` on every privileged store/actor method.
3. Because `Authorized<Cap>.init` is `fileprivate` inside `Ampersand`, **the only way to get one** is by calling `CapabilityAuthority.authorize(...)`.

```swift
enum ManageTasksCapability: Capability {
    static var capabilityName: String { "tasks.manage" }
}

// Impossible to call without passing through CapabilityAuthority.authorize:
func createTask(title: String, auth: Authorized<ManageTasksCapability>) -> BoardSnapshotResponse {
    ...
}

// Inside your HTTP route:
guard let auth = CapabilityAuthority.authorize(
    tenantID: workspaceID,
    subjectID: userID,
    role: role,
    as: ManageTasksCapability.self,
    verifying: { _, _, r in r == "editor" || r == "admin" }
) else {
    return AmpersandHTTP.error(.forbidden, "Missing tasks.manage permission")
}
let snapshot = await store.createTask(title: payload.title, auth: auth)
```

If someone adds a new route and forgets the permission check, the server will not compile.

## Signed `HttpOnly` Sessions & Origin CSRF Checks (`AmpersandSession`)

Pair `Authorized<Cap>` with stateless, zero-`Foundation` HMAC-SHA256 cookies via `AmpersandSession` (backed by `AemiDigest` + constant-time `CAemiKernels/aemi_ct_memeq`):

```swift
let session = AmpersandSession(cookieName: "app_sid", secret: secretBytes, sameSite: .lax, secure: true)

// Issue a hardened HttpOnly cookie:
let token = try session.sign(UserClaims(id: user.id, role: user.role))
var response = AmpersandHTTP.json(user)
_ = response.head.headerFields.append(session.setCookieHeader(for: token), for: .setCookie)

// Extract & verify in constant time on every request:
let claims = session.extract(from: request, as: UserClaims.self)

// Guard browser WebSocket upgrades with Origin allowlisting + real onOpen/onClose presence hooks:
Route.webSocket(
    "/ws/room",
    hub: hub,
    topic: "room",
    isOriginAllowed: { AmpersandSession.isAllowedOrigin($0, allowedHosts: ["app.example.com"]) },
    onOpen: { await presence.joined(); return [.sendText(snapshotJSON)] },
    onClose: { await presence.left() },
    handle: { _ in [] }
)
```

## Offline Edits Without Lost Data (`HybridLogicalClock` + `OptimisticRebaseEngine`)

Why does comparing `Date.now()` fail when two people edit the same record offline? Because device clocks drift — a laptop whose clock is 30 seconds ahead would silently overwrite newer edits made on another device.

Ampersand solves this with two small, deterministic structs:

1. **`HybridLogicalClock`** combines `(physicalMs, logical, nodeID)` into a sortable wire string (`"<16-hex-ms>:<8-hex-logical>:<nodeID>"`). Calling `tick(nowMs:)` and `receive(remote:nowMs:)` guarantees causal ordering even if a clock jumps backward, matching `SyncWorkerRuntime` (`es-sync-worker.js`) bit-for-bit.
2. **`OptimisticRebaseEngine`** applies field edits with three guarantees:
   - **Idempotent retries:** sending the same `mutationID` twice after a flaky connection is a no-op.
   - **Disjoint edits never clobber each other:** if Person A changes `status` offline while Person B changes `priority` on the same record, both edits survive.
   - **Explicit conflicts:** if both edit the *same* field, total HLC order picks a deterministic winner **and** returns a `SyncConflict` audit record instead of silently dropping data.

```swift
var engine = OptimisticRebaseEngine(nodeID: "server")
var clockA = HybridLogicalClock(physicalMs: 1_700_000_100_000, nodeID: "tablet-a")
var clockB = HybridLogicalClock(physicalMs: 1_700_000_100_000, nodeID: "desk-b")

let c1 = engine.applyFieldEdit(
    mutationID: "mut-1",
    recordID: "WO-42",
    field: "status",
    value: "IN_PROGRESS",
    clientHLC: clockA.tick(nowMs: 1_700_000_100_005),
    nowMs: 1_700_000_100_010
)
let c2 = engine.applyFieldEdit(
    mutationID: "mut-2",
    recordID: "WO-42",
    field: "priority",
    value: "HIGH",
    clientHLC: clockB.tick(nowMs: 1_700_000_100_006),
    nowMs: 1_700_000_100_011
)
// Both fields are preserved; c1 == nil && c2 == nil.
```

On the browser side, `SyncWorkerRuntime.source` (`es-sync-worker.js`, `3.4 KB` gzipped) runs this queue inside a Web Worker backed by IndexedDB and Server-Sent Events (SSE) so offline clicks survive page reloads and never block scrolling.

## Fast Binary WebSockets (`BinaryWireFrame`)

JSON is great for forms and REST endpoints, but parsing thousands of JSON messages per second on a live telemetry or market-data feed creates garbage-collection pauses in the browser.

`BinaryWireFrame` packs fixed little-endian numbers into RFC 6455 binary WebSocket frames (`opcode 0x02`) that a Web Worker reads straight out of a `DataView` with zero per-tick object allocations:

| Byte Offset | Type | Field |
| --- | --- | --- |
| `0` | `UInt8` | `kind`: `1 = l2Snapshot`, `2 = tradeTick`, `3 = microAnalytics`, `4 = bookDelta` |
| `1` | `UInt8` | `flags` (for example side: `0 = bid/buy`, `1 = ask/sell`) |
| `2..3` | `UInt16` | `itemCount` |
| `4..7` | `UInt32` | `sequence` (monotonic counter for dropped-frame detection) |
| `8..15` | `Int64` | `timestampMs` (Unix epoch milliseconds) |
| `16...` | Payload | Little-endian `Int32`, `UInt32`, `Int64`, and `Float64` fields |

```swift
var frame = BinaryWireFrame.Builder(
    kind: .tradeTick,
    flags: 0,
    itemCount: 1,
    sequence: nextSequence,
    timestampMs: nowMs,
    capacity: 40
)
frame.appendInt64(priceTicks)
frame.appendInt64(sizeLots)
frame.appendInt64(tradeID)

if let header = BinaryWireFrame.readHeader(frame.bytes) {
    print(header.kind, header.sequence, header.timestampMs)
}
```

In a browser worker, read the exact same layout with `DataView`:

```javascript
ws.binaryType = "arraybuffer";
ws.onmessage = (ev) => {
  const view = new DataView(ev.data);
  if (view.byteLength < 16) return;
  const kind = view.getUint8(0);
  const seq = view.getUint32(4, true);
  if (kind === 2 && view.byteLength >= 40) {
    const price = Number(view.getBigInt64(16, true)) / 100;
    const qty = Number(view.getBigInt64(24, true)) / 1000;
  }
};
```
