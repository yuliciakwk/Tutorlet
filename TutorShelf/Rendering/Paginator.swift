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
    var marginSide = 48.0
    var marginBottom = 24.0
    var footerHeight = 22.0
    var gap = 12.0                    // space between blocks
    var numberWidth = 24.0            // the "1." column

    // Text
    var fontSize = 12.0, lineHeight = 18.0
    var smallSize = 10.0, smallLine = 14.0
    var titleSize = 20.0, titleLine = 26.0
    var headingSize = 14.0, headingLine = 20.0
    var sumSize = 15.0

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

    // Filling empty space (see Paginator.fill)
    var maxWorkGrowth = 100.0         // a work box can get this much taller
    var maxExtraLines = 3             // writing gets up to this many extra lines
    var maxExtraGap = 28.0            // then blocks spread apart by up to this much
    var tightGap = 7.0                // spacing when squeezing a part onto fewer pages
    var squeezeScales = [0.94, 0.88]  // how far a squeezed page may shrink, gentlest first
    var sparsePage = 0.6              // a last page less full than this gets squeezed or balanced
    var bottomAir = 8.0               // never fill right up to the footer

    // Average letter width as a share of the font size. A bit generous on purpose:
    // an estimate that's slightly too tall wastes a little space, one that's too short overflows.
    var letterWidth = 0.52
    var boldLetterWidth = 0.57

    static let standard = BlockMetrics()

    var contentWidth: Double { pageWidth - 2 * marginSide }
    var contentHeight: Double { pageHeight - marginTop - marginBottom - footerHeight }
    var bodyWidth: Double { contentWidth - numberWidth }

    // How many lines a piece of text takes at a given width.
    func lines(_ text: String, width: Double, size: Double? = nil, bold: Bool = false) -> Int {
        let perLetter = (size ?? fontSize) * (bold ? boldLetterWidth : letterWidth)
        let usable = width * 0.94     // lines end early, because words aren't split
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { max(1, Int((Double($0.count) * perLetter / usable).rounded(.up))) }
            .reduce(0, +)
    }

    func textWidth(_ text: String, size: Double? = nil) -> Double {
        Double(text.count) * (size ?? fontSize) * letterWidth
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
        switch kind {
        case .header(let title, _):
            // title, 4 gap, minutes line, 8 padding, 2 border
            return Double(lines(title, width: contentWidth, size: titleSize, bold: true)) * titleLine
                + 4 + smallLine + 8 + 2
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
        case .sectionBar(let heading, let instructions):
            var height = Double(lines(heading, width: contentWidth, size: headingSize, bold: true)) * headingLine + 4 + 1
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
        }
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
        case .numberLine, .tenFrame, .barModel, .tip:
            return 0                  // drawn as their own blocks (tips now, visuals in M5)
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

    // How much a block can take when there's space to spare.
    func growRoom(_ kind: PageBlock.Kind) -> Double {
        switch kind {
        case .question(_, .word): return maxWorkGrowth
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

nonisolated struct NumberedSum: Equatable {
    var number: Int
    var sum: Arithmetic
}

nonisolated struct PageBlock: Equatable {
    nonisolated enum Kind: Equatable {
        case header(title: String, minutes: Int)       // first page of a part
        case continued(title: String)                  // later pages of a part
        case nameDate
        case lesson(QuickLesson)
        case sectionBar(heading: String, instructions: String?)
        case sums([NumberedSum], layout: Arithmetic.Layout)   // one row of sums
        case question(number: Int, item: ContentItem)
        case tip(TipBox)
        case scoreStrip(questions: Int)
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
    var gap: Double                // space between blocks; grows to fill the page
    var blocks: [PageBlock] = []
    var usedHeight = 0.0
    var scale = 1.0                // below 1 when a squeezed page is drawn slightly smaller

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
}

nonisolated struct PackLayout: Equatable {
    var pages: [LaidOutPage]
    var skippedItems: Int          // number lines, ten-frames and bar models, until M5
}

// MARK: - Paginator

nonisolated enum Paginator {

    static func layout(parts: [PartContent], metrics: BlockMetrics = .standard) -> PackLayout {
        var pages: [LaidOutPage] = []
        var skipped = 0

        for part in parts {
            let body = bodyBlocks(for: part, metrics: metrics)
            skipped += body.skipped

            var blocks = [PageBlock(.header(title: part.title, minutes: part.minutes), metrics: metrics),
                          PageBlock(.nameDate, metrics: metrics)]
            if let lesson = part.lesson {
                blocks.append(PageBlock(.lesson(lesson), metrics: metrics))
            }
            blocks += body.blocks
            blocks.append(PageBlock(.scoreStrip(questions: body.questions), metrics: metrics))

            // Each part starts a new page. A nearly empty last page (a few leftover questions, or
            // just the score strip) is squeezed back onto the pages before it, or else balanced.
            var partPages = paginate(blocks, partTitle: part.title, metrics: metrics)
            if isSparse(partPages, metrics: metrics) {
                if let squeezed = squeeze(blocks, partTitle: part.title, fewerThan: partPages.count, metrics: metrics) {
                    partPages = squeezed
                } else {
                    balanceLastPages(&partPages, metrics: metrics)
                }
            }
            for index in partPages.indices where partPages[index].scale == 1 {
                fill(&partPages[index], metrics: metrics)
            }
            pages += partPages
        }
        return PackLayout(pages: pages, skippedItems: skipped)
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

    // Moves blocks from the end of the second-last page onto the last page until the two are
    // about equally full, so a part never ends on a page with one lonely question.
    static func balanceLastPages(_ pages: inout [LaidOutPage], metrics: BlockMetrics) {
        guard pages.count > 1 else { return }
        let lastIndex = pages.count - 1
        var previous = pages[lastIndex - 1].blocks
        let lastBlocks = pages[lastIndex].blocks           // starts with the "continued" header
        var moving: [PageBlock] = []

        func height(_ blocks: [PageBlock]) -> Double {
            blocks.reduce(0) { $0 + $1.height } + Double(max(blocks.count - 1, 0)) * metrics.gap
        }
        func movable(_ block: PageBlock) -> Bool {
            switch block.kind {
            case .header, .continued, .nameDate, .lesson: return false   // these stay at the top
            default: return true
            }
        }

        while let candidate = previous.last, movable(candidate) {
            // A section heading right above the block moves with it.
            var group = [candidate]
            if previous.count >= 2, case .sectionBar = previous[previous.count - 2].kind {
                group.insert(previous[previous.count - 2], at: 0)
            }
            let staying = Array(previous.dropLast(group.count))
            let newLast = [lastBlocks[0]] + group + moving + Array(lastBlocks.dropFirst())
            guard staying.contains(where: movable),
                  height(newLast) <= metrics.contentHeight,
                  height(staying) >= height(newLast) else { break }
            previous = staying
            moving = group + moving
        }
        guard !moving.isEmpty else { return }

        var before = LaidOutPage(partTitle: pages[lastIndex].partTitle, gap: metrics.gap)
        previous.forEach { before.add($0) }
        var after = LaidOutPage(partTitle: pages[lastIndex].partTitle, gap: metrics.gap)
        ([lastBlocks[0]] + moving + Array(lastBlocks.dropFirst())).forEach { after.add($0) }
        pages[lastIndex - 1] = before
        pages[lastIndex] = after
    }

    // Uses up a page's empty space: first taller work boxes and extra writing lines,
    // shared out evenly, then a little more space between blocks.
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

        let spare = metrics.contentHeight - metrics.bottomAir - page.usedHeight
        let gaps = Double(page.blocks.count - 1)
        if gaps > 0, spare > 0 {
            let extra = min(spare / gaps, metrics.maxExtraGap)
            page.gap += extra
            page.usedHeight += extra * gaps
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
            if case .sectionBar = block.kind, index + 1 < blocks.count {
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
                    pages.append(page)
                    page = LaidOutPage(partTitle: partTitle, gap: gap)
                    page.add(PageBlock(.continued(title: partTitle), metrics: metrics))
                }
            }
            page.add(block)
        }
        pages.append(page)
        return pages
    }

    // Section bars, rows of sums, questions and tips, numbered 1, 2, 3… through the part.
    static func bodyBlocks(for part: PartContent, metrics: BlockMetrics) -> (blocks: [PageBlock], questions: Int, skipped: Int) {
        var blocks: [PageBlock] = []
        var number = 0
        var skipped = 0

        for section in part.sections {
            var sectionBlocks: [PageBlock] = []
            var sums: [NumberedSum] = []
            var sumLayout = Arithmetic.Layout.inline

            // Sums next to each other share rows: 2 across inline, 4 across in columns.
            func flushSums() {
                guard !sums.isEmpty else { return }
                let perRow = sumLayout == .inline ? metrics.inlineSumsPerRow : metrics.verticalSumsPerRow
                for start in stride(from: 0, to: sums.count, by: perRow) {
                    let row = Array(sums[start..<min(start + perRow, sums.count)])
                    sectionBlocks.append(PageBlock(.sums(row, layout: sumLayout), metrics: metrics))
                }
                sums = []
            }

            for item in section.items {
                switch item {
                case .arithmetic(let sum):
                    if sum.layout != sumLayout {
                        flushSums()
                        sumLayout = sum.layout
                    }
                    number += 1
                    sums.append(NumberedSum(number: number, sum: sum))
                case .tip(let tip):
                    flushSums()
                    sectionBlocks.append(PageBlock(.tip(tip), metrics: metrics))
                case .numberLine, .tenFrame, .barModel:
                    skipped += 1      // drawn from M5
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
                blocks.append(PageBlock(.sectionBar(heading: section.heading, instructions: section.instructions),
                                    metrics: metrics))
            }
            blocks += sectionBlocks
        }
        return (blocks, number, skipped)
    }
}
