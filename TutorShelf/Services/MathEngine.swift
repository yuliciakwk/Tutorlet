import Foundation

// Works out the answers the app owns in engine v2: arithmetic, number lines,
// ten-frames and bar models. Claude never sends these, so a pack can't
// contain a wrong arithmetic answer.
nonisolated enum MathEngine {

    // The answer for the answer key, or nil when an item has none (writing, tips).
    static func answer(for item: ContentItem) -> String? {
        switch item {
        case .arithmetic(let x): return solve(x)
        case .numberLine(let x): return solve(x)
        case .tenFrame(let x): return format(x.count)
        case .barModel(let x): return solve(x)
        case .short(let x): return x.answer
        case .choice(let x): return x.correctOption
        case .fill(let x): return x.answer
        case .word(let x): return x.answer
        case .written, .tip: return nil
        }
    }

    // Every answer in a part, in order. M4 turns this into the answer key.
    static func answers(for part: PartContent) -> [String] {
        part.sections.flatMap(\.items).compactMap(answer(for:))
    }

    // MARK: - Arithmetic

    // nil when there's no answer a student could write: division by zero,
    // numbers too big for Int, or a remainder with negative numbers.
    static func solve(_ x: Arithmetic) -> String? {
        switch x.op {
        case .add: return checked(x.a.addingReportingOverflow(x.b))
        case .subtract: return checked(x.a.subtractingReportingOverflow(x.b))
        case .multiply: return checked(x.a.multipliedReportingOverflow(by: x.b))
        case .divide: return divide(x.a, by: x.b)
        }
    }

    // The question as it's printed: "4 − (-2)", "4,000 × 100".
    static func expression(_ x: Arithmetic) -> String {
        let b = x.b < 0 ? "(\(format(x.b)))" : format(x.b)
        return "\(format(x.a)) \(x.op.rawValue) \(b)"
    }

    private static func divide(_ a: Int, by b: Int) -> String? {
        guard b != 0 else { return nil }
        let result = a.dividedReportingOverflow(by: b)
        guard !result.overflow else { return nil }
        let remainder = a % b
        if remainder == 0 { return format(result.partialValue) }
        guard a > 0, b > 0 else { return nil }   // remainders only for positive numbers
        return "\(format(result.partialValue)) R \(format(remainder))"
    }

    // The "ReportingOverflow" maths gives back the result and whether it overflowed,
    // instead of crashing the app like a plain + would.
    private static func checked(_ result: (partialValue: Int, overflow: Bool)) -> String? {
        result.overflow ? nil : format(result.partialValue)
    }

    // MARK: - Visual items

    static func solve(_ line: NumberLine) -> String? {
        if let landing = landing(of: line) { return format(landing) }
        if !line.marks.isEmpty { return line.marks.map(format).joined(separator: ", ") }
        return nil
    }

    // Where a jump lands: start + jump.
    static func landing(of line: NumberLine) -> Int? {
        guard let start = line.start, let jump = line.jump else { return nil }
        let result = start.addingReportingOverflow(jump)
        return result.overflow ? nil : result.partialValue
    }

    static func solve(_ bar: BarModel) -> String? {
        switch bar.unknown {
        case .total:
            return total(of: bar).map(format)
        case .part(let index):
            return bar.parts.indices.contains(index) ? format(bar.parts[index]) : nil
        }
    }

    static func total(of bar: BarModel) -> Int? {
        var sum = 0
        for part in bar.parts {
            let result = sum.addingReportingOverflow(part)
            if result.overflow { return nil }
            sum = result.partialValue
        }
        return sum
    }

    // MARK: - Formatting

    // 1234567 → "1,234,567". Written by hand so it's the same on every
    // device, whatever the phone's language settings are.
    static func format(_ number: Int) -> String {
        let digits = String(number.magnitude)
        var out = ""
        for (i, digit) in digits.enumerated() {
            if i > 0 && (digits.count - i) % 3 == 0 { out.append(",") }
            out.append(digit)
        }
        return number < 0 ? "-" + out : out
    }
}
