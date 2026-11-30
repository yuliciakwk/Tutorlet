import Foundation

// Engine v2 content: what Claude returns for one part of a pack, as JSON.
// Claude decides WHAT to ask. The app decides how it looks (later milestones)
// and works out the math answers itself (MathEngine).
//
// Everything here is `nonisolated`, so it can be decoded off the main thread
// when the parts are requested at the same time (M3).

nonisolated struct PartContent: Codable, Equatable {
    var title: String
    var minutes: Int
    var lesson: QuickLesson? = nil
    var sections: [ContentSection]
    var bingo: Bool = false
    // Claude-designed pages (the "Claude designs the pages" beta): the part's pieces as HTML,
    // their answers, and any CSS of its own. When there are designed blocks, `sections` is empty.
    var designed: [DesignedBlock]? = nil
    var answers: [DesignedAnswer]? = nil
    var css: String? = nil

    nonisolated enum CodingKeys: String, CodingKey {
        case title, minutes, lesson, sections, bingo
        case designed = "blocks", answers, css
    }

    var isDesigned: Bool { !(designed ?? []).isEmpty }
}

// One piece of a designed page that stays whole on one page: a card, a row of cards, a
// passage, a section bar. `grow` is how many rows of growing spaces (class "grow") it has,
// stacked top to bottom; `keep` keeps it on the same page as the next piece (a section bar).
nonisolated struct DesignedBlock: Codable, Equatable {
    var html: String
    var grow: Int = 0
    var keep: Bool = false

    nonisolated enum CodingKeys: String, CodingKey { case html, grow, keep }

    init(html: String, grow: Int = 0, keep: Bool = false) {
        self.html = html
        self.grow = grow
        self.keep = keep
    }

    // Lenient: a plain string is a block, `grow` may be true/false or a number.
    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let text = try? single.decode(String.self) {
            self.init(html: DesignSanitizer.clean(text))
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let html = DesignSanitizer.clean(try c.decode(String.self, forKey: .html))
        var grow = (try? c.decode(Int.self, forKey: .grow)) ?? 0
        if let flag = try? c.decode(Bool.self, forKey: .grow) { grow = flag ? 1 : 0 }
        // Not marked? Count the spaces that can grow: writing lines, work and drawing areas, and
        // anything with class "grow". Each gets an equal share, so the block never grows more
        // than the app planned, whether they sit side by side or one under another.
        if grow == 0 { grow = Self.growSpaces(in: html) }
        self.init(html: html, grow: max(0, min(grow, 4)), keep: (try? c.decode(Bool.self, forKey: .keep)) ?? false)
    }

    // How many spaces in the HTML can grow. `writing: false` (math packs) leaves writing lines out.
    static func growSpaces(in html: String, writing: Bool = true) -> Int {
        let pattern = writing ? #"class="[^"]*\b(grow|k-lines|k-work|k-draw)\b"# : #"class="[^"]*\b(grow|k-work|k-draw)\b"#
        return (try? NSRegularExpression(pattern: pattern))?
            .numberOfMatches(in: html, range: NSRange(html.startIndex..., in: html)) ?? 0
    }
}

nonisolated struct DesignedAnswer: Codable, Equatable {
    var n: Int
    var answer: String
    var check: String? = nil

    nonisolated enum CodingKeys: String, CodingKey { case n, answer, check }

    init(n: Int, answer: String, check: String? = nil) {
        self.n = n
        self.answer = answer
        self.check = check
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        n = try c.decode(Int.self, forKey: .n)
        answer = (try? c.text(.answer)) ?? ""
        check = c.optionalText(.check)
    }
}

// Keeps Claude's HTML and CSS safe to print: no scripts, outside links or images, event
// handlers or fixed positioning. Everything else is left exactly as written.
nonisolated enum DesignSanitizer {
    static func clean(_ html: String) -> String {
        var text = html
        let patterns = [
            #"(?is)<script\b.*?</script>"#, #"(?is)<(iframe|object|embed|link|meta|base|img|image|video|audio|form|input|button)\b[^>]*>"#,
            #"(?is)</(iframe|object|embed|video|audio|form|button)>"#, #"(?is)<style\b.*?</style>"#,
            #"(?i)\son[a-z]+\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)"#, #"(?i)javascript:"#,
            #"(?i)(href|xlink:href)\s*=\s*"(?!#)[^"]*""#,
        ]
        for pattern in patterns {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return widenWriting(cleanCSS(text))
    }

    // Sentence writing never sits in narrow columns: a grid holding writing lines (.k-lines)
    // becomes one column, so each line runs the full width of the page.
    static func widenWriting(_ html: String) -> String {
        guard html.contains("k-lines"), html.contains("k-grid") else { return html }
        // (k-grid is 2 columns by default, so mark it rather than rely on a --cols value.)
        return html.replacingOccurrences(of: #"class="k-grid"#, with: #"class="k-one k-grid"#)
    }

    static func cleanCSS(_ css: String) -> String {
        var text = css
        for (pattern, replacement) in [(#"(?i)@import[^;]*;"#, ""), (#"(?i)url\(\s*['"]?\s*(https?:|//|file:)[^)]*\)"#, "none"),
                                       (#"(?i)position\s*:\s*fixed"#, "position: relative")] {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return text
    }
}

nonisolated struct QuickLesson: Codable, Equatable {
    var text: String
    var example: String?
}

// Called ContentSection and ContentItem (not Section and Item) so they don't
// hide SwiftUI's `Section` view or clash with v1's WorksheetSection.
nonisolated struct ContentSection: Codable, Equatable {
    var heading: String
    var instructions: String?
    var items: [ContentItem]

    nonisolated enum CodingKeys: String, CodingKey {
        case heading, instructions, items
    }
}

// One question or block. The JSON "type" field decides which case it is.
nonisolated enum ContentItem: Codable, Equatable {
    case arithmetic(Arithmetic)
    case short(ShortAnswer)
    case choice(Choice)
    case fill(FillBlank)
    case word(WordProblem)
    case written(Writing)
    case numberLine(NumberLine)
    case tenFrame(TenFrame)
    case barModel(BarModel)
    case tip(TipBox)
    // M6: more math the app works out
    case decimal(DecimalSum)
    case fraction(FractionSum)
    case fractionOf(FractionOf)
    case round(Rounding)
    case areaModel(AreaModel)
}

// MARK: - The item types

nonisolated enum MathOp: String, Equatable {
    case add = "+"
    case subtract = "−"
    case multiply = "×"
    case divide = "÷"

    // Claude may type the sign a few different ways.
    init?(symbol: String) {
        switch symbol.trimmingCharacters(in: .whitespaces) {
        case "+": self = .add
        case "-", "−", "–": self = .subtract
        case "×", "x", "X", "*": self = .multiply
        case "÷", "/": self = .divide
        default: return nil
        }
    }
}

// No answer from Claude: MathEngine works it out.
nonisolated struct Arithmetic: Equatable {
    nonisolated enum Layout: String { case inline, vertical }

    var op: MathOp
    var a: Int
    var b: Int
    var layout: Layout = .inline
}

nonisolated struct ShortAnswer: Equatable {
    var prompt: String
    var answer: String
    var check: String? = nil   // the calculation behind the answer, e.g. "-3 × (4 - 9)": the app checks it
}

nonisolated struct Choice: Equatable {
    var prompt: String
    var options: [String]
    var answer: Int          // index of the right option

    var correctOption: String { options[answer] }
}

nonisolated struct FillBlank: Equatable {
    var text: String         // the blank is written as ___
    var answer: String
}

nonisolated struct WordProblem: Equatable {
    nonisolated enum WorkSpace: String { case small, medium, large }

    var prompt: String
    var answer: String
    var work: WorkSpace = .medium
    var check: String? = nil   // the calculation behind the answer, e.g. "4000 × 100": the app checks it
}

nonisolated struct Writing: Equatable {
    var prompt: String
    var lines: Int           // 1–6
}

// Answer comes from MathEngine: the landing spot of a jump, or the marks to place.
nonisolated struct NumberLine: Equatable {
    var from: Int
    var to: Int
    var prompt: String
    var marks: [Int] = []    // "Mark -4 and 3"
    var start: Int? = nil    // "Start at -4 and jump 7"
    var jump: Int? = nil
}

// Answer is the count.
nonisolated struct TenFrame: Equatable {
    var count: Int           // 0–20; more than 10 needs a second frame
    var prompt: String

    var frames: Int { count > 10 ? 2 : 1 }
}

// Claude gives the real values of every part; the app hides one and works out the answer.
nonisolated struct BarModel: Equatable {
    nonisolated enum Unknown: Equatable {
        case total
        case part(Int)       // index into parts
    }

    var parts: [Int]
    var unknown: Unknown
    var prompt: String
}

// A × B drawn as a grid split by place value (32 × 14 → 30 + 2 by 10 + 4). The cells are left
// for the partial products; MathEngine works out the parts and the total.
nonisolated struct AreaModel: Equatable {
    var a: Int
    var b: Int
    var prompt: String

    var columns: [Int] { MathEngine.placeValueParts(a) }   // along the top
    var rows: [Int] { MathEngine.placeValueParts(b) }      // down the side
}

// Called TipBox so it doesn't clash with TipKit's `Tip`.
nonisolated struct TipBox: Equatable {
    var text: String
}

// MARK: - More math the app works out (M6)

// 2.5 + 1.3. Decimal (not Double) so 0.1 + 0.2 is exactly 0.3.
nonisolated struct DecimalSum: Equatable {
    var op: MathOp
    var a: Decimal
    var b: Decimal
    var places: Int? = nil     // "to 2 decimal places": asked in the question, answer rounded to match

    // With places, the question is written out ("Work out 1 ÷ 3 to 2 decimal places.") and gets
    // its own row; without, it sits in a row of sums ("1 ÷ 3 =").
    var prompt: String? {
        guard let places else { return nil }
        let to = places == 0 ? "the nearest whole number"
            : places == 1 ? "1 decimal place" : "\(places) decimal places"
        return "Work out \(MathEngine.expression(self)) to \(to)."
    }
}

// A fraction as written: "3/4", "1 1/2" (mixed) or "2". Kept as written for the question;
// MathEngine simplifies the answers.
nonisolated struct Fraction: Equatable {
    var numerator: Int
    var denominator: Int
    var text: String

    init(numerator: Int, denominator: Int, text: String) {
        self.numerator = numerator
        self.denominator = denominator
        self.text = text
    }

    // Denominators 1–1000, numbers up to 10,000, so the math never overflows.
    init?(text raw: String) {
        let text = raw.trimmingCharacters(in: .whitespaces)
        let words = text.split(separator: " ").map(String.init)
        guard (1...2).contains(words.count) else { return nil }
        var whole = 0
        if words.count == 2 {
            guard let number = Int(words[0]), abs(number) <= 10_000 else { return nil }
            whole = number
        }
        let pieces = words[words.count - 1].split(separator: "/").map(String.init)
        if pieces.count == 1, words.count == 1 {
            guard let number = Int(pieces[0]), abs(number) <= 10_000 else { return nil }
            self.init(numerator: number, denominator: 1, text: text)
            return
        }
        guard pieces.count == 2, let top = Int(pieces[0]), let bottom = Int(pieces[1]),
              (1...1000).contains(bottom), abs(top) <= 10_000, words.count == 1 || top >= 0 else { return nil }
        let sign = whole < 0 ? -1 : 1
        self.init(numerator: whole * bottom + sign * top, denominator: bottom, text: text)
    }
}

nonisolated struct FractionSum: Equatable {
    var op: MathOp
    var a: Fraction
    var b: Fraction
}

// 1/4 of 12
nonisolated struct FractionOf: Equatable {
    var fraction: Fraction
    var whole: Int
}

// Round 4,682 to the nearest hundred. The app writes the question.
nonisolated struct Rounding: Equatable {
    var value: Decimal
    var place: Decimal         // 1000, 100, 10, 1, 0.1 or 0.01

    static let places: [(place: Decimal, name: String)] = [
        (1000, "thousand"), (100, "hundred"), (10, "ten"), (1, "whole number"),
        (Decimal(sign: .plus, exponent: -1, significand: 1), "tenth"),
        (Decimal(sign: .plus, exponent: -2, significand: 1), "hundredth"),
    ]

    var placeName: String? { Self.places.first { $0.place == place }?.name }

    var prompt: String {
        "Round \(MathEngine.format(value)) to the nearest \(placeName ?? MathEngine.format(place))"
    }
}

nonisolated enum ContentError: LocalizedError {
    case unusable(String)

    var errorDescription: String? {
        switch self {
        case .unusable(let why): "Couldn't use this: \(why)."
        }
    }
}

// MARK: - Decoding (JSON → Swift)

nonisolated extension PartContent {
    // Fills in sensible defaults instead of failing when Claude leaves a field out.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        minutes = (try? c.decode(Int.self, forKey: .minutes)) ?? 10
        lesson = try? c.decode(QuickLesson.self, forKey: .lesson)
        sections = (try? c.decodeIfPresent([ContentSection].self, forKey: .sections)) ?? []
        bingo = (try? c.decode(Bool.self, forKey: .bingo)) ?? false
        designed = try? c.decodeIfPresent([DesignedBlock].self, forKey: .designed)
        answers = try? c.decodeIfPresent([DesignedAnswer].self, forKey: .answers)
        css = (try? c.decodeIfPresent(String.self, forKey: .css)).flatMap { $0 }.map(DesignSanitizer.cleanCSS)
    }
}

nonisolated extension ContentSection {
    // Keeps every item that decodes and quietly skips the rest,
    // so one odd item never breaks the whole part.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        heading = (try? c.decode(String.self, forKey: .heading)) ?? ""
        instructions = try? c.decode(String.self, forKey: .instructions)
        items = []

        guard c.contains(.items) else { return }
        var list = try c.nestedUnkeyedContainer(forKey: .items)
        while !list.isAtEnd {
            if let item = try? list.decode(ContentItem.self) {
                items.append(item)
            } else {
                // A failed decode doesn't move the list forward. Decoding
                // SkipOne always works, so it steps past the broken item.
                _ = try list.decode(SkipOne.self)
            }
        }
    }
}

nonisolated private struct SkipOne: Decodable {
    init(from decoder: Decoder) {}
}

nonisolated extension ContentItem {
    nonisolated private enum Key: String, CodingKey {
        case type, op, a, b, layout, prompt, answer, options, text, work, lines
        case from, to, marks, start, jump, count, parts, unknown
        case fraction, of, value, check, places
    }

    // Throws for anything that can't be drawn or has no right answer.
    // ContentSection catches that and skips the item.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        let type = try c.decode(String.self, forKey: .type)

        switch type {
        case "arithmetic":
            guard let op = MathOp(symbol: try c.decode(String.self, forKey: .op)) else {
                throw ContentError.unusable("unknown sign")
            }
            let item = Arithmetic(
                op: op,
                a: try c.decode(Int.self, forKey: .a),
                b: try c.decode(Int.self, forKey: .b),
                layout: c.optionalText(.layout).flatMap(Arithmetic.Layout.init(rawValue:)) ?? .inline
            )
            // Division by zero, numbers too big, or a negative remainder.
            guard MathEngine.solve(item) != nil else {
                throw ContentError.unusable("no answer for \(MathEngine.expression(item))")
            }
            self = .arithmetic(item)

        case "short":
            self = .short(ShortAnswer(
                prompt: try c.decode(String.self, forKey: .prompt),
                answer: try c.text(.answer),
                check: c.optionalText(.check)
            ))

        case "choice":
            let options = try c.decode([String].self, forKey: .options)
            // The answer may be an index (1) or the option's text ("-2").
            var index: Int? = try? c.decode(Int.self, forKey: .answer)
            if index == nil, let word = c.optionalText(.answer) {
                index = options.firstIndex(of: word)
            }
            guard options.count >= 2, let index, options.indices.contains(index) else {
                throw ContentError.unusable("choice answer isn't one of the options")
            }
            self = .choice(Choice(
                prompt: try c.decode(String.self, forKey: .prompt),
                options: options,
                answer: index
            ))

        case "fill":
            let text = try c.decode(String.self, forKey: .text)
            guard text.contains("__") else {
                throw ContentError.unusable("fill-in has no blank")
            }
            // "6 × 30 = ___" is really a sum: it gets an answer box, shares a row with other sums,
            // and the app works out the answer (rule 1 in the prompt; this catches the misses).
            if let match = text.wholeMatch(of: /\s*(-?[\d,]+)\s*([+\-−–×xX*÷\/])\s*(-?[\d,]+)\s*=\s*_{2,}\s*/),
               let a = Int(match.1.replacingOccurrences(of: ",", with: "")),
               let b = Int(match.3.replacingOccurrences(of: ",", with: "")),
               let op = MathOp(symbol: String(match.2)) {
                self = .arithmetic(Arithmetic(op: op, a: a, b: b))
                return
            }
            self = .fill(FillBlank(text: text, answer: try c.text(.answer)))

        case "word":
            self = .word(WordProblem(
                prompt: try c.decode(String.self, forKey: .prompt),
                answer: try c.text(.answer),
                work: c.optionalText(.work).flatMap(WordProblem.WorkSpace.init(rawValue:)) ?? .medium,
                check: c.optionalText(.check)
            ))

        case "written":
            let lines = (try? c.decode(Int.self, forKey: .lines)) ?? 3
            self = .written(Writing(
                prompt: try c.decode(String.self, forKey: .prompt),
                lines: min(max(lines, 1), 6)
            ))

        case "numberLine":
            let from = try c.decode(Int.self, forKey: .from)
            let to = try c.decode(Int.self, forKey: .to)
            let span = to.subtractingReportingOverflow(from)
            guard !span.overflow, span.partialValue > 0, span.partialValue <= 40 else {
                throw ContentError.unusable("number line \(from) to \(to) is backwards or too long")
            }
            let line = NumberLine(
                from: from,
                to: to,
                prompt: try c.decode(String.self, forKey: .prompt),
                marks: (try? c.decode([Int].self, forKey: .marks)) ?? [],
                start: try? c.decode(Int.self, forKey: .start),
                jump: try? c.decode(Int.self, forKey: .jump)
            )
            let range = from...to
            guard line.marks.allSatisfy({ range.contains($0) }) else {
                throw ContentError.unusable("a mark is off the number line")
            }
            guard (line.start == nil) == (line.jump == nil) else {
                throw ContentError.unusable("a jump needs both start and jump")
            }
            if let start = line.start {
                guard range.contains(start),
                      let landing = MathEngine.landing(of: line),
                      range.contains(landing) else {
                    throw ContentError.unusable("the jump lands off the number line")
                }
            }
            self = .numberLine(line)

        case "tenFrame":
            let count = try c.decode(Int.self, forKey: .count)
            guard (0...20).contains(count) else {
                throw ContentError.unusable("ten-frame count \(count) is not 0–20")
            }
            self = .tenFrame(TenFrame(
                count: count,
                prompt: c.optionalText(.prompt) ?? "How many dots?"
            ))

        case "barModel":
            let parts = try c.decode([Int].self, forKey: .parts)
            guard (2...5).contains(parts.count),
                  parts.allSatisfy({ (0...1_000_000).contains($0) }) else {
                throw ContentError.unusable("a bar model needs 2–5 parts")
            }
            // "unknown" is "total" (or missing), or the index of the hidden part.
            let unknown: BarModel.Unknown
            if let index = try? c.decode(Int.self, forKey: .unknown) {
                guard parts.indices.contains(index) else {
                    throw ContentError.unusable("bar model unknown part is out of range")
                }
                unknown = .part(index)
            } else if (c.optionalText(.unknown) ?? "total") == "total" {
                unknown = .total
            } else {
                throw ContentError.unusable("bar model unknown should be \"total\" or a part number")
            }
            self = .barModel(BarModel(
                parts: parts,
                unknown: unknown,
                prompt: c.optionalText(.prompt) ?? "Find the missing number"
            ))

        case "tip":
            self = .tip(TipBox(text: try c.decode(String.self, forKey: .text)))

        case "areaModel":
            let a = try c.decode(Int.self, forKey: .a)
            let b = try c.decode(Int.self, forKey: .b)
            // 2 to 999 each, so the grid is at most 3 × 3.
            guard (2...999).contains(a), (2...999).contains(b) else {
                throw ContentError.unusable("an area model needs two numbers from 2 to 999")
            }
            self = .areaModel(AreaModel(a: a, b: b,
                                        prompt: c.optionalText(.prompt) ?? "Fill in the area model, then add the parts."))

        case "decimal":
            guard let op = MathOp(symbol: try c.decode(String.self, forKey: .op)) else {
                throw ContentError.unusable("unknown sign")
            }
            var places = try? c.decode(Int.self, forKey: .places)
            if let given = places { places = min(max(given, 0), 4) }
            let item = DecimalSum(op: op, a: try c.decimal(.a), b: try c.decimal(.b), places: places)
            // Too big, dividing by 0, or a repeating answer with a very long repeat.
            guard MathEngine.solve(item) != nil else {
                throw ContentError.unusable("no answer for \(MathEngine.expression(item))")
            }
            self = .decimal(item)

        case "fraction":
            guard let op = MathOp(symbol: try c.decode(String.self, forKey: .op)),
                  let a = Fraction(text: try c.text(.a)), let b = Fraction(text: try c.text(.b)) else {
                throw ContentError.unusable("a fraction should look like 3/4, 1 1/2 or 2")
            }
            let item = FractionSum(op: op, a: a, b: b)
            guard MathEngine.solve(item) != nil else {
                throw ContentError.unusable("no answer for \(MathEngine.expression(item))")
            }
            self = .fraction(item)

        case "fractionOf":
            guard let fraction = Fraction(text: try c.text(.fraction)) else {
                throw ContentError.unusable("a fraction should look like 3/4")
            }
            let whole = try c.decode(Int.self, forKey: .of)
            guard abs(whole) <= 100_000 else { throw ContentError.unusable("number too big") }
            self = .fractionOf(FractionOf(fraction: fraction, whole: whole))

        case "round":
            let item = Rounding(value: try c.decimal(.value), place: try c.decimal(.to))
            guard item.placeName != nil, item.value.magnitude < 1_000_000_000 else {
                throw ContentError.unusable("round to 1000, 100, 10, 1, 0.1 or 0.01")
            }
            self = .round(item)

        default:
            throw ContentError.unusable("unknown type \"\(type)\"")
        }
    }

    // MARK: Encoding (Swift → JSON), so the content can be saved and read back

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .arithmetic(let x):
            try c.encode("arithmetic", forKey: .type)
            try c.encode(x.op.rawValue, forKey: .op)
            try c.encode(x.a, forKey: .a)
            try c.encode(x.b, forKey: .b)
            try c.encode(x.layout.rawValue, forKey: .layout)
        case .short(let x):
            try c.encode("short", forKey: .type)
            try c.encode(x.prompt, forKey: .prompt)
            try c.encode(x.answer, forKey: .answer)
            try c.encodeIfPresent(x.check, forKey: .check)
        case .choice(let x):
            try c.encode("choice", forKey: .type)
            try c.encode(x.prompt, forKey: .prompt)
            try c.encode(x.options, forKey: .options)
            try c.encode(x.answer, forKey: .answer)
        case .fill(let x):
            try c.encode("fill", forKey: .type)
            try c.encode(x.text, forKey: .text)
            try c.encode(x.answer, forKey: .answer)
        case .word(let x):
            try c.encode("word", forKey: .type)
            try c.encode(x.prompt, forKey: .prompt)
            try c.encode(x.answer, forKey: .answer)
            try c.encode(x.work.rawValue, forKey: .work)
            try c.encodeIfPresent(x.check, forKey: .check)
        case .written(let x):
            try c.encode("written", forKey: .type)
            try c.encode(x.prompt, forKey: .prompt)
            try c.encode(x.lines, forKey: .lines)
        case .numberLine(let x):
            try c.encode("numberLine", forKey: .type)
            try c.encode(x.from, forKey: .from)
            try c.encode(x.to, forKey: .to)
            try c.encode(x.prompt, forKey: .prompt)
            if !x.marks.isEmpty { try c.encode(x.marks, forKey: .marks) }
            try c.encodeIfPresent(x.start, forKey: .start)
            try c.encodeIfPresent(x.jump, forKey: .jump)
        case .tenFrame(let x):
            try c.encode("tenFrame", forKey: .type)
            try c.encode(x.count, forKey: .count)
            try c.encode(x.prompt, forKey: .prompt)
        case .barModel(let x):
            try c.encode("barModel", forKey: .type)
            try c.encode(x.parts, forKey: .parts)
            try c.encode(x.prompt, forKey: .prompt)
            switch x.unknown {
            case .total: try c.encode("total", forKey: .unknown)
            case .part(let index): try c.encode(index, forKey: .unknown)
            }
        case .tip(let x):
            try c.encode("tip", forKey: .type)
            try c.encode(x.text, forKey: .text)
        case .decimal(let x):
            try c.encode("decimal", forKey: .type)
            try c.encode(x.op.rawValue, forKey: .op)
            try c.encode("\(x.a)", forKey: .a)          // as text, so nothing is lost
            try c.encode("\(x.b)", forKey: .b)
            try c.encodeIfPresent(x.places, forKey: .places)
        case .fraction(let x):
            try c.encode("fraction", forKey: .type)
            try c.encode(x.op.rawValue, forKey: .op)
            try c.encode(x.a.text, forKey: .a)
            try c.encode(x.b.text, forKey: .b)
        case .fractionOf(let x):
            try c.encode("fractionOf", forKey: .type)
            try c.encode(x.fraction.text, forKey: .fraction)
            try c.encode(x.whole, forKey: .of)
        case .areaModel(let x):
            try c.encode("areaModel", forKey: .type)
            try c.encode(x.a, forKey: .a)
            try c.encode(x.b, forKey: .b)
            try c.encode(x.prompt, forKey: .prompt)
        case .round(let x):
            try c.encode("round", forKey: .type)
            try c.encode("\(x.value)", forKey: .value)
            try c.encode("\(x.place)", forKey: .to)
        }
    }
}

private extension KeyedDecodingContainer {
    // Text Claude might send as a string or a number ("4,700" or 4700).
    nonisolated func text(_ key: Key) throws -> String {
        if let words = try? decode(String.self, forKey: key) { return words }
        if let whole = try? decode(Int.self, forKey: key) { return MathEngine.format(whole) }
        if let decimal = try? decode(Double.self, forKey: key) { return String(decimal) }
        throw ContentError.unusable("\(key.stringValue) is missing")
    }

    nonisolated func optionalText(_ key: Key) -> String? {
        try? decode(String.self, forKey: key)
    }

    // An exact decimal from "2.5", "1,250" or a JSON number.
    nonisolated func decimal(_ key: Key) throws -> Decimal {
        let posix = Locale(identifier: "en_US_POSIX")
        if let words = try? decode(String.self, forKey: key),
           let value = Decimal(string: words.replacingOccurrences(of: ",", with: ""), locale: posix) {
            return value
        }
        if let whole = try? decode(Int.self, forKey: key) { return Decimal(whole) }
        if let number = try? decode(Double.self, forKey: key),
           let value = Decimal(string: String(number), locale: posix) {
            return value
        }
        throw ContentError.unusable("\(key.stringValue) isn't a number")
    }
}

// MARK: - Fitting a designed part to its time

nonisolated extension PartContent {
    // One block shorter: the last activity of the second-to-last section, so the final (hardest)
    // section stays; or the last activity when there's only one section. Question numbers and
    // answers are renumbered to match. nil when there's nothing safe to drop.
    func droppingDesignedBlock() -> PartContent? {
        guard var blocks = designed, blocks.count > 2 else { return nil }
        let bars = blocks.indices.filter { blocks[$0].keep }
        var target = blocks.count - 1
        if bars.count >= 2 {
            let first = bars[bars.count - 2] + 1, end = bars[bars.count - 1]
            if end - first > 1 { target = end - 1 }
        }
        guard !blocks[target].keep else { return nil }
        blocks.remove(at: target)
        if let last = blocks.last, last.keep { blocks.removeLast() }   // a bar with nothing under it
        var copy = self
        copy.designed = blocks
        return copy.renumbered()
    }

    // The question numbers drawn in the part's .k-num circles, in page order.
    var drawnNumbers: [Int] {
        guard let blocks = designed,
              let regex = try? NSRegularExpression(pattern: #"class="k-num"[^>]*>\s*(\d+)\s*<"#) else { return [] }
        return blocks.flatMap { block -> [Int] in
            let html = block.html
            return regex.matches(in: html, range: NSRange(html.startIndex..., in: html)).compactMap { match in
                Range(match.range(at: 1), in: html).flatMap { Int(html[$0]) }
            }
        }
    }

    // Numbers the questions 1, 2, 3… again (the .k-num circles) and keeps only the answers whose
    // questions are still there. Left alone when the answers don't follow the .k-num numbers.
    func renumbered() -> PartContent {
        guard let blocks = designed, let answers,
              let regex = try? NSRegularExpression(pattern: #"(class="k-num"[^>]*>)\s*(\d+)\s*<"#) else { return self }
        func numbers(_ html: String) -> [Int] {
            regex.matches(in: html, range: NSRange(html.startIndex..., in: html))
                .compactMap { Range($0.range(at: 2), in: html).flatMap { Int(html[$0]) } }
        }
        let shown = blocks.flatMap { numbers($0.html) }
        guard !shown.isEmpty, Set(answers.map(\.n)).isSubset(of: Set(shown)) || answers.isEmpty else { return self }
        var map: [Int: Int] = [:]
        for number in shown where map[number] == nil { map[number] = map.count + 1 }
        var copy = self
        copy.designed = blocks.map { block in
            var block = block
            var html = block.html
            for match in regex.matches(in: html, range: NSRange(html.startIndex..., in: html)).reversed() {
                guard let range = Range(match.range(at: 2), in: html), let old = Int(html[range]),
                      let new = map[old] else { continue }
                html.replaceSubrange(range, with: String(new))
            }
            block.html = html
            return block
        }
        copy.answers = answers.compactMap { answer in
            guard let new = map[answer.n] else { return nil }
            var answer = answer
            answer.n = new
            return answer
        }
        return copy
    }
}
