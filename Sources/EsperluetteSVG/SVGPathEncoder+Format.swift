internal import Foundation

extension SVGPathEncoder {
    /// Formats a number in shortest valid SVG syntax (drops leading zero, trailing zeros, uses `1e3` when shorter).
    public static func minifyNumber(_ value: Double, digits: Int?) -> String {
        guard value.isFinite else { return "0" }
        let rounded = digits.map { SVGGeometry.roundSymmetric(value, digits: $0) } ?? value
        if rounded == 0 { return "0" }
        let negative = rounded < 0
        let absVal = abs(rounded)

        var body = digits.map { formatFixed(absVal, digits: $0) } ?? formatShortest(absVal)
        if body.hasPrefix("0.") {
            body.removeFirst()
        }
        if let expForm = compactExponent(absVal, digits: digits), expForm.utf8.count < body.utf8.count {
            body = expForm
        }
        if body == "0" { return "0" }
        return negative ? "-\(body)" : body
    }

    static func join(prev: Form?, next: Form) -> String {
        let implicit: Bool =
            if let p = prev, !next.values.isEmpty,
                next.letter != UInt8(ascii: "M"), next.letter != UInt8(ascii: "m")
            {
                p.letter == next.letter
                    || (p.letter == UInt8(ascii: "M") && next.letter == UInt8(ascii: "L"))
                    || (p.letter == UInt8(ascii: "m") && next.letter == UInt8(ascii: "l"))
            } else {
                false
            }
        var out = implicit ? "" : String(UnicodeScalar(next.letter))
        var last = implicit ? (prev?.values.last ?? "") : ""
        var lastIsFlag = false

        for (i, v) in next.values.enumerated() {
            let isFlag = next.isArc && (i == 3 || i == 4)
            if !last.isEmpty {
                let firstByte = v.utf8.first ?? 0
                let startsMinus = firstByte == UInt8(ascii: "-")
                let startsDotAfterDecimal = firstByte == UInt8(ascii: ".") && last.contains(".") && !last.contains("e")
                if !lastIsFlag && !startsMinus && !startsDotAfterDecimal { out.append(" ") }
            }
            out.append(v)
            last = v
            lastIsFlag = isFlag
        }
        return out
    }

    private static func formatFixed(_ absVal: Double, digits: Int) -> String {
        if digits <= 0 { return String(Int64(absVal.rounded())) }
        let clamped = min(digits, 10)
        var scale: Int64 = 1
        for _ in 0 ..< clamped { scale *= 10 }
        let scaledDouble = (absVal * Double(scale)).rounded()
        guard scaledDouble < Double(Int64.max / 2) else { return String(absVal) }
        let scaled = Int64(scaledDouble)
        if scaled == 0 { return "0" }
        let intPart = scaled / scale
        var fracPart = scaled % scale
        if fracPart == 0 { return String(intPart) }

        var fracDigits = clamped
        while fracDigits > 0 && fracPart % 10 == 0 {
            fracPart /= 10
            fracDigits -= 1
        }
        let fracStr = String(fracPart)
        let pad = fracDigits - fracStr.count
        let leadingZeros = pad > 0 ? String(repeating: "0", count: pad) : ""
        return "\(intPart).\(leadingZeros)\(fracStr)"
    }

    private static func formatShortest(_ absVal: Double) -> String {
        if absVal == floor(absVal), absVal < 1e15 { return String(Int64(absVal)) }
        return formatFixed(absVal, digits: 6)
    }

    private static func compactExponent(_ absVal: Double, digits: Int?) -> String? {
        guard absVal > 0 else { return nil }
        if absVal >= 1000.0 && absVal == floor(absVal) && absVal < 1e15 {
            var intVal = Int64(absVal)
            var zeros = 0
            while intVal % 10 == 0 && intVal != 0 {
                intVal /= 10
                zeros += 1
            }
            if zeros >= 3 { return "\(intVal)e\(zeros)" }
        }
        if let d = digits, d >= 4, absVal < 1e-3 {
            let scaled = Int64((absVal * pow(10.0, Double(d))).rounded())
            if scaled > 0 && scaled < 100 { return "\(scaled)e-\(d)" }
        }
        return nil
    }
}
