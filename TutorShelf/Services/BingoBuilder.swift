import Foundation

// Engine v2: builds a bingo board from a part's own answers, so it always matches the questions.
// The student works through the part and crosses out each answer on the board.
nonisolated enum BingoBuilder {
    static let squares = 8            // around a FREE middle square: a 3 × 3 board
    static let longestAnswer = 8      // longer answers don't fit a square

    // Eight different short answers in a mixed-up order, with FREE in the middle.
    // The order is the same every time the pack is laid out, so both copies and any
    // re-layout match. nil when the part has fewer than 8 answers that fit.
    static func board(for part: PartContent) -> [String]? {
        var seen: Set<String> = []
        var answers: [String] = []
        for key in Paginator.keyAnswers(for: part) {
            let answer = key.answer
            guard answer.count <= longestAnswer, answer != Paginator.answersVary,
                  seen.insert(answer).inserted else { continue }
            answers.append(answer)
        }
        guard answers.count >= squares else { return nil }

        var picked = Array(answers.prefix(squares))
        // Shuffle with a seed made from the part's title: mixed up, but never random.
        var seed = part.title.unicodeScalars.reduce(UInt64(7)) { $0 &* 31 &+ UInt64($1.value) }
        for index in stride(from: picked.count - 1, to: 0, by: -1) {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let other = Int((seed >> 33) % UInt64(index + 1))
            picked.swapAt(index, other)
        }
        picked.insert("FREE", at: 4)
        return picked
    }
}
