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
        case .decimal(let x): return solve(x)
        case .fraction(let x): return solve(x)
        case .fractionOf(let x): return solve(x)
        case .round(let x): return solve(x)
        case .areaModel(let x): return solve(x)
        case .written, .tip: return nil
        }
    }

    // The question as printed in a row of sums ("2.5 + 1.3", "1/4 of 12"); nil for other items.
    static func expression(of item: ContentItem) -> String? {
        switch item {
        case .arithmetic(let x): return expression(x)
        case .decimal(let x): return expression(x)
        case .fraction(let x): return expression(x)
        case .fractionOf(let x): return "\(x.fraction.text) of \(format(x.whole))"
        default: return nil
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
        if !line.marks.isEmpty { return line.marks.map { format($0) }.joined(separator: ", ") }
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
            return total(of: bar).map { format($0) }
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

    // MARK: - Decimals (exact: Decimal, not Double)

    static let biggestDecimal = Decimal(1_000_000_000)

    // With places, the answer rounded to that many (0.33, or 0.30 with the zero kept).
    // A division that never ends: the repeating digits with a bar over them, then a rounded
    // version, "0.3̅ (about 0.33)". nil when the numbers are too big, dividing by 0, or the
    // repeat is very long.
    static func solve(_ x: DecimalSum) -> String? {
        guard x.a.magnitude < biggestDecimal, x.b.magnitude < biggestDecimal else { return nil }
        let exact: Decimal
        switch x.op {
        case .add: exact = x.a + x.b
        case .subtract: exact = x.a - x.b
        case .multiply: exact = x.a * x.b
        case .divide:
            guard x.b != 0 else { return nil }
            exact = x.a / x.b
        }
        if let places = x.places {
            return fixed(rounded(exact, places: places), places: places)
        }
        if x.op != .divide || rounded(exact, places: 8) == exact {
            return format(exact)          // ends: the exact answer
        }
        return repeating(x.a, dividedBy: x.b)
    }

    // 0.3 with places 2 → "0.30": a rounded answer keeps its zeros.
    static func fixed(_ value: Decimal, places: Int) -> String {
        let text = format(value)
        guard places > 0 else { return text }
        let have = text.split(separator: ".").dropFirst().first?.count ?? 0
        return text + (have == 0 ? "." : "") + String(repeating: "0", count: max(places - have, 0))
    }

    // Long division to find the repeat: 1 ÷ 3 → "0.3̅ (about 0.33)", 1 ÷ 6 → "0.16̅ (about 0.17)".
    // The bar is a combining overline after each repeating digit. nil if the repeat is longer
    // than 6 digits or starts after more than 6 (too long to be a sensible question).
    static func repeating(_ a: Decimal, dividedBy b: Decimal) -> String? {
        // Make both whole numbers: 2.5 ÷ 0.3 is the same as 25 ÷ 3.
        let shift = max(0, -a.exponent, -b.exponent)
        guard shift <= 6 else { return nil }
        let scale = pow(Decimal(10), shift)
        let top = NSDecimalNumber(decimal: a * scale).int64Value
        let bottom = NSDecimalNumber(decimal: b * scale).int64Value
        guard bottom != 0 else { return nil }

        let negative = (top < 0) != (bottom < 0)
        let n = abs(top), d = abs(bottom)
        var remainder = n % d
        var digits: [Int64] = []
        var seen: [Int64: Int] = [:]          // remainder → where its digit starts
        while remainder != 0, seen[remainder] == nil, digits.count < 13 {
            seen[remainder] = digits.count
            remainder *= 10
            digits.append(remainder / d)
            remainder %= d
        }
        guard remainder != 0, let start = seen[remainder] else { return nil }     // ended, or too long
        guard digits.count - start <= 6, start <= 6 else { return nil }

        let bar = "\u{0305}"
        let fixedPart = digits[..<start].map { String($0) }.joined()
        let repeatPart = digits[start...].map { String($0) + bar }.joined()
        let whole = format(Int(n / d))
        let about = format(rounded(Decimal(n) / Decimal(d), places: 2))
        let minus = negative ? "-" : ""
        return "\(minus)\(whole).\(fixedPart)\(repeatPart) (about \(minus)\(about))"
    }

    static func expression(_ x: DecimalSum) -> String {
        let b = x.b < 0 ? "(\(format(x.b)))" : format(x.b)
        return "\(format(x.a)) \(x.op.rawValue) \(b)"
    }

    static func rounded(_ value: Decimal, places: Int, _ mode: NSDecimalNumber.RoundingMode = .plain) -> Decimal {
        var input = value
        var result = Decimal()
        NSDecimalRound(&result, &input, places, mode)
        return result
    }

    // 1234.5 → "1,234.5", 0.30 → "0.3"
    static func format(_ value: Decimal) -> String {
        let text = NSDecimalNumber(decimal: value).stringValue
        let negative = text.hasPrefix("-")
        let pieces = (negative ? String(text.dropFirst()) : text).split(separator: ".", maxSplits: 1)
        guard let first = pieces.first, let whole = Int(first) else { return text }
        let decimals = pieces.count > 1 ? "." + pieces[1] : ""
        return (negative ? "-" : "") + format(whole) + decimals
    }

    // MARK: - Fractions (answers simplified; improper ones as mixed numbers)

    static func solve(_ x: FractionSum) -> String? {
        let (a, b) = (x.a, x.b)
        switch x.op {
        case .add:
            return fraction(a.numerator * b.denominator + b.numerator * a.denominator, a.denominator * b.denominator)
        case .subtract:
            return fraction(a.numerator * b.denominator - b.numerator * a.denominator, a.denominator * b.denominator)
        case .multiply:
            return fraction(a.numerator * b.numerator, a.denominator * b.denominator)
        case .divide:
            guard b.numerator != 0 else { return nil }
            return fraction(a.numerator * b.denominator, a.denominator * b.numerator)
        }
    }

    static func solve(_ x: FractionOf) -> String? {
        fraction(x.fraction.numerator * x.whole, x.fraction.denominator)
    }

    static func expression(_ x: FractionSum) -> String {
        let b = x.b.numerator < 0 ? "(\(x.b.text))" : x.b.text
        return "\(x.a.text) \(x.op.rawValue) \(b)"
    }

    // 6/4 → "1 1/2", 6/3 → "2", -3/4 → "-3/4"
    static func fraction(_ top: Int, _ bottom: Int) -> String? {
        guard bottom != 0 else { return nil }
        let sign = (top < 0) != (bottom < 0) ? -1 : 1
        var n = abs(top), d = abs(bottom)
        let divisor = gcd(n, d)
        n /= divisor
        d /= divisor
        let minus = sign < 0 && n != 0 ? "-" : ""
        if d == 1 { return minus + format(n) }
        if n > d { return "\(minus)\(format(n / d)) \(n % d)/\(d)" }
        return "\(minus)\(n)/\(d)"
    }

    static func gcd(_ a: Int, _ b: Int) -> Int {
        b == 0 ? max(a, 1) : gcd(b, a % b)
    }

    // MARK: - Area models

    // 32 × 14 → "448 (300 + 120 + 20 + 8)": the total, then each cell row by row, so the tutor
    // can check the partial products.
    static func solve(_ x: AreaModel) -> String {
        let cells = x.rows.flatMap { row in x.columns.map { row * $0 } }
        return format(x.a * x.b) + " (" + cells.map { format($0) }.joined(separator: " + ") + ")"
    }

    // 345 → [300, 40, 5]; 305 → [300, 5] (no zero parts).
    static func placeValueParts(_ number: Int) -> [Int] {
        var parts: [Int] = []
        var place = 1
        var rest = abs(number)
        while rest > 0 {
            let digit = rest % 10
            if digit != 0 { parts.insert(digit * place, at: 0) }
            rest /= 10
            place *= 10
        }
        return parts.isEmpty ? [0] : parts
    }

    // MARK: - Rounding

    static func solve(_ x: Rounding) -> String? {
        guard x.place > 0 else { return nil }
        if x.place >= 1 {
            return format(rounded(x.value / x.place, places: 0) * x.place)
        }
        let places = x.place == Rounding.places[4].place ? 1 : 2      // tenths or hundredths
        return format(rounded(x.value, places: places))
    }

    // MARK: - Checking word problems

    // When a word problem has a "check" calculation and Claude's answer doesn't match it,
    // returns what the app got, so the answer key can flag it. nil when it matches, or when
    // there's nothing the app can compare.
    static func checkFailure(_ word: WordProblem) -> String? {
        checkFailure(answer: word.answer, check: word.check)
    }

    static func checkFailure(answer: String, check: String?) -> String? {
        guard let check, let computed = evaluate(check),
              let given = firstNumber(in: answer) else { return nil }
        let tidy = rounded(computed, places: 4)
        return tidy == rounded(given, places: 4) ? nil : format(tidy)
    }

    // Works out "-3 × (4 - 9)", "45 ÷ 5 + 2" or "2 + 3 × 4": numbers, brackets and + − × ÷,
    // with × and ÷ before + and −. nil for anything else (words, units), so an odd check
    // never causes a false alarm.
    static func evaluate(_ expression: String) -> Decimal? {
        var parser = ExpressionParser(expression)
        guard let value = parser.expression(), parser.atEnd else { return nil }
        return value
    }

    // The first number in an answer like "108 seconds" or "$4,700".
    static func firstNumber(in text: String) -> Decimal? {
        guard let match = text.firstMatch(of: /-?\d[\d,]*(\.\d+)?/) else { return nil }
        return Decimal(string: String(match.0).replacingOccurrences(of: ",", with: ""),
                       locale: Locale(identifier: "en_US_POSIX"))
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

// Reads a calculation one piece at a time: expression = terms joined by + or −,
// term = factors joined by × or ÷, factor = a number, a bracket, or a minus sign in front.
nonisolated struct ExpressionParser {
    private let characters: [Character]
    private var index = 0

    init(_ text: String) {
        characters = Array(text.filter { $0 != " " })
    }

    var atEnd: Bool { index == characters.count }

    mutating func expression() -> Decimal? {
        guard var total = term() else { return nil }
        while let op = peekOp(), op == .add || op == .subtract {
            index += 1
            guard let next = term() else { return nil }
            total = op == .add ? total + next : total - next
        }
        return total
    }

    private mutating func term() -> Decimal? {
        guard var total = factor() else { return nil }
        while let op = peekOp(), op == .multiply || op == .divide {
            index += 1
            guard let next = factor() else { return nil }
            if op == .divide {
                guard next != 0 else { return nil }
                total /= next
            } else {
                total *= next
            }
        }
        return total
    }

    private mutating func factor() -> Decimal? {
        guard index < characters.count else { return nil }
        let character = characters[index]
        if character == "-" || character == "−" || character == "–" {          // a minus sign in front
            index += 1
            return factor().map { -$0 }
        }
        if character == "(" {
            index += 1
            guard let inside = expression(), index < characters.count, characters[index] == ")" else { return nil }
            index += 1
            return inside
        }
        var digits = ""
        while index < characters.count,
              characters[index].isNumber || characters[index] == "." || characters[index] == "," {
            if characters[index] != "," { digits.append(characters[index]) }
            index += 1
        }
        return Decimal(string: digits, locale: Locale(identifier: "en_US_POSIX"))
    }

    private func peekOp() -> MathOp? {
        guard index < characters.count else { return nil }
        return MathOp(symbol: String(characters[index]))
    }
}
