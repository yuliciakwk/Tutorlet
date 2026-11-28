import Foundation

// Engine v2: what the profile says about how the pages should be laid out, read from the
// learning style chips and the tutor's notes. Shapes both the sizes (BlockMetrics) and what
// Claude is asked to write.
nonisolated struct StudentNeeds: Equatable {
    var roomy = false      // easily distracted or needs short tasks: fewer questions, more space
    var reading = false    // reading needs (dyslexia, low vision…): bigger, more spaced-out text
    var anxious = false    // gets anxious with tests: no clock, no score out of N

    static let roomyWords = ["easily distracted", "distracted", "needs short tasks", "short tasks", "adhd",
                             "attention span", "trouble focusing", "hard to focus", "struggles to focus",
                             "loses focus", "short attention"]
    static let readingWords = ["dyslexi", "reading difficult", "reading disorder", "struggles with reading",
                               "struggles to read", "slow reader", "reads slowly", "reading support",
                               "low vision", "visual impair", "vision impair", "large print", "bigger text",
                               "irlen", "processing speed", "decoding"]
    static let anxiousWords = ["anxious", "anxiety", "test stress"]

    init(learningStyle: String, notes: String) {
        let text = (learningStyle + " " + notes).lowercased()
        roomy = Self.roomyWords.contains { text.contains($0) }
        reading = Self.readingWords.contains { text.contains($0) }
        anxious = Self.anxiousWords.contains { text.contains($0) }
    }

    init() {}

    // Extra lines for the content request, so the questions match the layout.
    var requestLines: String {
        var lines: [String] = []
        if roomy {
            lines.append("Roomy pages: this student is easily distracted or needs short tasks. Write about 4–6 items per page (not 6–10), one short instruction per question, and one kind of task per section.")
        }
        if reading {
            lines.append("Reading support: this student has reading needs (see the notes). Keep every prompt to one short sentence in plain, everyday words, no idioms or tricky vocabulary, and put the key word first. Use few long word problems unless reading is the lesson's focus; pictures and fill-in rows are better.")
        }
        if anxious {
            lines.append("Calm pages: no timers, no \"beat the clock\" and no BOSS wording.")
        }
        return lines.isEmpty ? "" : "\n\nLAYOUT NEEDS (the app has already set the page sizes for these)\n" + lines.joined(separator: "\n")
    }
}

extension BlockMetrics {
    // Roomy: more space between questions and sections, bigger work boxes, and pages never
    // shrunk to fit. Reading: bigger text with more line spacing, never shrunk either.
    nonisolated mutating func apply(_ needs: StudentNeeds) {
        if needs.roomy {
            gap += 6; sectionSpace += 8
            workSmall *= 1.2; workMedium *= 1.2; workLarge *= 1.2
            maxExtraGap = 90
            tightGap = gap - 2
            squeezeScales = []
        }
        if needs.reading {
            fontSize += 2; lineHeight += 6
            smallSize += 1.5; smallLine += 4
            headingSize += 1; headingLine += 3
            sumSize += 2; sumRowHeight += 6; verticalSumHeight += 10
            answerBoxHeight += 4; chipHeight += 4; chipRowGap += 2
            fillLine += 6; writingLine += 6
            letterWidth += 0.05; boldLetterWidth += 0.05
            squeezeScales = []
        }
        style.roomy = needs.roomy
        style.reading = needs.reading
    }
}
