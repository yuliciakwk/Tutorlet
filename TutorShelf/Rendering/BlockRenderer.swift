import Foundation

// Engine v2: turns laid-out pages into one HTML document, using the shared
// stylesheet (blocks.css) and a skin. WorksheetRenderer then prints it to PDF,
// the same way it does for v1.
nonisolated enum BlockRenderer {

    nonisolated enum RenderError: LocalizedError {
        case missingStylesheet
        var errorDescription: String? { "blocks.css is missing from the app bundle." }
    }

    static func stylesheet() throws -> String {
        guard let url = Bundle.main.url(forResource: "blocks", withExtension: "css"),
              let css = try? String(contentsOf: url, encoding: .utf8) else {
            throw RenderError.missingStylesheet
        }
        return css
    }

    // The tutor copy adds the answer key at the end. Question pages are numbered the same in
    // both copies ("Page 3 of 7"); key pages have their own count.
    static func document(for layout: PackLayout, title: String, css: String,
                         metrics: BlockMetrics = .standard, skin: String = "plain",
                         includeAnswerKey: Bool = false) -> String {
        var pageList = layout.pages.enumerated().map { index, page in
            pageHTML(page, footer: "Page \(index + 1) of \(layout.pages.count)", metrics: metrics)
        }
        if includeAnswerKey {
            pageList += layout.keyPages.enumerated().map { index, page in
                pageHTML(page, footer: "Answer key \(index + 1) of \(layout.keyPages.count)", metrics: metrics)
            }
        }
        let pages = pageList.joined(separator: "\n")

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=\(Int(metrics.pageWidth))">
        <title>\(escape(title))</title>
        <style>
        \(css)
        </style>
        </head>
        <body class="skin-\(skin)" style="\(variables(metrics))">
        \(symbols)
        \(pages)
        </body>
        </html>
        """
    }

    // Each block sits in a box at least as tall as the paginator planned, so the page
    // looks exactly like the plan. If an estimate was too small, the box grows and pushes
    // the footer down, and the safety net catches it.
    static func pageHTML(_ page: LaidOutPage, footer: String, metrics: BlockMetrics) -> String {
        let blocks = page.blocks.enumerated().map { index, block in
            var kind = "blk"
            if case .scoreStrip = block.kind { kind += " blk-score" }      // sits at the bottom of the page
            var style = "min-height:\(px(block.height))"
            if page.extraSpace > 0 && page.spreadsAbove(index) {
                style += ";margin-top:\(px((page.extraSpace * 10).rounded() / 10))"
            }
            return "<div class=\"\(kind)\" style=\"\(style)\">"
                + html(for: block.kind, stretch: block.stretch, metrics: metrics) + "</div>"
        }.joined()
        return """
        <section class="page"><div class="content" style="\(contentStyle(page, metrics: metrics))">\(blocks)</div>\
        <div class="footer"><span>\(escape(page.partTitle))</span><span>\(footer)</span></div></section>
        """
    }

    // MARK: - Measuring

    // Blocks whose height depends on their text are measured (see BlockMeasurer); the key is the
    // block's own HTML, with question numbers set to 0 since the number column has a fixed width.
    // Blocks with fixed heights (name and date, sums, score strip…) return nil.
    static func measureKey(_ kind: PageBlock.Kind, metrics: BlockMetrics) -> String? {
        switch kind {
        case .header, .lesson, .sectionBar, .tip, .keyHeader:
            return html(for: kind, metrics: metrics)
        case .question(_, let item):
            return html(for: .question(number: 0, item: item), metrics: metrics)
        case .continued, .nameDate, .sums, .scoreStrip, .keyRow:
            return nil                // key rows are measured cell by cell (keyCellKey)
        }
    }

    // One column as wide as the page's content, with each block at its natural height.
    static func measuringDocument(_ blocks: [String], css: String, metrics: BlockMetrics, skin: String = "plain") -> String {
        let items = blocks.map { "<div class=\"blk\">\($0)</div>" }.joined()
        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=\(Int(metrics.pageWidth))">
        <style>
        \(css)
        </style>
        </head>
        <body class="skin-\(skin)" style="\(variables(metrics))">
        \(symbols)
        <div class="measure" style="width:\(px(metrics.contentWidth));display:flex;flex-direction:column">\(items)</div>
        </body>
        </html>
        """
    }

    // A squeezed page is drawn slightly smaller with CSS zoom. Its content box is made taller by
    // the same amount, so after shrinking it still reaches the footer.
    static func contentStyle(_ page: LaidOutPage, metrics: BlockMetrics) -> String {
        guard page.scale < 1 else { return "gap:\(px(page.gap))" }
        let scale = (page.scale * 1000).rounded(.down) / 1000
        return "gap:\(px(page.gap));zoom:\(scale);min-height:\(px((metrics.contentHeight / scale).rounded(.down)))"
    }

    // MARK: - Blocks

    // `stretch` is how much taller (or shorter) the paginator made a work box or writing area.
    static func html(for kind: PageBlock.Kind, stretch: Double = 0, metrics: BlockMetrics) -> String {
        switch kind {
        case .header(let title, let minutes):
            return "<div class=\"hdr\"><h1>\(escape(title))</h1><div class=\"meta\">\(minutes) minutes</div></div>"

        case .continued(let title):
            return "<div class=\"hdr cont\"><div class=\"meta\">\(escape(title)) · continued</div></div>"

        case .nameDate:
            return "<div class=\"namedate\"><b>Name</b><span class=\"line wide\"></span><b>Date</b><span class=\"line\"></span></div>"

        case .lesson(let lesson):
            let example = lesson.example.map { "<p class=\"ex\"><b>Example:</b> \(escape($0))</p>" } ?? ""
            return "<div class=\"lesson\"><div class=\"label\">Quick lesson</div><p>\(escape(lesson.text))</p>\(example)</div>"

        case .sectionBar(let heading, let instructions):
            let instr = instructions.map { "<p class=\"instr\">\(escape($0))</p>" } ?? ""
            return "<div class=\"sec\"><h2>\(escape(heading))</h2>\(instr)</div>"

        case .sums(let row, .inline):
            let cells = row.map { item in
                "<div class=\"sum\"><span class=\"n\">\(item.number).</span>"
                + "<span class=\"expr\">\(escape(MathEngine.expression(item.sum))) =</span><span class=\"abox\"></span></div>"
            }.joined()
            return "<div class=\"sums\">\(cells)</div>"

        case .sums(let row, .vertical):
            let cells = row.map { item in
                let b = item.sum.b < 0 ? "(\(MathEngine.format(item.sum.b)))" : MathEngine.format(item.sum.b)
                return "<div class=\"v\"><span class=\"n\">\(item.number).</span><div class=\"stack\">"
                    + "<div>\(escape(MathEngine.format(item.sum.a)))</div>"
                    + "<div class=\"opline\"><span>\(item.sum.op.rawValue)</span><span>\(escape(b))</span></div>"
                    + "<div class=\"bar\"></div><div class=\"abox\"></div></div></div>"
            }.joined()
            return "<div class=\"vsums\">\(cells)</div>"

        case .question(let number, let item):
            var fill = ""
            if case .fill = item { fill = " q-fill" }
            return "<div class=\"q\(fill)\"><span class=\"n\">\(number).</span><div class=\"qb\">\(questionBody(item, stretch: stretch, metrics: metrics))</div></div>"

        case .tip(let tip):
            return "<div class=\"tip\"><b>Tip:</b> \(escape(tip.text))</div>"

        case .keyHeader(let packTitle):
            return "<div class=\"hdr\"><h1>Answer key</h1><div class=\"meta\">For the tutor · \(escape(packTitle))</div></div>"

        case .keyRow(let answers):
            return "<div class=\"krow\">\(answers.map(keyCell).joined())</div>"

        case .scoreStrip(let questions):
            let stars = String(repeating: "<svg class=\"icon\"><use href=\"#star\"/></svg>", count: 5)
            return "<div class=\"score\"><span class=\"label\">How did it go?</span>"
                + "<span class=\"stars\">\(stars)</span>"
                + "<span>Score <span class=\"line\"></span> / \(questions)</span></div>"
        }
    }

    private static func questionBody(_ item: ContentItem, stretch: Double, metrics: BlockMetrics) -> String {
        switch item {
        case .short(let x):
            return "<div class=\"row\"><p>\(escape(x.prompt))</p><span class=\"abox\"></span></div>"
        case .choice(let x):
            let chips = x.options.map { "<span class=\"chip\">\(escape($0))</span>" }.joined()
            return "<p>\(escape(x.prompt))</p><div class=\"chips\">\(chips)</div>"
        case .fill(let x):
            let text = escape(x.text).replacing(/_{2,}/, with: "<span class=\"blank\"></span>")
            return "<p class=\"fill\">\(text)</p>"
        case .word(let x):
            return "<p>\(escape(x.prompt))</p>"
                + "<div class=\"work\" style=\"height:\(px(metrics.workHeight(x.work) + stretch))\"></div>"
                + "<div class=\"ans\"><b>Answer</b><span class=\"abox\"></span></div>"
        case .written(let x):
            let lines = x.lines + Int((stretch / metrics.writingLine).rounded())
            return "<p>\(escape(x.prompt))</p><div class=\"lines\">"
                + String(repeating: "<div></div>", count: max(lines, 1)) + "</div>"
        case .arithmetic, .numberLine, .tenFrame, .barModel, .tip:
            return ""                 // these have their own blocks
        }
    }

    static func keyCell(_ answer: KeyAnswer) -> String {
        "<div class=\"ka\"><span class=\"n\">\(answer.number).</span><span class=\"kv\">\(escape(answer.answer))</span></div>"
    }

    // A key answer measured alone in a key row, so it gets the column's width.
    static func keyCellKey(_ answer: KeyAnswer) -> String {
        "<div class=\"krow\">\(keyCell(KeyAnswer(number: 0, answer: answer.answer)))</div>"
    }

    // A blank (___) is drawn 64pt wide; for height estimates it counts as 12 letters.
    static func blankAsLetters(_ text: String) -> String {
        text.replacing(/_{2,}/, with: String(repeating: "x", count: 12))
    }

    // MARK: - Helpers

    // The sizes from BlockMetrics, as CSS variables for blocks.css.
    static func variables(_ m: BlockMetrics) -> String {
        let values: [(String, Double)] = [
            ("page-w", m.pageWidth), ("page-h", m.pageHeight),
            ("m-top", m.marginTop), ("m-side", m.marginSide), ("m-bottom", m.marginBottom),
            ("footer-h", m.footerHeight), ("content-h", m.contentHeight),
            ("gap", m.gap), ("num-w", m.numberWidth),
            ("fs", m.fontSize), ("lh", m.lineHeight), ("fs-s", m.smallSize), ("lh-s", m.smallLine),
            ("fs-title", m.titleSize), ("lh-title", m.titleLine),
            ("fs-head", m.headingSize), ("lh-head", m.headingLine), ("fs-sum", m.sumSize),
            ("namedate-h", m.nameDateHeight), ("box-w", m.answerBoxWidth), ("box-h", m.answerBoxHeight),
            ("sum-row", m.sumRowHeight), ("vsum", m.verticalSumHeight),
            ("chip-h", m.chipHeight), ("chip-gap", m.chipGap), ("chip-row-gap", m.chipRowGap),
            ("fill-line", m.fillLine), ("write-line", m.writingLine), ("score-h", m.scoreStripHeight),
        ]
        return values
            .map { "--\($0.0):\(px($0.1))" }
            .joined(separator: ";") + ";--key-cols:\(m.keyColumns)"
    }

    static func px(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))px" : "\(value)px"
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static let symbols = """
    <svg width="0" height="0" style="position:absolute" aria-hidden="true">
    <symbol id="star" viewBox="0 0 24 24"><path d="M12 2.8l2.75 5.9 6.45.75-4.8 4.4 1.3 6.35L12 17l-5.7 3.2 1.3-6.35-4.8-4.4 6.45-.75z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/></symbol>
    </svg>
    """
}
