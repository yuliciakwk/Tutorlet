#if DEBUG
import SwiftUI

// Engine v2, milestone M1: a sample part in code, plus a check you can run
// from the Xcode canvas. It's in DEBUG only, so none of it ships in the app.

nonisolated extension PartContent {
    // Has a few broken items on purpose (dividing by 0, a missing number,
    // a choice answer that doesn't exist, an unknown "sticker" type, a 25-dot
    // ten-frame). The decoder should skip all five.
    static let sampleJSON = """
    {
      "title": "Power-Up",
      "minutes": 10,
      "lesson": { "text": "A negative number is below zero.", "example": "-3 + 5 = 2: start at -3, move 5 right" },
      "sections": [
        {
          "heading": "Warm-up",
          "instructions": "Work out each one.",
          "items": [
            { "type": "arithmetic", "op": "+", "a": -3, "b": 5 },
            { "type": "arithmetic", "op": "+", "a": 24, "b": 17, "layout": "vertical" },
            { "type": "arithmetic", "op": "−", "a": 12, "b": 20 },
            { "type": "arithmetic", "op": "-", "a": 4, "b": -2 },
            { "type": "arithmetic", "op": "x", "a": 7, "b": 8 },
            { "type": "arithmetic", "op": "×", "a": -6, "b": 4 },
            { "type": "arithmetic", "op": "/", "a": 56, "b": 7 },
            { "type": "arithmetic", "op": "÷", "a": 17, "b": 5 },
            { "type": "arithmetic", "op": "+", "a": 345, "b": 1289, "layout": "vertical" },
            { "type": "arithmetic", "op": "×", "a": 4000, "b": 100 },
            { "type": "arithmetic", "op": "÷", "a": 9, "b": 0 },
            { "type": "arithmetic", "op": "+", "a": 3 },
            { "type": "short", "prompt": "Round 4,682 to the nearest hundred", "answer": "4,700" },
            { "type": "choice", "prompt": "Which is greater?", "options": ["-5", "-2"], "answer": 1 },
            { "type": "choice", "prompt": "Which is colder?", "options": ["-7°", "-2°"], "answer": "-7°" },
            { "type": "choice", "prompt": "Pick one", "options": ["A", "B"], "answer": 5 },
            { "type": "fill", "text": "7 × ___ = 56", "answer": "8" },
            { "type": "tip", "text": "Two negatives make a positive." },
            { "type": "sticker", "text": "Great job!" }
          ]
        },
        {
          "heading": "Show it",
          "instructions": "Draw or write your answer.",
          "items": [
            { "type": "word", "prompt": "A gem is worth 4,000 coins. How many coins are 100 gems worth?", "answer": 400000, "work": "medium" },
            { "type": "written", "prompt": "Explain how you know.", "lines": 9 },
            { "type": "numberLine", "from": -10, "to": 10, "prompt": "Mark -4 and 3", "marks": [-4, 3] },
            { "type": "numberLine", "from": -10, "to": 10, "prompt": "Start at -4 and jump 7 to the right. Where do you land?", "start": -4, "jump": 7 },
            { "type": "tenFrame", "count": 7, "prompt": "How many dots?" },
            { "type": "barModel", "parts": [12, 8], "unknown": "total", "prompt": "Find the total" },
            { "type": "barModel", "parts": [15, 9], "unknown": 1, "prompt": "24 stickers, 15 are stars. How many are hearts?" },
            { "type": "tenFrame", "count": 25 }
          ]
        }
      ],
      "bingo": false
    }
    """

    static var sample: PartContent? {
        try? JSONDecoder().decode(PartContent.self, from: Data(sampleJSON.utf8))
    }
}

nonisolated struct EngineCheck: Identifiable {
    let id = UUID()
    let name: String
    let passed: Bool
    var detail: String = ""
}

nonisolated enum EngineV2Check {
    // Worked out by hand, separately from MathEngine.
    static let expectedArithmetic: [String: String] = [
        "-3 + 5": "2",
        "24 + 17": "41",
        "12 − 20": "-8",
        "4 − (-2)": "6",
        "7 × 8": "56",
        "-6 × 4": "-24",
        "56 ÷ 7": "8",
        "17 ÷ 5": "3 R 2",
        "345 + 1,289": "1,634",
        "4,000 × 100": "400,000",
    ]

    static func run() -> [EngineCheck] {
        var checks: [EngineCheck] = []

        // 1. The sample decodes
        let part: PartContent
        do {
            part = try JSONDecoder().decode(PartContent.self, from: Data(PartContent.sampleJSON.utf8))
            checks.append(EngineCheck(name: "Sample part decodes", passed: true,
                                      detail: "\(part.title), \(part.sections.count) sections"))
        } catch {
            return [EngineCheck(name: "Sample part decodes", passed: false, detail: "\(error)")]
        }
        guard part.sections.count == 2 else {
            return checks + [EngineCheck(name: "Two sections", passed: false,
                                         detail: "got \(part.sections.count)")]
        }

        // 2. The five broken items were skipped, everything else kept
        let items = part.sections.flatMap(\.items)
        checks.append(EngineCheck(name: "Broken and unknown items skipped",
                                  passed: items.count == 22,
                                  detail: "kept \(items.count) of 27, expected 22"))

        // 3. Every arithmetic answer is right
        let sums = items.compactMap { item -> Arithmetic? in
            if case .arithmetic(let x) = item { return x }
            return nil
        }
        checks.append(EngineCheck(name: "Arithmetic items kept",
                                  passed: sums.count == expectedArithmetic.count,
                                  detail: "\(sums.count), expected \(expectedArithmetic.count)"))
        for sum in sums {
            let question = MathEngine.expression(sum)
            let got = MathEngine.solve(sum) ?? "no answer"
            let want = expectedArithmetic[question]
            checks.append(EngineCheck(
                name: "\(question) = \(got)",
                passed: got == want,
                detail: got == want ? "" : want.map { "expected \($0)" } ?? "not in the expected list"
            ))
        }

        // 4. Answers for the other items (given by Claude or worked out by the app)
        let warmUpOthers = part.sections[0].items
            .filter { if case .arithmetic = $0 { return false } else { return true } }
            .compactMap(MathEngine.answer(for:))
        checks.append(compare("Short, choice and fill answers", warmUpOthers,
                              ["4,700", "-2", "-7°", "8"]))

        let showIt = part.sections[1].items.compactMap(MathEngine.answer(for:))
        checks.append(compare("Word, number line, ten-frame and bar model answers", showIt,
                              ["400,000", "-4, 3", "3", "7", "20", "9"]))

        let lines = part.sections[1].items.compactMap { item -> Int? in
            if case .written(let x) = item { return x.lines }
            return nil
        }
        checks.append(compare("Writing lines capped at 6", lines.map(String.init), ["6"]))

        // 5. Saving and reading back gives the same content
        do {
            let saved = try JSONEncoder().encode(part)
            let reloaded = try JSONDecoder().decode(PartContent.self, from: saved)
            checks.append(EngineCheck(name: "Saves and reloads unchanged", passed: reloaded == part))
        } catch {
            checks.append(EngineCheck(name: "Saves and reloads unchanged", passed: false, detail: "\(error)"))
        }

        // 6. Number formatting and overflow
        let formatted = [0, 999, 1000, -1_234_567].map(MathEngine.format)
        checks.append(compare("Number formatting", formatted, ["0", "999", "1,000", "-1,234,567"]))
        let tooBig = MathEngine.solve(Arithmetic(op: .add, a: Int.max, b: 1))
        checks.append(EngineCheck(name: "Too-big numbers give no answer instead of crashing",
                                  passed: tooBig == nil))

        return checks
    }

    private static func compare(_ name: String, _ got: [String], _ want: [String]) -> EngineCheck {
        EngineCheck(name: name, passed: got == want,
                    detail: got == want ? got.joined(separator: " · ") : "got \(got), expected \(want)")
    }
}

#Preview("Engine v2 · M1 check") {
    let checks = EngineV2Check.run()
    let failed = checks.filter { !$0.passed }.count
    NavigationStack {
        List(checks) { check in
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(check.name)
                    if !check.detail.isEmpty {
                        Text(check.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } icon: {
                Image(systemName: check.passed ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .foregroundStyle(check.passed ? .green : .red)
            }
        }
        .navigationTitle(failed == 0 ? "All \(checks.count) checks pass" : "\(failed) failed")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
