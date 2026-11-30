import Foundation

// Engine v2 layout. Turns a part's content into blocks with known heights,
// then places them on 612 × 792 pages before anything is drawn.
// A block that won't fit goes to the next page, so there's no measuring and fixing afterwards.

// Every size used on a page, in points. BlockRenderer passes these to blocks.css as
// CSS variables, so the heights worked out here are the heights that get drawn.
nonisolated struct BlockMetrics: Equatable {
    // Page
    var pageWidth = 612.0
    var pageHeight = 792.0
    var marginTop = 40.0
    var marginSide = 28.0             // under half an inch, still safe for home printers
    var marginBottom = 24.0
    var footerHeight = 22.0
    var gap = 12.0                    // space between blocks
    var sectionSpace = 10.0           // extra space above every section heading, so sections stand apart
    var numberWidth = 24.0            // the "1." column

    // Text
    var fontSize = 12.0, lineHeight = 18.0
    var smallSize = 10.0, smallLine = 14.0
    var titleSize = 20.0, titleLine = 26.0
    var headingSize = 14.0, headingLine = 20.0
    var sumSize = 13.0                // one size up from the text, so sums are easy to read but match

    // Fixed-size parts
    var nameDateHeight = 24.0
    var answerBoxWidth = 120.0
    var answerBoxHeight = 28.0
    var sumRowHeight = 30.0           // one row of inline sums: 24 + 17 = ☐
    var verticalSumHeight = 80.0      // one row of column sums
    var inlineSumsPerRow = 2
    var verticalSumsPerRow = 4
    var chipHeight = 26.0
    var chipGap = 10.0
    var chipRowGap = 6.0
    var fillLine = 24.0               // taller lines leave room to write in the blank
    var writingLine = 26.0
    var workSmall = 60.0, workMedium = 110.0, workLarge = 170.0
    var scoreStripHeight = 36.0
    var keyColumns = 3                // answers per row in the answer key
    var numberLineHeight = 44.0       // the drawn number line
    var tenFrameHeight = 54.0         // a 2 × 5 frame of 26pt squares
    var barModelHeight = 62.0         // two rows of bars
    var areaCellHeight = 40.0         // area model: each row of cells
    var bingoCell = 46.0              // bingo board: each square this tall, 6pt apart

    // Filling empty space (see Paginator.fill)
    var maxWorkGrowth = 100.0         // a work box can get this much taller
    var maxExtraLines = 3             // writing gets up to this many extra lines
    var maxExtraGap = 48.0            // then questions spread apart by up to this much
    var comfortableGap = 18.0         // beyond this, spare room becomes a "Working space" box instead
    var bandHeight = 92.0             // game and cozy: the coloured band at the top of a part
    var designedGrowth = 48.0         // how much a designed piece with no growing spaces can stretch
    var tightGap = 7.0                // spacing when squeezing a part onto fewer pages
    var squeezeScales = [0.94, 0.88]  // how far a squeezed page may shrink, gentlest first
    var sparsePage = 0.6              // a last page less full than this gets squeezed or trimmed
    var bottomAir = 8.0               // never fill right up to the footer

    // Estimates, used only when a block wasn't measured (for example in a test without a web view).
    // Average letter width as a share of the font size.
    var letterWidth = 0.5
    var boldLetterWidth = 0.55

    // Real heights from BlockMeasurer, keyed by BlockRenderer.measureKey. When a block is in
    // here, its measured height is used instead of the estimate below.
    var measured: [String: Double] = [:]

    // The look (skin, colours, icons). Kept with the sizes because the measured heights
    // depend on it (fonts, the game header band).
    var style = PageStyle.plain

    static let standard = BlockMetrics()

    // Sizes by age: Primary gets bigger text, boxes and writing lines; Secondary is smaller
    // and denser. Intermediate is the standard.
    static func forLevel(_ level: String) -> BlockMetrics {
        var m = BlockMetrics()
        switch level {
        case "Primary":
            m.fontSize = 14; m.lineHeight = 21
            m.smallSize = 11; m.smallLine = 15
            m.titleSize = 24; m.titleLine = 30
            m.headingSize = 16; m.headingLine = 22
            m.sumSize = 15; m.sumRowHeight = 38
            m.numberWidth = 28; m.gap = 14; m.sectionSpace = 12
            m.nameDateHeight = 28
            m.answerBoxWidth = 130; m.answerBoxHeight = 34
            m.chipHeight = 30; m.fillLine = 28; m.writingLine = 32
            m.workSmall = 70; m.workMedium = 130; m.workLarge = 190
            m.bingoCell = 52
        case "Secondary":
            m.fontSize = 11; m.lineHeight = 16
            m.smallSize = 9.5; m.smallLine = 13
            m.titleSize = 18; m.titleLine = 24
            m.headingSize = 13; m.headingLine = 18
            m.sumSize = 12; m.sumRowHeight = 28
            m.gap = 10; m.sectionSpace = 8
            m.answerBoxHeight = 26
            m.fillLine = 22; m.writingLine = 24
            m.workSmall = 54; m.workMedium = 96; m.workLarge = 150
        default:
            break
        }
        return m
    }

    var contentWidth: Double { pageWidth - 2 * marginSide }
    var contentHeight: Double { pageHeight - marginTop - marginBottom - footerHeight }
    var bodyWidth: Double { contentWidth - numberWidth }

    // How many lines a piece of text takes at a given width.
    func lines(_ text: String, width: Double, size: Double? = nil, bold: Bool = false) -> Int {
        let perLetter = (size ?? fontSize) * (bold ? boldLetterWidth : letterWidth)
        let usable = width * 0.95     // lines end early, because words aren't split
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { max(1, Int((Double($0.count) * perLetter / usable).rounded(.up))) }
            .reduce(0, +)
    }

    func textWidth(_ text: String, size: Double? = nil) -> Double {
        Double(text.count) * (size ?? fontSize) * letterWidth
    }

    // The labels along the top, then the rows of cells.
    func areaModelHeight(rows: Int) -> Double {
        18 + Double(rows) * areaCellHeight + 2
    }

    func workHeight(_ work: WordProblem.WorkSpace) -> Double {
        switch work {
        case .small: return workSmall
        case .medium: return workMedium
        case .large: return workLarge
        }
    }

    // MARK: - Block heights (each matches its rules in blocks.css)

    func height(of kind: PageBlock.Kind) -> Double {
        if let key = BlockRenderer.measureKey(kind, metrics: self), let real = measured[key] {
            return real
        }
        switch kind {
        case .header(let title, _, _):
            // Game and cozy: a band across the top of the page, from the paper's top edge (the
            // page has no top margin then, so the band counts minus that margin).
            if style.banded { return bandHeight - marginTop }
            return plainHeaderHeight(title)
        case .continued:
            return smallLine + 6 + 1
        case .nameDate:
            return nameDateHeight
        case .lesson(let lesson):
            let inner = contentWidth - 2 * 12 - 3          // padding and borders
            var height = 3 + 20 + smallLine + 4 + text(lesson.text, width: inner)
            if let example = lesson.example {
                height += 6 + text("Example: " + example, width: inner)
            }
            return height
        case .sectionBar(let heading, let instructions, _):
            var height = sectionSpace + Double(lines(heading, width: contentWidth, size: headingSize, bold: true)) * headingLine + 4 + 1
            if let instructions {
                height += 2 + Double(lines(instructions, width: contentWidth, size: smallSize)) * smallLine
            }
            return height
        case .sums(_, let layout):
            return layout == .inline ? sumRowHeight : verticalSumHeight
        case .question(_, let item):
            return questionHeight(item)
        case .tip(let tip):
            return 16 + text("Tip: " + tip.text, width: contentWidth - 3 - 20)
        case .scoreStrip:
            return scoreStripHeight
        case .bingo(let board):
            // The line above it, then the squares. (Measured too, in case the line wraps.)
            return smallLine + 6 + Double(board.size) * bingoCell + Double(board.size - 1) * 6
        case .certificate, .cover:
            return contentHeight
        case .keyHeader:
            return plainHeaderHeight("Answer key")
        case .keyRow(let answers):
            return answers.map(keyCellHeight).max() ?? lineHeight
        case .keyNote(let note):
            return Double(lines(note, width: contentWidth, size: smallSize)) * smallLine
        case .scratch(let height):
            return height
        case .workSums:
            return workSumHeight
        case .designed(let block):
            // Only used if measuring failed: a rough guess from the amount of text.
            let words = block.html.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression).count
            return Double(max(1, words / 90)) * lineHeight + 24 + Double(block.grow) * 80
        }
    }

    // One answer in the key, measured on its own at the key's column width.
    func keyCellHeight(_ answer: KeyAnswer) -> Double {
        if let real = measured[BlockRenderer.keyCellKey(answer)] { return real }
        let columns = Double(keyColumns)
        let column = (contentWidth - 16 * (columns - 1)) / columns - numberWidth
        return Double(lines(answer.answer, width: column)) * lineHeight
    }

    private func questionHeight(_ item: ContentItem) -> Double {
        switch item {
        case .short(let x):
            return max(text(x.prompt, width: bodyWidth - answerBoxWidth - 10), answerBoxHeight)
        case .choice(let x):
            let rows = Double(chipRows(x.options))
            return text(x.prompt, width: bodyWidth) + 6 + rows * chipHeight + (rows - 1) * chipRowGap
        case .fill(let x):
            return Double(lines(BlockRenderer.blankAsLetters(x.text), width: bodyWidth)) * fillLine
        case .word(let x):
            return text(x.prompt, width: bodyWidth) + 6 + workHeight(x.work) + 6 + answerBoxHeight
        case .written(let x):
            return text(x.prompt, width: bodyWidth) + Double(x.lines) * writingLine
        case .arithmetic:
            return sumRowHeight
        case .numberLine(let x):
            // The line, then an answer box when the question asks where a jump lands.
            return text(x.prompt, width: bodyWidth) + 6 + numberLineHeight + (x.start != nil ? 6 + answerBoxHeight : 0)
        case .tenFrame(let x):
            return text(x.prompt, width: bodyWidth) + 6 + max(tenFrameHeight, answerBoxHeight)
        case .barModel(let x):
            return text(x.prompt, width: bodyWidth) + 6 + max(barModelHeight, answerBoxHeight)
        case .round(let x):
            return max(text(x.prompt, width: bodyWidth - answerBoxWidth - 10), answerBoxHeight)
        case .areaModel(let x):
            return text(x.prompt, width: bodyWidth) + 6 + max(areaModelHeight(rows: x.rows.count), answerBoxHeight)
        case .decimal(let x):
            if let prompt = x.prompt {     // written out, with places: a row like a short answer
                return max(text(prompt, width: bodyWidth - answerBoxWidth - 10), answerBoxHeight)
            }
            return sumRowHeight
        case .fraction, .fractionOf:
            return sumRowHeight       // drawn in rows of sums
        case .tip:
            return 0                  // tips are their own block
        }
    }

    // MARK: - Stretchy blocks: word problems (work box) and writing (lines)

    // How much a block can give up when space is tight: work boxes down to about half
    // (never below small), writing down to 2 lines.
    func shrinkRoom(_ kind: PageBlock.Kind) -> Double {
        switch kind {
        case .question(_, .word(let x)):
            let full = workHeight(x.work)
            return full - max(workSmall, full * 0.55)
        case .question(_, .written(let x)):
            return Double(max(x.lines - 2, 0)) * writingLine
        default:
            return 0
        }
    }

    // title, 4 gap, minutes line, 8 padding, 2 border
    func plainHeaderHeight(_ title: String) -> Double {
        Double(lines(title, width: contentWidth, size: titleSize, bold: true)) * titleLine + 4 + smallLine + 8 + 2
    }

    // A row of hard sums: the sum, its work box, then the answer box.
    var workSumHeight: Double { lineHeight + 6 + workSmall + 6 + answerBoxHeight }

    // How much a block can take when there's space to spare.
    func growRoom(_ kind: PageBlock.Kind) -> Double {
        switch kind {
        case .question(_, .word), .workSums: return maxWorkGrowth
        // Designed pieces: their writing lines and boxes grow; every other piece (except headings)
        // can grow a little too, which stretches its cards (see .blk-dz in toolkit.css).
        case .designed(let block) where block.keep: return 0
        case .designed(let block) where block.grow > 0: return maxWorkGrowth * Double(min(block.grow, 2))
        case .designed: return designedGrowth
        case .question(_, .written): return Double(maxExtraLines) * writingLine
        default: return 0
        }
    }

    private func text(_ text: String, width: Double) -> Double {
        Double(lines(text, width: width)) * lineHeight
    }

    // How many rows the "circle one" chips wrap onto.
    func chipRows(_ options: [String]) -> Int {
        var rows = 1
        var x = 0.0
        for option in options {
            let width = min(textWidth(option) + 22, bodyWidth)   // 20 padding + 2 border
            if x > 0 && x + chipGap + width > bodyWidth {
                rows += 1
                x = width
            } else {
                x += (x > 0 ? chipGap : 0) + width
            }
        }
        return rows
    }
}

// MARK: - Blocks and pages

// What the title page shows, from the approved plan.
nonisolated struct CoverInfo: Equatable {
    nonisolated struct Part: Equatable {
        var label: String          // "Part 1", "Level 1"
        var title: String
        var minutes: Int?
        var summary: String?
    }
    var title: String
    var subtitle: String?
    var parts: [Part]
    var buildingOn: String?        // "Building on last time", when the plan has it
    var gradeLine: String? = nil   // "Grade 5 Math"
    var tagline: String? = nil     // "Basics first, big ninja brain!"
    var highlight: String? = nil   // the "NEW THIS WEEK" pill
    var nameLabel: String? = nil   // "Ninja name" (default "Name")
    var planHeading: String? = nil // "My belt chart" (default "Today's plan")
    var cheer: String? = nil       // the encouraging line at the bottom

    var totalMinutes: Int { parts.compactMap(\.minutes).reduce(0, +) }
}

nonisolated struct KeyAnswer: Equatable {
    var number: Int
    var answer: String
}

// One item in a row of sums: whole-number sums, decimals, fractions and "1/4 of 12".
nonisolated struct NumberedSum: Equatable {
    var number: Int
    var expression: String         // as printed, without "="
    var sum: Arithmetic? = nil     // whole-number sums only, for the column layout
}

nonisolated struct PageBlock: Equatable {
    nonisolated enum Kind: Equatable {
        case header(title: String, minutes: Int, number: Int)   // first page of a part
        case continued(title: String)                  // later pages of a part
        case nameDate
        case lesson(QuickLesson)
        case sectionBar(heading: String, instructions: String?, tone: Int)   // tone: colour slot 1–4
        case sums([NumberedSum], layout: Arithmetic.Layout)   // one row of sums
        case question(number: Int, item: ContentItem)
        case tip(TipBox)
        case scoreStrip(questions: Int)
        case bingo(BingoBoard)                         // one line, then the board (3 × 3 or 5 × 5)
        case certificate(title: String, packTitle: String, tutor: String)   // a page of its own
        case cover(CoverInfo)                                                // the title page, a page of its own
        case keyHeader(packTitle: String)              // first answer-key page
        case keyRow([KeyAnswer])                       // answers side by side (keyColumns)
        case keyNote(String)                           // a line under a part's answers, like the bingo decoys
        case scratch(height: Double)                   // "Working space" at the bottom of a page with room to spare
        case workSums([NumberedSum])                   // hard sums (long division…): side by side, each with a work box
        case designed(DesignedBlock)                   // a piece Claude designed (measured; never split)
    }

    var kind: Kind
    var height: Double
    // Added to (or, when negative, taken from) the work box or writing lines.
    // Already counted in `height`. Writing changes by whole lines.
    var stretch = 0.0

    init(_ kind: Kind, metrics: BlockMetrics) {
        self.kind = kind
        self.height = metrics.height(of: kind)
    }

    var isWriting: Bool {
        if case .question(_, .written) = kind { return true } else { return false }
    }

    // Section headings (and designed pieces marked "keep") stay on the same page as what follows.
    var keepsWithNext: Bool {
        switch kind {
        case .sectionBar: return true
        case .designed(let block): return block.keep
        default: return false
        }
    }

    // Blocks that can move to the next page with the score strip (not the top of a page).
    var canCarry: Bool {
        switch kind {
        case .sectionBar, .sums, .workSums, .question, .tip, .bingo, .designed: return true
        default: return false
        }
    }

    func canGrow(metrics: BlockMetrics) -> Bool {
        metrics.growRoom(kind) - stretch >= (isWriting ? metrics.writingLine : 1)
    }

    // Grows the block by up to `amount` (or shrinks it, if negative), within its limits.
    // Returns how much its height really changed.
    @discardableResult
    mutating func stretch(by amount: Double, metrics: BlockMetrics) -> Double {
        var target = min(max(stretch + amount, -metrics.shrinkRoom(kind)), metrics.growRoom(kind))
        if isWriting {
            target = (target / metrics.writingLine).rounded(.down) * metrics.writingLine
        }
        let change = target - stretch
        stretch = target
        height += change
        return change
    }
}

nonisolated struct LaidOutPage: Equatable {
    var partTitle: String
    var gap: Double                // space between blocks
    var blocks: [PageBlock] = []
    var usedHeight = 0.0
    var scale = 1.0                // below 1 when a squeezed page is drawn slightly smaller
    var extraSpace = 0.0           // added above each block where spreadsAbove is true
    var isAnswerKey = false
    var part = 0                   // which part the page belongs to (1, 2, …); 0 for the title page and key

    // Where extra space may go when a page is spread out: above questions and section headings
    // in the middle of the page. Not between the title, name/date and lesson at the top, not
    // between a heading and its first question, and not above the score strip (it sits at the bottom).
    func spreadsAbove(_ index: Int) -> Bool {
        guard index > 0 else { return false }
        func isTop(_ kind: PageBlock.Kind) -> Bool {
            switch kind {
            case .header, .continued, .nameDate, .lesson, .keyHeader: return true
            default: return false
            }
        }
        let block = blocks[index].kind
        let above = blocks[index - 1].kind
        if isTop(block) || isTop(above) { return false }
        if case .scoreStrip = block { return false }
        if blocks[index - 1].keepsWithNext { return false }
        return true
    }

    // Anything other than a "continued" header
    var hasContent: Bool {
        blocks.contains { if case .continued = $0.kind { return false } else { return true } }
    }

    func height(adding extra: Double) -> Double {
        usedHeight + (blocks.isEmpty ? 0 : gap) + extra
    }

    mutating func add(_ block: PageBlock) {
        usedHeight = height(adding: block.height)
        blocks.append(block)
    }

    mutating func removeLast() -> PageBlock {
        let block = blocks.removeLast()
        usedHeight -= block.height + (blocks.isEmpty ? 0 : gap)
        return block
    }
}

nonisolated struct PackLayout: Equatable {
    var pages: [LaidOutPage]
    var parts: [PartContent]       // the content as laid out, after any trimming: save this one
    var trimmedItems: Int          // questions dropped so a part fits its pages
    var keyPages: [LaidOutPage]    // the answer key, for the tutor copy only
}

// MARK: - Paginator

nonisolated enum Paginator {

    static func layout(parts: [PartContent], metrics: BlockMetrics = .standard,
                       packTitle: String = "", partLabel: String = "Part",
                       certificate: String? = nil, tutorName: String = "",
                       cover: CoverInfo? = nil) -> PackLayout {
        var pages: [LaidOutPage] = []
        var finalParts: [PartContent] = []
        var trimmed = 0

        for (partIndex, part) in parts.enumerated() {
            var content = part
            var built = blocks(for: content, number: partIndex + 1, metrics: metrics)

            // Each part starts a new page, and pages are filled from the top.
            var partPages = paginate(built.blocks, partTitle: part.title, metrics: metrics)

            // A mostly empty last page (a few leftover questions, or just the score strip):
            // first try squeezing the part onto one page fewer.
            if isSparse(partPages, metrics: metrics) {
                let target = partPages.count
                if let squeezed = squeeze(built.blocks, partTitle: part.title, fewerThan: target, metrics: metrics) {
                    partPages = squeezed
                } else {
                    // Still too long: drop a few questions (at most 1 in 4) from the longest
                    // section until it fits. Claude wrote more than the pages it was asked for.
                    var shorter = content
                    let limit = max(1, content.drawnItemCount / 4)
                    for dropped in 1...limit {
                        guard let next = shorter.droppingOneItem() else { break }
                        shorter = next
                        let attempt = blocks(for: shorter, number: partIndex + 1, metrics: metrics)
                        if let squeezed = squeeze(attempt.blocks, partTitle: part.title, fewerThan: target, metrics: metrics) {
                            partPages = squeezed
                            content = shorter
                            built = attempt
                            trimmed += dropped
                            break
                        }
                    }
                }
            }

            // Every part that runs over more than one page gets the page breaks that leave the
            // smallest gaps, so no page is nearly empty or spread thin.
            // (Squeezed parts are already tight, so they're left as they are.)
            if partPages.count > 1, partPages.allSatisfy({ $0.scale == 1 }),
               let even = balance(built.blocks, partTitle: part.title, pages: partPages.count, metrics: metrics) {
                partPages = even
            }

            for index in partPages.indices where partPages[index].scale == 1 {
                fill(&partPages[index], metrics: metrics)
            }
            for index in partPages.indices { partPages[index].part = partIndex + 1 }
            pages += partPages
            finalParts.append(content)
        }
        let key = answerKey(for: finalParts, packTitle: packTitle, partLabel: partLabel, metrics: metrics)
        // The title page comes first in both copies.
        if let cover {
            var page = LaidOutPage(partTitle: cover.title, gap: metrics.gap)
            page.add(PageBlock(.cover(cover), metrics: metrics))
            pages.insert(page, at: 0)
        }

        // The certificate, when the plan has one, is the last page of both copies.
        if let certificate, !certificate.isEmpty {
            var page = LaidOutPage(partTitle: "Certificate", gap: metrics.gap)
            page.add(PageBlock(.certificate(title: certificate, packTitle: packTitle, tutor: tutorName), metrics: metrics))
            pages.append(page)
        }
        return PackLayout(pages: pages, parts: finalParts, trimmedItems: trimmed, keyPages: key)
    }

    // MARK: - Answer key

    // Built from the parts as laid out (after any trimming), so it always matches the pages.
    // Not spread out like question pages: a key reads best compact.
    static func answerKey(for parts: [PartContent], packTitle: String, partLabel: String,
                          metrics: BlockMetrics) -> [LaidOutPage] {
        var blocks = [PageBlock(.keyHeader(packTitle: packTitle), metrics: metrics)]
        for (index, part) in parts.enumerated() {
            let answers = keyAnswers(for: part)
            guard !answers.isEmpty else { continue }
            blocks.append(PageBlock(.sectionBar(heading: "\(partLabel) \(index + 1) · \(part.title)", instructions: nil,
                                                tone: index % 4 + 1),
                                    metrics: metrics))
            let perRow = metrics.keyColumns
            for start in stride(from: 0, to: answers.count, by: perRow) {
                blocks.append(PageBlock(.keyRow(Array(answers[start..<min(start + perRow, answers.count)])), metrics: metrics))
            }
            if let note = bingoNote(for: part) {
                blocks.append(PageBlock(.keyNote(note), metrics: metrics))
            }
        }
        var pages = paginate(blocks, partTitle: "Answer key", metrics: metrics)
        for index in pages.indices { pages[index].isAnswerKey = true }
        return pages
    }

    // Tells the tutor which bingo squares are decoys.
    static func bingoNote(for part: PartContent) -> String? {
        guard part.bingo, let board = BingoBuilder.board(for: part), !board.decoys.isEmpty else { return nil }
        return "Bingo decoys (wrong answers on the board): " + board.decoys.joined(separator: " · ")
    }

    // Every numbered question's answer, numbered exactly as on the pages (bodyBlocks).
    // The words and numbers a student sees on a designed part (tags removed, "1,250" → "1250").
    static func pageText(_ blocks: [DesignedBlock]) -> String {
        blocks.map(\.html).joined(separator: " ")
            .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(\d),(\d{3})"#, with: "$1$2", options: .regularExpression)
    }

    // Numbers in a check calculation that appear nowhere on the page. Everyday constants (2 for
    // doubling, 7 days, 12 months, 60 minutes, 100 cents…) and decimals under 1 are allowed.
    static func missingNumbers(check: String?, pageText: String) -> [String] {
        guard let raw = check, let regex = try? NSRegularExpression(pattern: #"\d+(\.\d+)?"#) else { return [] }
        let check = raw.replacingOccurrences(of: #"(\d),(\d{3})"#, with: "$1$2", options: .regularExpression)
        let constants: Set<Double> = [0, 1, 2, 7, 10, 12, 24, 60, 100, 365, 1000]
        var missing: [String] = []
        for match in regex.matches(in: check, range: NSRange(check.startIndex..., in: check)) {
            guard let range = Range(match.range, in: check) else { continue }
            let number = String(check[range])
            guard let value = Double(number), value >= 1, !constants.contains(value), !missing.contains(number) else { continue }
            let pattern = #"(?<![\d.])"# + NSRegularExpression.escapedPattern(for: number) + #"(?![\d])"#
            if pageText.range(of: pattern, options: .regularExpression) == nil { missing.append(number) }
        }
        return missing
    }

    static func keyAnswers(for part: PartContent) -> [KeyAnswer] {
        if part.isDesigned {
            let pageText = Self.pageText(part.designed ?? [])
            return (part.answers ?? []).sorted { $0.n < $1.n }.map { item in
                var answer = item.answer.isEmpty ? answersVary : item.answer
                if let computed = MathEngine.checkFailure(answer: item.answer, check: item.check) {
                    answer += " ⚠ check: the app got \(computed)"
                }
                // A number the calculation needs that the student never sees ("shares his berries"
                // without saying how many): the question can't be answered.
                let missing = missingNumbers(check: item.check, pageText: pageText)
                if !missing.isEmpty {
                    answer += " ⚠ the page never gives \(missing.joined(separator: ", "))"
                }
                return KeyAnswer(number: item.n, answer: answer)
            }
        }
        var number = 0
        var answers: [KeyAnswer] = []
        for item in part.sections.flatMap(\.items) where item.isNumbered {
            number += 1
            var answer = MathEngine.answer(for: item) ?? noAnswer(for: item)
            // A word problem or short answer whose check calculation disagrees with Claude's answer: flag it.
            var computed: String?
            if case .word(let word) = item { computed = MathEngine.checkFailure(word) }
            if case .short(let short) = item { computed = MathEngine.checkFailure(answer: short.answer, check: short.check) }
            if let computed {
                answer += " ⚠ check: the app got \(computed)"
            }
            answers.append(KeyAnswer(number: number, answer: answer))
        }
        return answers
    }

    // What the key says for a question with no single answer.
    static let answersVary = "Answers will vary"
    static func noAnswer(for item: ContentItem) -> String {
        if case .numberLine = item { return "Check the marks" }
        return answersVary
    }

    // Every block of a part, in order: title, name and date, quick lesson, the bingo board
    // (if the part asks for one; its questions below are the calls), questions, score strip.
    static func blocks(for part: PartContent, number: Int, metrics: BlockMetrics) -> (blocks: [PageBlock], questions: Int) {
        let body = bodyBlocks(for: part, metrics: metrics)
        var blocks = [PageBlock(.header(title: part.title, minutes: part.minutes, number: number), metrics: metrics),
                      PageBlock(.nameDate, metrics: metrics)]
        if let lesson = part.lesson {
            blocks.append(PageBlock(.lesson(lesson), metrics: metrics))
        }
        if part.bingo, let board = BingoBuilder.board(for: part) {
            blocks.append(PageBlock(.bingo(board), metrics: metrics))
        }
        blocks += body.blocks
        blocks.append(PageBlock(.scoreStrip(questions: body.questions), metrics: metrics))
        return (blocks, body.questions)
    }

    static func isSparse(_ pages: [LaidOutPage], metrics: BlockMetrics) -> Bool {
        guard pages.count > 1, let last = pages.last else { return false }
        return last.usedHeight < metrics.contentHeight * metrics.sparsePage
    }

    // Tries to fit a part on fewer pages: smallest work boxes and writing, tighter spacing,
    // and then, if needed, pages drawn slightly smaller (94%, then 88%). nil if it can't.
    static func squeeze(_ blocks: [PageBlock], partTitle: String, fewerThan count: Int,
                        metrics: BlockMetrics) -> [LaidOutPage]? {
        let tight = blocks.map { original -> PageBlock in
            var block = original
            block.stretch(by: -.greatestFiniteMagnitude, metrics: metrics)
            return block
        }
        for scale in [1.0] + metrics.squeezeScales {
            var pages = paginate(tight, partTitle: partTitle, metrics: metrics,
                                 room: metrics.contentHeight / scale, gap: metrics.tightGap)
            guard pages.count < count else { continue }
            for index in pages.indices {
                pages[index].scale = min(1, metrics.contentHeight / pages[index].usedHeight)
            }
            return pages
        }
        return nil
    }

    // Picks where a part's pages break. Greedy filling can leave one page full and the next
    // nearly empty, so this tries every page height down to 40% and keeps the layout (with the
    // same number of pages) whose emptiest page would need the smallest gaps between questions,
    // once work boxes and writing have grown. nil when the part was laid out some other way.
    static func balance(_ blocks: [PageBlock], partTitle: String, pages count: Int,
                        metrics: BlockMetrics) -> [LaidOutPage]? {
        var best = paginate(blocks, partTitle: partTitle, metrics: metrics)
        guard best.count == count else { return nil }     // squeezed
        var bestCost = gapCost(best, metrics: metrics)
        var room = metrics.contentHeight - 2
        while room > metrics.contentHeight * 0.4 {
            let attempt = paginate(blocks, partTitle: partTitle, metrics: metrics, room: room)
            if attempt.count == count {
                let cost = gapCost(attempt, metrics: metrics)
                if cost < bestCost - 0.5 {
                    best = attempt
                    bestCost = cost
                }
            }
            room -= 2
        }
        return best
    }

    // The biggest gap fill() would have to put between questions on any of these pages.
    static func gapCost(_ pages: [LaidOutPage], metrics: BlockMetrics) -> Double {
        pages.map { page in
            let growth = page.blocks.reduce(0.0) { $0 + max(0, metrics.growRoom($1.kind) - $1.stretch) }
            let spare = max(0, metrics.contentHeight - metrics.bottomAir - page.usedHeight - growth)
            let spots = Double(page.blocks.indices.filter { page.spreadsAbove($0) }.count)
            return spots > 0 ? spare / spots : spare
        }.max() ?? 0
    }

    // Uses up a page's empty space: first taller work boxes and extra writing lines,
    // shared out evenly, then more space between the questions in the middle of the page.
    // The score strip sits at the bottom of the page whatever is left (see blocks.css).
    static func fill(_ page: inout LaidOutPage, metrics: BlockMetrics) {
        for _ in 0..<3 {     // a few rounds, since a block that hits its limit leaves space for the rest
            let spare = metrics.contentHeight - metrics.bottomAir - page.usedHeight
            let stretchy = page.blocks.indices.filter { page.blocks[$0].canGrow(metrics: metrics) }
            guard spare >= 12, !stretchy.isEmpty else { break }
            let each = spare / Double(stretchy.count)
            for index in stretchy {
                page.usedHeight += page.blocks[index].stretch(by: each, metrics: metrics)
            }
        }

        var spare = metrics.contentHeight - metrics.bottomAir - page.usedHeight
        var spots = Double(page.blocks.indices.filter { page.spreadsAbove($0) }.count)

        // Still room after the work boxes and writing lines have grown: rather than huge gaps,
        // the gaps stay comfortable and the rest becomes one box at the bottom, "Working space"
        // on math packs and "Notes" on the rest. A last resort: designed parts are topped up
        // with more questions first (WorksheetGeneratorV2.topUp).
        let hasQuestions = page.blocks.contains {
            switch $0.kind { case .sums, .workSums, .designed: return true; default: return false }
        }
        let designedPage = page.blocks.contains { if case .designed = $0.kind { return true } else { return false } }
        if hasQuestions, spare > max(spots, 1) * metrics.comfortableGap {
            let at = page.blocks.lastIndex { if case .scoreStrip = $0.kind { return true } else { return false } }
                ?? page.blocks.endIndex
            page.blocks.insert(PageBlock(.scratch(height: 0), metrics: metrics), at: at)
            spots = Double(page.blocks.indices.filter { page.spreadsAbove($0) }.count)
            let extra = metrics.comfortableGap
            let height = spare - page.gap - extra * spots
            if height >= (designedPage ? 36 : 60) {
                page.blocks[at] = PageBlock(.scratch(height: height), metrics: metrics)
                page.usedHeight += page.gap + height
                spare -= page.gap + height
            } else {
                page.blocks.remove(at: at)
                spots = Double(page.blocks.indices.filter { page.spreadsAbove($0) }.count)
            }
        }

        if spots > 0, spare > 0 {
            // Up to twice the usual limit, so the page still reaches the bottom. Designed pages
            // never get big gaps: their pieces have stretched already, so gaps stay small.
            let extra = min(spare / spots, designedPage ? metrics.comfortableGap : metrics.maxExtraGap * 2)
            page.extraSpace = extra
            page.usedHeight += extra * spots
        }
    }

    // Places blocks top to bottom, starting a new page when the next one won't fit.
    // `room` and `gap` default to the normal page; squeeze() passes a tighter gap and more room.
    static func paginate(_ blocks: [PageBlock], partTitle: String, metrics: BlockMetrics,
                         room: Double? = nil, gap: Double? = nil) -> [LaidOutPage] {
        let room = room ?? metrics.contentHeight
        let gap = gap ?? metrics.gap
        var pages: [LaidOutPage] = []
        var page = LaidOutPage(partTitle: partTitle, gap: gap)

        for (index, original) in blocks.enumerated() {
            var block = original
            var needed = block.height
            // Keep a section heading on the same page as its first question.
            if block.keepsWithNext, index + 1 < blocks.count {
                needed += gap + blocks[index + 1].height
            }

            let over = page.height(adding: needed) - room
            if over > 0 && page.hasContent {
                // Slightly too big? A smaller work box or fewer lines may let it stay on this page.
                var smaller = block
                if -smaller.stretch(by: -over, metrics: metrics) >= over {
                    block = smaller
                } else {
                    // Otherwise start a new page. A block taller than a whole page still goes on a
                    // fresh page; the safety net (shrinkOverflowingPages) scales that page down.
                    // The score strip never starts a page on its own: the last question (and its
                    // heading, if that's all that would be left) moves over with it.
                    var carried: [PageBlock] = []
                    if case .scoreStrip = block.kind {
                        while let last = page.blocks.last, page.blocks.count > 1, last.canCarry {
                            carried.insert(page.removeLast(), at: 0)
                            if page.blocks.last?.keepsWithNext == true { continue }
                            break
                        }
                    }
                    pages.append(page)
                    page = LaidOutPage(partTitle: partTitle, gap: gap)
                    page.add(PageBlock(.continued(title: partTitle), metrics: metrics))
                    for moved in carried { page.add(moved) }
                }
            }
            page.add(block)
        }
        pages.append(page)
        return pages
    }

    // Sums a student can't do in their head: long division (dividing a number of 100 or more,
    // or by 10 or more), and multiplying two numbers of 10 or more unless one is a multiple of 10.
    static func needsWork(_ item: NumberedSum) -> Bool {
        guard let sum = item.sum else { return false }
        let a = abs(sum.a), b = abs(sum.b)
        switch sum.op {
        case .divide: return a >= 100 || b >= 10
        case .multiply: return a >= 10 && b >= 10 && a % 10 != 0 && b % 10 != 0 || (a >= 100 && b >= 10) || (b >= 100 && a >= 10)
        default: return false
        }
    }

    // Section bars, rows of sums, questions and tips, numbered 1, 2, 3… through the part.
    static func bodyBlocks(for part: PartContent, metrics: BlockMetrics) -> (blocks: [PageBlock], questions: Int) {
        // Claude-designed parts: its pieces in order; the question count comes from its answers.
        if part.isDesigned {
            // The numbers actually drawn (the .k-num circles), so the score matches the page;
            // the answers only when no numbers can be found.
            let drawn = Set(part.drawnNumbers)
            let questions = drawn.isEmpty ? ((part.answers ?? []).map(\.n).max() ?? (part.answers ?? []).count) : drawn.count
            return ((part.designed ?? []).map { PageBlock(.designed($0), metrics: metrics) }, questions)
        }
        var blocks: [PageBlock] = []
        var number = 0
        var shownSections = 0          // gives each section heading the next colour slot

        for section in part.sections {
            var sectionBlocks: [PageBlock] = []
            var sums: [NumberedSum] = []
            var sumLayout = Arithmetic.Layout.inline

            // Sums next to each other share rows: 2 across inline, 4 across in columns.
            func flushSums() {
                guard !sums.isEmpty else { return }
                let perRow = sumLayout == .inline ? metrics.inlineSumsPerRow : metrics.verticalSumsPerRow
                // Runs of hard sums (long division, multi-digit multiplication) get work boxes,
                // two to a row; the rest stay in rows of sums.
                var start = 0
                while start < sums.count {
                    let working = sumLayout == .inline && Self.needsWork(sums[start])
                    var end = start
                    while end < sums.count && (sumLayout == .inline && Self.needsWork(sums[end])) == working { end += 1 }
                    let run = Array(sums[start..<end])
                    let size = working ? 2 : perRow
                    for first in stride(from: 0, to: run.count, by: size) {
                        let row = Array(run[first..<min(first + size, run.count)])
                        sectionBlocks.append(PageBlock(working ? .workSums(row) : .sums(row, layout: sumLayout), metrics: metrics))
                    }
                    start = end
                }
                sums = []
            }

            for item in section.items {
                switch item {
                case .decimal(let sum) where sum.places != nil:
                    // "Work out 1 ÷ 3 to 2 decimal places." is written out, so it gets its own row.
                    flushSums()
                    number += 1
                    sectionBlocks.append(PageBlock(.question(number: number, item: item), metrics: metrics))
                case .arithmetic, .decimal, .fraction, .fractionOf:
                    // Column sums are whole numbers only; everything else sits in rows of two.
                    var layout = Arithmetic.Layout.inline
                    var whole: Arithmetic?
                    if case .arithmetic(let sum) = item {
                        layout = sum.layout
                        whole = sum
                    }
                    if layout != sumLayout {
                        flushSums()
                        sumLayout = layout
                    }
                    number += 1
                    sums.append(NumberedSum(number: number, expression: MathEngine.expression(of: item) ?? "", sum: whole))
                case .tip(let tip):
                    flushSums()
                    sectionBlocks.append(PageBlock(.tip(tip), metrics: metrics))
                default:
                    flushSums()
                    number += 1
                    sectionBlocks.append(PageBlock(.question(number: number, item: item), metrics: metrics))
                }
            }
            flushSums()

            // A section with nothing to show gets no heading either.
            guard !sectionBlocks.isEmpty else { continue }
            if !section.heading.isEmpty || section.instructions != nil {
                shownSections += 1
                blocks.append(PageBlock(.sectionBar(heading: section.heading, instructions: section.instructions,
                                                    tone: (shownSections - 1) % 4 + 1),
                                    metrics: metrics))
            }
            blocks += sectionBlocks
        }
        return (blocks, number)
    }
}

// MARK: - Trimming

nonisolated extension PartContent {
    // Questions that could be dropped when trimming (everything except tips).
    var drawnItemCount: Int {
        sections.reduce(0) { $0 + $1.items.filter(\.isNumbered).count }
    }

    // The same part with one question fewer: the last one in the section with the most
    // questions, so every section keeps at least one. nil if there's nothing left to drop.
    func droppingOneItem() -> PartContent? {
        let counts = sections.map { $0.items.filter(\.isNumbered).count }
        guard let most = counts.max(), most >= 2,
              let sectionIndex = counts.lastIndex(of: most),
              let itemIndex = sections[sectionIndex].items.lastIndex(where: \.isNumbered) else { return nil }
        var copy = self
        copy.sections[sectionIndex].items.remove(at: itemIndex)
        return copy
    }
}

nonisolated extension ContentItem {
    // Questions that are numbered (everything except tips).
    // The same rule numbers the pages (bodyBlocks) and the answer key.
    var isNumbered: Bool {
        switch self {
        case .arithmetic, .short, .choice, .fill, .word, .written, .numberLine, .tenFrame, .barModel,
             .decimal, .fraction, .fractionOf, .round, .areaModel: return true
        case .tip: return false
        }
    }
}
