internal import Foundation

/// SIMD-accelerated polyline simplification:
/// 1. Bounded monotone Douglas–Peucker (`SVGD.js` semantics: preserves spikes & reversals,
///    guarantees every original vertex stays within `tolerance` of the kept chord).
/// 2. `O(n log n)` indexed min-heap Visvalingam–Whyte effective-area simplification.
public enum SVGPolylineSimplifier {
    /// Simplifies every maximal run of consecutive `.lineTo` segments (never crossing `M`, `Z`, curves, or arcs).
    public static func simplifyLineRuns(
        _ segments: [SVGCanonSegment],
        tolerance: Double,
        exactDP: Bool = true,
        backend: SVGKernelBackend = .simd
    ) -> [SVGCanonSegment] {
        guard segments.count >= 2 else { return segments }
        var out: [SVGCanonSegment] = []
        out.reserveCapacity(segments.count)
        var cur = SVGVec2.zero
        var subStart = SVGVec2.zero
        var i = 0

        while i < segments.count {
            guard case .lineTo = segments[i], i + 1 < segments.count, case .lineTo = segments[i + 1] else {
                let s = segments[i]
                out.append(s)
                if case .closePath = s {
                    cur = subStart
                } else if let end = s.endPoint {
                    cur = end
                    if case .moveTo = s { subStart = end }
                }
                i += 1
                continue
            }

            var end = i
            while end + 1 < segments.count, case .lineTo = segments[end + 1] {
                end += 1
            }

            let count = end - i + 2
            var xs: [Double] = []
            var ys: [Double] = []
            xs.reserveCapacity(count)
            ys.reserveCapacity(count)
            xs.append(cur.x)
            ys.append(cur.y)
            for k in i ... end {
                if case .lineTo(let pt) = segments[k] {
                    xs.append(pt.x)
                    ys.append(pt.y)
                }
            }

            let kept =
                exactDP
                ? SVGPathCombinatorics.keptIndicesExactDP(xs: xs, ys: ys, tolerance: tolerance, backend: backend)
                : keptIndicesBoundedDP(xs: xs, ys: ys, tolerance: tolerance, backend: backend)
            for idx in kept where idx > 0 {
                out.append(segments[i + idx - 1])
            }
            cur = SVGVec2(x: xs[count - 1], y: ys[count - 1])
            i = end + 1
        }
        return out
    }

    /// Iterative stack-based bounded monotone Douglas–Peucker backed by NEON/AVX2/Accelerate/Scalar kernels.
    public static func keptIndicesBoundedDP(
        xs: [Double],
        ys: [Double],
        tolerance: Double,
        backend: SVGKernelBackend = .simd
    ) -> [Int] {
        let n = min(xs.count, ys.count)
        guard n > 2 else { return Array(0 ..< n) }

        var keep = Array(repeating: false, count: n)
        keep[0] = true
        keep[n - 1] = true

        var stack: [(Int, Int)] = [(0, n - 1)]
        let tol2 = tolerance * tolerance

        while let (a, b) = stack.popLast() {
            if b - a < 2 { continue }
            let dev = SVGKernelDispatch.polylineMaxDeviation(
                xs: xs,
                ys: ys,
                range: (a + 1) ..< b,
                chordStart: SVGVec2(x: xs[a], y: ys[a]),
                chordEnd: SVGVec2(x: xs[b], y: ys[b]),
                tolerance: tolerance,
                backend: backend
            )
            if dev.maxDistanceSquared <= tol2 && dev.firstTurnIndex == nil {
                continue
            }
            let splitAt = dev.maxDistanceSquared > tol2 ? dev.splitIndex : (dev.firstTurnIndex ?? dev.splitIndex)
            let clamped = max(a + 1, min(b - 1, splitAt))
            keep[clamped] = true
            stack.append((clamped, b))
            stack.append((a, clamped))
        }

        var result: [Int] = []
        result.reserveCapacity(n)
        for idx in 0 ..< n where keep[idx] {
            result.append(idx)
        }
        return result
    }

    /// `O(n log n)` Visvalingam–Whyte effective-area simplification using a doubly-linked index list + binary min-heap.
    public static func simplifyVisvalingamWhyte(
        points: [SVGVec2],
        minTriangleArea: Double
    ) -> [SVGVec2] {
        let n = points.count
        guard n > 2, minTriangleArea > 0 else { return points }

        var prev = Array(0 ..< n).map { $0 - 1 }
        var next = Array(0 ..< n).map { $0 + 1 }
        next[n - 1] = -1
        var removed = Array(repeating: false, count: n)
        var effectiveArea = Array(repeating: Double.infinity, count: n)

        var heap = MinHeap()
        for i in 1 ..< (n - 1) {
            let area = triangleArea(points[i - 1], points[i], points[i + 1])
            effectiveArea[i] = area
            heap.push(HeapNode(area: area, index: i))
        }

        var remaining = n
        var maxRemovedArea = 0.0
        while remaining > 2, let top = heap.pop() {
            let idx = top.index
            if removed[idx] || abs(top.area - effectiveArea[idx]) > 1e-15 { continue }
            let area = max(top.area, maxRemovedArea)
            if area >= minTriangleArea { break }
            maxRemovedArea = area
            removed[idx] = true
            remaining -= 1

            let l = prev[idx]
            let r = next[idx]
            if l >= 0 { next[l] = r }
            if r >= 0 { prev[r] = l }

            for neighbor in [l, r] where neighbor > 0 && neighbor < n - 1 {
                let nl = prev[neighbor]
                let nr = next[neighbor]
                guard nl >= 0, nr >= 0 else { continue }
                let a = max(maxRemovedArea, triangleArea(points[nl], points[neighbor], points[nr]))
                effectiveArea[neighbor] = a
                heap.push(HeapNode(area: a, index: neighbor))
            }
        }

        var out: [SVGVec2] = []
        out.reserveCapacity(remaining)
        for i in 0 ..< n where !removed[i] {
            out.append(points[i])
        }
        return out
    }

    private static func triangleArea(_ a: SVGVec2, _ b: SVGVec2, _ c: SVGVec2) -> Double {
        0.5 * abs((b - a).cross(c - a))
    }

    private struct HeapNode {
        let area: Double
        let index: Int
    }

    private struct MinHeap {
        private var storage: [HeapNode] = []

        mutating func push(_ node: HeapNode) {
            storage.append(node)
            var i = storage.count - 1
            while i > 0 {
                let parent = (i - 1) >> 1
                if storage[parent].area <= storage[i].area { break }
                storage.swapAt(parent, i)
                i = parent
            }
        }

        mutating func pop() -> HeapNode? {
            guard !storage.isEmpty else { return nil }
            let first = storage[0]
            let last = storage.removeLast()
            if !storage.isEmpty {
                storage[0] = last
                siftDown(0)
            }
            return first
        }

        private mutating func siftDown(_ start: Int) {
            var i = start
            let count = storage.count
            while true {
                let left = (i << 1) + 1
                let right = left + 1
                var smallest = i
                if left < count && storage[left].area < storage[smallest].area { smallest = left }
                if right < count && storage[right].area < storage[smallest].area { smallest = right }
                if smallest == i { break }
                storage.swapAt(i, smallest)
                i = smallest
            }
        }
    }
}
