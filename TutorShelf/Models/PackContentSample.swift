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
            var detail = ""
            if let want, got != want {
                detail = "expected " + want
            } else if want == nil {
                detail = "not in the expected list"
            }
            checks.append(EngineCheck(name: question + " = " + got, passed: got == want, detail: detail))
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
        checks.append(compare("Writing lines capped at 6", lines.map { String($0) }, ["6"]))

        // 5. Saving and reading back gives the same content
        do {
            let saved = try JSONEncoder().encode(part)
            let reloaded = try JSONDecoder().decode(PartContent.self, from: saved)
            checks.append(EngineCheck(name: "Saves and reloads unchanged", passed: reloaded == part))
        } catch {
            checks.append(EngineCheck(name: "Saves and reloads unchanged", passed: false, detail: "\(error)"))
        }

        // 6. Number formatting and overflow
        let wholeNumbers: [Int] = [0, 999, 1000, -1_234_567]
        let formatted = wholeNumbers.map { MathEngine.format($0) }
        checks.append(compare("Number formatting", formatted, ["0", "999", "1,000", "-1,234,567"]))
        let tooBig = MathEngine.solve(Arithmetic(op: .add, a: Int.max, b: 1))
        checks.append(EngineCheck(name: "Too-big numbers give no answer instead of crashing",
                                  passed: tooBig == nil))

        // Characters: a Grade 4–7 student who likes animals or cute things gets the cute animals,
        // cozy animal packs take turns with animal friends, and other characters stay put.
        let cute = Mascots.match("Animals and cute things")
        let friends = Mascots.friends(main: "dog", interests: "animals, cute things", level: "Intermediate")
        let sporty = Mascots.friends(main: "soccer", interests: "soccer", level: "Intermediate")
        checks.append(EngineCheck(name: "Cute animals for an older kid who asks",
                                  passed: cute == "dog" && Mascots.asked(for: "bunny", in: "animals, cute things")
                                      && friends.first == "dog" && friends.contains("bunny") && friends.count >= 4
                                      && sporty == ["soccer"],
                                  detail: "\(cute ?? "none"), \(friends), \(sporty)"))
        // Trimming a long part drops an activity from the middle section, keeps the last
        // section, and renumbers the questions and answers to match.
        let long = PartContent(title: "T", minutes: 10, sections: [], designed: [
            DesignedBlock(html: "<div>A</div>", keep: true),
            DesignedBlock(html: #"<span class="k-num">1</span>"#),
            DesignedBlock(html: #"<span class="k-num">2</span>"#),
            DesignedBlock(html: "<div>B</div>", keep: true),
            DesignedBlock(html: #"<span class="k-num">3</span>"#)],
            answers: [DesignedAnswer(n: 1, answer: "a"), DesignedAnswer(n: 2, answer: "b"), DesignedAnswer(n: 3, answer: "c")])
        let short = long.droppingDesignedBlock()
        checks.append(EngineCheck(name: "Trimming keeps the last section and renumbers",
                                  passed: short?.designed?.count == 4
                                      && short?.designed?.last?.html == #"<span class="k-num">2</span>"#
                                      && short?.answers?.map(\.answer) == ["a", "c"],
                                  detail: "\(short?.designed?.map(\.html) ?? [])"))
        // A word problem whose number never appears on the page gets flagged in the answer key.
        let text = Paginator.pageText([DesignedBlock(html: "<p>Mole shares his berries on 4 plates.</p>")])
        let gone = Paginator.missingNumbers(check: "14 ÷ 4", pageText: text)
        let fine = Paginator.missingNumbers(check: "1,250 × 2", pageText: Paginator.pageText([DesignedBlock(html: "<b>1,250</b> coins")]))
        checks.append(EngineCheck(name: "Missing numbers in a question are flagged",
                                  passed: gone == ["14"] && fine.isEmpty, detail: "\(gone) \(fine)"))
        // A designed part cut off mid-reply keeps its whole blocks.
        let cut = JSONRepair.closeTruncated(#"{"title":"T","blocks":[{"html":"<p>a</p>"},{"html":"<p>b"#)
        checks.append(EngineCheck(name: "Cut-off reply keeps whole blocks",
                                  passed: cut == #"{"title":"T","blocks":[{"html":"<p>a</p>"}]}"#, detail: cut ?? "nil"))
        return checks + runM6()
    }

    // MARK: - M6: decimals, fractions, "fraction of", rounding and word-problem checks

    // One broken item on purpose: "1/0" isn't a fraction. 1 ÷ 3 and 1 ÷ 7 never end, so their
    // answers show the repeating digits; with "places" the answer is rounded instead.
    static let m6JSON = """
    {
      "title": "Decimals and Fractions",
      "minutes": 12,
      "sections": [
        {
          "heading": "Work it out",
          "items": [
            { "type": "decimal", "op": "+", "a": "2.5", "b": "1.3" },
            { "type": "decimal", "op": "-", "a": "4.2", "b": "1.75" },
            { "type": "decimal", "op": "×", "a": 0.6, "b": 0.5 },
            { "type": "decimal", "op": "÷", "a": "7.5", "b": "2.5" },
            { "type": "decimal", "op": "÷", "a": "1", "b": "3" },
            { "type": "decimal", "op": "÷", "a": "1", "b": "3", "places": 2 },
            { "type": "decimal", "op": "÷", "a": "1", "b": "7" },
            { "type": "decimal", "op": "÷", "a": "2", "b": "3", "places": 1 },
            { "type": "decimal", "op": "÷", "a": "1", "b": "6" },
            { "type": "fraction", "op": "+", "a": "1/2", "b": "1/4" },
            { "type": "fraction", "op": "-", "a": "2/3", "b": "1/6" },
            { "type": "fraction", "op": "×", "a": "3/4", "b": "2/3" },
            { "type": "fraction", "op": "÷", "a": "1/2", "b": "1/4" },
            { "type": "fraction", "op": "+", "a": "3/4", "b": "3/4" },
            { "type": "fraction", "op": "+", "a": "1 1/2", "b": "1/0" },
            { "type": "fractionOf", "fraction": "1/4", "of": 12 },
            { "type": "fractionOf", "fraction": "2/3", "of": 10 },
            { "type": "round", "value": "4682", "to": 100 },
            { "type": "round", "value": "3.14159", "to": "0.01" },
            { "type": "round", "value": 2.5, "to": 1 },
            { "type": "round", "value": "1250", "to": 1000 }
          ]
        },
        {
          "heading": "Problems",
          "items": [
            { "type": "word", "prompt": "A gem is worth 4,000 coins. What are 100 gems worth?", "answer": "400,000 coins", "check": "4000 × 100" },
            { "type": "word", "prompt": "A pit stop takes 12 seconds. How long do 9 pit stops take?", "answer": "106 seconds", "check": "12 × 9" }
          ]
        }
      ]
    }
    """

    static func runM6() -> [EngineCheck] {
        let part: PartContent
        do {
            part = try JSONDecoder().decode(PartContent.self, from: Data(m6JSON.utf8))
        } catch {
            return [EngineCheck(name: "M6 sample decodes", passed: false, detail: "\(error)")]
        }
        var checks = [EngineCheck(name: "M6 sample decodes", passed: true)]
        let items = part.sections.flatMap(\.items)
        checks.append(EngineCheck(name: "M6: broken items skipped", passed: items.count == 22,
                                  detail: "kept \(items.count) of 23, expected 22"))

        // Worked out by hand, in order.
        let oneThird = barred("0.", "3") + " (about 0.33)"
        let oneSeventh = barred("0.", "142857") + " (about 0.14)"
        let oneSixth = barred("0.1", "6") + " (about 0.17)"
        let expected: [String] = ["3.8", "2.45", "0.3", "3",
                        oneThird, "0.33",
                        oneSeventh, "0.7",
                        oneSixth,
                        "3/4", "1/2", "1/2", "2", "1 1/2",
                        "3", "6 2/3",
                        "4,700", "3.14", "3", "1,000",
                        "400,000 coins", "106 seconds"]
        let got = items.map { MathEngine.answer(for: $0) ?? "no answer" }
        checks.append(compare("M6 answers", got, expected))

        // The first word problem is right; the second is wrong on purpose (12 × 9 is 108).
        let flags = items.compactMap { item -> String? in
            if case .word(let word) = item { return MathEngine.checkFailure(word) ?? "ok" }
            return nil
        }
        checks.append(compare("M6: a wrong word-problem answer is flagged", flags, ["ok", "108"]))
        var sums: [String] = []
        for expression in ["2 + 3 × 4", "-3 + 12 × 2", "45 ÷ 5 - 2", "1.5 × 4", "-3 × (4 - 9)", "(2 + 3) × (10 - 4)"] {
            if let value = MathEngine.evaluate(expression) {
                sums.append(MathEngine.format(value))
            } else {
                sums.append("nil")
            }
        }
        checks.append(compare("M6: check sums", sums, ["14", "21", "7", "6", "15", "30"]))

        // Area model: split by place value, and the key lists the cells row by row as they sit
        // in the grid (top row 10 × 30, 10 × 2, then 4 × 30, 4 × 2).
        let area = AreaModel(a: 32, b: 14, prompt: "")
        checks.append(compare("Area model 32 × 14", [MathEngine.solve(area)], ["448 (300 + 20 + 120 + 8)"]))
        let split = [345, 305, 7].map { number in
            MathEngine.placeValueParts(number).map { String($0) }.joined(separator: " + ")
        }
        checks.append(compare("Place-value parts", split, ["300 + 40 + 5", "300 + 5", "7"]))

        // The designed sample: blocks, answers and checks come through.
        let designedSample = PartContent.designedSample
        checks.append(compare("Designed part decodes",
                              ["\(designedSample?.designed?.count ?? 0) blocks", "\(designedSample?.answers?.count ?? 0) answers",
                               "\(designedSample.map { Paginator.keyAnswers(for: $0).filter { $0.answer.contains("⚠") }.count } ?? -1) flagged"],
                              ["8 blocks", "6 answers", "0 flagged"]))
        let unsafe = DesignSanitizer.clean(##"<div onclick="x()">Hi<script>bad()</script><img src="http://a.b/c.png"><svg><use href="#star"/></svg></div>"##)
        checks.append(compare("Designed HTML is cleaned", [unsafe], [##"<div>Hi<svg><use href="#star"/></svg></div>"##]))

        // A plain sum written as a fill-in becomes a real sum with a box.
        let fillSum = try? JSONDecoder().decode(ContentItem.self, from: Data(#"{ "type": "fill", "text": "24 × 30 = ___", "answer": "720" }"#.utf8))
        var converted = "not a sum"
        if case .arithmetic(let sum)? = fillSum { converted = "\(sum.a) \(sum.op.rawValue) \(sum.b)" }
        checks.append(compare("Fill-in sum becomes a sum", [converted], ["24 × 30"]))

        // Layout needs read from the profile.
        let needs = StudentNeeds(learningStyle: "Easily distracted, Likes clear steps", notes: "Has dyslexia; reads slowly")
        let calm = StudentNeeds(learningStyle: "Loves games, Competitive", notes: "")
        let nervous = StudentNeeds(learningStyle: "Gets anxious with tests", notes: "")
        checks.append(compare("Profile needs",
                              ["\(needs.roomy) \(needs.reading) \(needs.anxious)", "\(calm.roomy) \(calm.reading) \(calm.anxious)",
                               "\(nervous.anxious)"],
                              ["true true false", "false false false", "true"]))

        // Saving and reading back keeps every new item the same.
        if let saved = try? JSONEncoder().encode(part),
           let reloaded = try? JSONDecoder().decode(PartContent.self, from: saved) {
            checks.append(EngineCheck(name: "M6: saves and reloads unchanged", passed: reloaded == part))
        } else {
            checks.append(EngineCheck(name: "M6: saves and reloads unchanged", passed: false))
        }
        return checks
    }

    // "0.", "3" → "0.3̅": the repeat bar after each repeating digit, as MathEngine writes it.
    private static func barred(_ start: String, _ repeating: String) -> String {
        var text = start
        for digit in repeating {
            text.append(digit)
            text.append("\u{0305}")
        }
        return text
    }

    private static func compare(_ name: String, _ got: [String], _ want: [String]) -> EngineCheck {
        let detail = got == want
            ? got.joined(separator: " · ")
            : "got " + got.joined(separator: ", ") + "; expected " + want.joined(separator: ", ")
        return EngineCheck(name: name, passed: got == want, detail: detail)
    }
}

// The checks as a list, for the preview below.
struct EngineCheckList: View {
    let checks: [EngineCheck] = EngineV2Check.run()

    var title: String {
        let failed = checks.filter { !$0.passed }.count
        return failed == 0 ? "All \(checks.count) checks pass" : "\(failed) failed"
    }

    var body: some View {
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
                        .foregroundStyle(check.passed ? Color.green : Color.red)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

#Preview("Engine v2 · M1 and M6 checks") {
    EngineCheckList()
}
#endif
