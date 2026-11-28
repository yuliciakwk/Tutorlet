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

    nonisolated enum CodingKeys: String, CodingKey {
        case title, minutes, lesson, sections, bingo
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

// Called TipBox so it doesn't clash with TipKit's `Tip`.
nonisolated struct TipBox: Equatable {
    var text: String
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
        sections = try c.decodeIfPresent([ContentSection].self, forKey: .sections) ?? []
        bingo = (try? c.decode(Bool.self, forKey: .bingo)) ?? false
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
                answer: try c.text(.answer)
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
            self = .fill(FillBlank(text: text, answer: try c.text(.answer)))

        case "word":
            self = .word(WordProblem(
                prompt: try c.decode(String.self, forKey: .prompt),
                answer: try c.text(.answer),
                work: c.optionalText(.work).flatMap(WordProblem.WorkSpace.init(rawValue:)) ?? .medium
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
}
