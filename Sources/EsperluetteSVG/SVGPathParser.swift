internal import Foundation

/// Single-pass UTF-8 SVG 1.1 / SVG 2 path `d` attribute parser producing canonical absolute segments.
///
/// Supports implicit command repetition (`M` → `L`, `m` → `l`), compact numbers (`.5.5`, `-1-2`,
/// `1e-3`, `1.e2`), and compact arc flags (`a1 1 0 0110 10`). Invalid suffixes stop cleanly
/// (matching browser error recovery) and preserve the valid prefix.
public enum SVGPathParser {
    public struct ParsedPath: Sendable {
        public let segments: [SVGCanonSegment]
        public let rawCommandCount: Int
        public let rawPointCount: Int
    }

    public static func parse(_ d: String) -> ParsedPath {
        var scanner = Scanner(Array(d.utf8))
        return scanner.parseAll()
    }

    private struct Scanner {
        let bytes: [UInt8]
        var index: Int = 0
        var current = SVGVec2.zero
        var subpathStart = SVGVec2.zero
        var lastCubicControl: SVGVec2?
        var lastQuadControl: SVGVec2?
        var segments: [SVGCanonSegment] = []
        var rawCommands: Int = 0
        var rawPoints: Int = 0

        init(_ bytes: [UInt8]) {
            self.bytes = bytes
            self.segments.reserveCapacity(max(8, bytes.count / 12))
        }

        mutating func parseAll() -> ParsedPath {
            var activeCmd: UInt8 = 0
            while true {
                skipSeparators(allowComma: false)
                guard index < bytes.count else { break }
                let b = bytes[index]
                if isCommandLetter(b) {
                    activeCmd = b
                    index += 1
                    if b == UInt8(ascii: "Z") || b == UInt8(ascii: "z") {
                        commit(.closePath, end: subpathStart, pts: 0)
                        activeCmd = 0
                        continue
                    }
                    if !readCommandArgs(activeCmd) { break }
                    if activeCmd == UInt8(ascii: "M") { activeCmd = UInt8(ascii: "L") }
                    if activeCmd == UInt8(ascii: "m") { activeCmd = UInt8(ascii: "l") }
                } else if activeCmd != 0 {
                    if !readCommandArgs(activeCmd) { break }
                } else {
                    break
                }
            }
            return ParsedPath(segments: segments, rawCommandCount: rawCommands, rawPointCount: rawPoints)
        }

        private mutating func readCommandArgs(_ cmd: UInt8) -> Bool {
            let rel = cmd >= UInt8(ascii: "a")
            let upper = rel ? cmd - 32 : cmd
            switch upper {
                case UInt8(ascii: "M"):
                    guard let end = readPoint(rel: rel) else { return false }
                    subpathStart = end
                    commit(.moveTo(end), end: end, pts: 1)
                    return true
                case UInt8(ascii: "L"):
                    guard let end = readPoint(rel: rel) else { return false }
                    commit(.lineTo(end), end: end, pts: 1)
                    return true
                case UInt8(ascii: "H"):
                    guard let x = readNumber() else { return false }
                    let end = SVGVec2(x: rel ? current.x + x : x, y: current.y)
                    commit(.lineTo(end), end: end, pts: 1)
                    return true
                case UInt8(ascii: "V"):
                    guard let y = readNumber() else { return false }
                    let end = SVGVec2(x: current.x, y: rel ? current.y + y : y)
                    commit(.lineTo(end), end: end, pts: 1)
                    return true
                case UInt8(ascii: "C"), UInt8(ascii: "S"):
                    return readCubicCommand(smooth: upper == UInt8(ascii: "S"), rel: rel)
                case UInt8(ascii: "Q"), UInt8(ascii: "T"):
                    return readQuadCommand(smooth: upper == UInt8(ascii: "T"), rel: rel)
                case UInt8(ascii: "A"):
                    return readArc(rel: rel)
                default:
                    return false
            }
        }

        private mutating func readControlOrReflect(smooth: Bool, prev: SVGVec2?, rel: Bool) -> SVGVec2? {
            smooth ? reflect(prev) : readPoint(rel: rel)
        }

        private mutating func readCubicCommand(smooth: Bool, rel: Bool) -> Bool {
            guard let c1 = readControlOrReflect(smooth: smooth, prev: lastCubicControl, rel: rel),
                let c2 = readPoint(rel: rel),
                let end = readPoint(rel: rel)
            else { return false }
            commit(.cubicTo(.init(c1: c1, c2: c2, end: end)), end: end, pts: smooth ? 2 : 3, cubic: c2)
            return true
        }

        private mutating func readQuadCommand(smooth: Bool, rel: Bool) -> Bool {
            guard let c1 = readControlOrReflect(smooth: smooth, prev: lastQuadControl, rel: rel),
                let end = readPoint(rel: rel)
            else { return false }
            commit(.quadTo(.init(c1: c1, end: end)), end: end, pts: smooth ? 1 : 2, quad: c1)
            return true
        }

        private mutating func readArc(rel: Bool) -> Bool {
            guard let rx = readNumber(), let ry = readNumber(),
                let rot = readNumber(),
                let large = readFlag(), let sweep = readFlag(),
                let end = readPoint(rel: rel)
            else { return false }
            let arc = SVGCanonSegment.Arc(
                rx: abs(rx),
                ry: abs(ry),
                rotation: rot,
                largeArc: large,
                sweep: sweep,
                end: end
            )
            commit(.arcTo(arc), end: end, pts: 1)
            return true
        }

        private mutating func commit(
            _ seg: SVGCanonSegment,
            end: SVGVec2,
            pts: Int,
            cubic: SVGVec2? = nil,
            quad: SVGVec2? = nil
        ) {
            rawCommands += 1
            rawPoints += pts
            segments.append(seg)
            current = end
            lastCubicControl = cubic
            lastQuadControl = quad
        }

        private func reflect(_ prev: SVGVec2?) -> SVGVec2 {
            guard let prev else { return current }
            return SVGVec2(x: 2 * current.x - prev.x, y: 2 * current.y - prev.y)
        }

        private mutating func readPoint(rel: Bool) -> SVGVec2? {
            guard let x = readNumber(), let y = readNumber() else { return nil }
            return rel ? SVGVec2(x: current.x + x, y: current.y + y) : SVGVec2(x: x, y: y)
        }

        private mutating func readFlag() -> Bool? {
            skipSeparators(allowComma: true)
            guard index < bytes.count else { return nil }
            let b = bytes[index]
            if b == UInt8(ascii: "0") || b == UInt8(ascii: "1") {
                index += 1
                return b == UInt8(ascii: "1")
            }
            return nil
        }

        private mutating func consumeDigits() -> Bool {
            var found = false
            while index < bytes.count, bytes[index] >= UInt8(ascii: "0"), bytes[index] <= UInt8(ascii: "9") {
                found = true
                index += 1
            }
            return found
        }

        private mutating func consumeSign() {
            if index < bytes.count, bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-") {
                index += 1
            }
        }

        private mutating func readNumber() -> Double? {
            skipSeparators(allowComma: true)
            let start = index
            guard index < bytes.count else { return nil }
            consumeSign()
            var hasDigits = consumeDigits()
            if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
                index += 1
                if consumeDigits() { hasDigits = true }
            }
            guard hasDigits else {
                index = start
                return nil
            }
            if index < bytes.count, bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E") {
                let expSave = index
                index += 1
                consumeSign()
                if !consumeDigits() { index = expSave }
            }
            let slice = String(decoding: bytes[start ..< index], as: UTF8.self)
            guard let val = Double(slice), val.isFinite else { return nil }
            return val
        }

        private mutating func skipSeparators(allowComma: Bool) {
            var seenComma = false
            while index < bytes.count {
                let b = bytes[index]
                if b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D {
                    index += 1
                } else if allowComma && !seenComma && b == UInt8(ascii: ",") {
                    seenComma = true
                    index += 1
                } else {
                    break
                }
            }
        }

        private func isCommandLetter(_ b: UInt8) -> Bool {
            let u = b >= UInt8(ascii: "a") ? b - 32 : b
            switch u {
                case UInt8(ascii: "M"), UInt8(ascii: "L"), UInt8(ascii: "H"), UInt8(ascii: "V"),
                    UInt8(ascii: "C"), UInt8(ascii: "S"), UInt8(ascii: "Q"), UInt8(ascii: "T"),
                    UInt8(ascii: "A"), UInt8(ascii: "Z"):
                    return true
                default:
                    return false
            }
        }
    }
}
