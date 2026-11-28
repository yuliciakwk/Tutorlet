import Foundation

// Engine v2: builds a bingo board from a part's own answers, so it always matches the questions.
// The board grows with the number of answers (3 × 3, 4 × 4 or 5 × 5), and about a quarter of its
// squares are decoys: wrong answers a student could easily get (a flipped sign, the wrong
// operation, off by one). Crossing out a square then means "I got this", and landing on a decoy
// shows a mistake.

nonisolated struct BingoBoard: Equatable {
    var size: Int                  // 3, 4 or 5 squares across
    var squares: [String]          // row by row; "FREE" in the middle of odd boards
    var decoys: [String]           // the wrong answers on the board, for the answer key
    var questions: [Int]           // the questions whose answers are on the board
    var coversEveryQuestion: Bool  // false when some answers didn't fit (too many, or too long)
}

nonisolated enum BingoBuilder {
    static let free = "FREE"
    static let longestAnswer = 8      // longer answers don't fit a square
    static let fewestAnswers = 6      // below this, no board

    // nil when the part has too few short answers for even a 3 × 3 board.
    // The same part always gets the same board, so both copies and any re-layout match.
    static func board(for part: PartContent) -> BingoBoard? {
        let candidates = realAnswers(in: part)
        let real = candidates.map(\.answer)
        guard real.count >= fewestAnswers else { return nil }
        // Math only: at least 3 in 4 answers must be numbers (an English part never gets a board).
        let numbers = real.filter { number($0) != nil }.count
        guard numbers * 4 >= real.count * 3 else { return nil }
        let pool = decoys(for: part, avoiding: Set(real))
        let questionCount = Paginator.keyAnswers(for: part).count

        // The biggest board the answers can fill, about a quarter decoys.
        for size in [5, 4, 3] {
            let squares = size % 2 == 1 ? size * size - 1 : size * size      // odd boards keep FREE
            let decoyCount = min(pool.count, squares / 4)
            let realCount = squares - decoyCount
            guard real.count >= realCount else { continue }

            let chosenDecoys = Array(pool.prefix(decoyCount))
            var picked = Array(real.prefix(realCount)) + chosenDecoys
            shuffle(&picked, seed: part.title)
            if size % 2 == 1 { picked.insert(free, at: picked.count / 2) }
            let questions = candidates.prefix(realCount).flatMap(\.questions).sorted()
            return BingoBoard(size: size, squares: picked, decoys: chosenDecoys, questions: questions,
                              coversEveryQuestion: questions.count == questionCount)
        }
        return nil
    }

    // Names the questions when not every answer is on the board, so a student who can't find
    // an answer knows it isn't meant to be there (rather than thinking it's wrong).
    static func instructions(for board: BingoBoard) -> String {
        let inARow = ["Three", "Four", "Five"][board.size - 3]
        let careful = board.decoys.isEmpty ? "" : " Careful: some squares are wrong answers!"
        let find = board.coversEveryQuestion
            ? "Cross out each answer as you find it."
            : "Cross out the answers to questions \(ranges(board.questions)) as you find them."
        return "\(find)\(careful) \(inARow) in a row wins."
    }

    // [1, 2, 3, 4, 7, 9, 10] → "1–4, 7 and 9–10"
    static func ranges(_ numbers: [Int]) -> String {
        var groups: [String] = []
        var start: Int?
        var previous: Int?
        for number in numbers + [Int.max] {
            if let first = start, let last = previous, number != last + 1 {
                groups.append(first == last ? "\(first)" : "\(first)–\(last)")
                start = number
            } else if start == nil {
                start = number
            }
            previous = number
        }
        guard groups.count > 1, let last = groups.popLast() else { return groups.first ?? "" }
        return groups.joined(separator: ", ") + " and " + last
    }

    // MARK: - Answers and decoys

    // Different short answers in question order, each with the questions that have it
    // (two questions with the same answer share one square).
    static func realAnswers(in part: PartContent) -> [(answer: String, questions: [Int])] {
        var result: [(answer: String, questions: [Int])] = []
        for key in Paginator.keyAnswers(for: part)
            where key.answer.count <= longestAnswer && key.answer != Paginator.answersVary {
            if let index = result.firstIndex(where: { $0.answer == key.answer }) {
                result[index].questions.append(key.number)
            } else {
                result.append((key.answer, [key.number]))
            }
        }
        return result
    }

    // Tempting wrong answers, worked out from the questions: first the classic mistake for each
    // sum, then a flipped sign, then off by one or ten. Taken in turns from each question so the
    // decoys are spread across the part. Never the same as a real answer.
    static func decoys(for part: PartContent, avoiding real: Set<String>) -> [String] {
        var perQuestion: [[Int]] = []
        for item in part.sections.flatMap(\.items) where item.isNumbered {
            guard let answer = MathEngine.answer(for: item), let value = number(answer),
                  abs(value) < 1_000_000 else { continue }
            var tries: [Int] = []
            if case .arithmetic(let sum) = item, abs(sum.a) < 1_000_000, abs(sum.b) < 1_000_000 {
                switch sum.op {
                case .add: tries += [sum.a - sum.b]                  // subtracted instead
                case .subtract: tries += [sum.a + sum.b, sum.b - sum.a]   // added, or the wrong way round
                case .multiply: tries += [sum.a + sum.b]             // added instead
                case .divide: tries += [sum.a - sum.b]
                }
            }
            tries += [-value, value + 1, value - 1, value + 10, value - 10]
            perQuestion.append(tries)
        }

        var seen = real
        var result: [String] = []
        var round = 0
        while perQuestion.contains(where: { round < $0.count }) {
            for tries in perQuestion where round < tries.count {
                let text = MathEngine.format(tries[round])
                if text.count <= longestAnswer, seen.insert(text).inserted { result.append(text) }
            }
            round += 1
        }
        return result
    }

    // "1,634" → 1634, "-8" → -8; nil for anything that isn't a whole number ("3 R 2", "-7°").
    static func number(_ text: String) -> Int? {
        Int(text.replacingOccurrences(of: ",", with: ""))
    }

    // Mixed up with a seed made from the part's title: looks random, but never changes.
    static func shuffle(_ squares: inout [String], seed text: String) {
        var seed = text.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) }
        for index in stride(from: squares.count - 1, to: 0, by: -1) {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let other = Int((seed >> 33) % UInt64(index + 1))
            squares.swapAt(index, other)
        }
    }
}
