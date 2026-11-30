import Foundation

// Engine v2: turns laid-out pages into one HTML document, using the shared
// stylesheet (blocks.css) and a skin. WorksheetRenderer then prints it to PDF,
// the same way it does for v1.
nonisolated enum BlockRenderer {

    nonisolated enum RenderError: LocalizedError {
        case missingStylesheet
        var errorDescription: String? { "blocks.css is missing from the app bundle." }
    }

    // blocks.css (the engine's own pieces) plus toolkit.css (what Claude designs with).
    static func stylesheet() throws -> String {
        try ["blocks", "toolkit"].map { name in
            guard let url = Bundle.main.url(forResource: name, withExtension: "css"),
                  let css = try? String(contentsOf: url, encoding: .utf8) else {
                throw RenderError.missingStylesheet
            }
            return css
        }.joined(separator: "\n")
    }

    // The tutor copy adds the answer key at the end. Question pages are numbered the same in
    // both copies ("Page 3 of 7"); key pages have their own count.
    static func document(for layout: PackLayout, title: String, css: String,
                         metrics: BlockMetrics = .standard,
                         includeAnswerKey: Bool = false) -> String {
        var pageList = layout.pages.enumerated().map { index, page in
            pageHTML(page, footer: "Page \(index + 1) of \(layout.pages.count)", metrics: metrics, packTitle: title)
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
        <body class="\(metrics.style.bodyClass)" style="\(variables(metrics))">
        \(symbols)
        \(pages)
        </body>
        </html>
        """
    }

    // Each block sits in a box at least as tall as the paginator planned, so the page
    // looks exactly like the plan. If an estimate was too small, the box grows and pushes
    // the footer down, and the safety net catches it.
    static func pageHTML(_ page: LaidOutPage, footer: String, metrics: BlockMetrics, packTitle: String = "") -> String {
        // The title page and certificate fill the whole sheet; a part that opens with a band
        // (game, cozy) has no top margin, so the band starts at the paper's edge.
        var pageClass = "page"
        switch page.blocks.first?.kind {
        case .cover where metrics.style.banded: pageClass += " fullpage coverpage"   // poster: edge to edge
        case .certificate: pageClass += " fullpage certpage"
        case .header where metrics.style.banded: pageClass += " banded"
        default: break
        }
        let blocks = page.blocks.enumerated().map { index, block in
            var kind = "blk"
            if case .scoreStrip = block.kind { kind += " blk-score" }      // sits at the bottom of the page
            if case .header = block.kind, metrics.style.banded { kind += " blk-band" }
            if case .designed = block.kind { kind += " blk-dz" }           // stretches to fill its height
            var style = "min-height:\(px(block.height))"
            // A designed piece that grew: each of its growing spaces gets an equal share.
            if case .designed(let designed) = block.kind, designed.grow > 0, block.stretch > 0 {
                style += ";--grow:\(px((block.stretch / Double(designed.grow)).rounded(.down)))"
            }
            if page.extraSpace > 0 && page.spreadsAbove(index) {
                style += ";margin-top:\(px((page.extraSpace * 10).rounded() / 10))"
            }
            return "<div class=\"\(kind)\" style=\"\(style)\">"
                + html(for: block.kind, stretch: block.stretch, metrics: metrics) + "</div>"
        }.joined()
        if pageClass.contains("fullpage") {
            return "<section class=\"\(pageClass)\"><div class=\"content\">\(blocks)</div></section>"
        }
        let left = packTitle.isEmpty || packTitle == page.partTitle
            ? escape(page.partTitle) : "<b>\(escape(packTitle))</b> · \(escape(page.partTitle))"
        return """
        <section class="\(pageClass)"\(partColors(page, metrics: metrics))><div class="content" style="\(contentStyle(page, metrics: metrics))">\(blocks)</div>\
        <div class="footer"><span>\(left)</span><span>\(footer)</span></div></section>
        """
    }

    // MARK: - Measuring

    // Blocks whose height depends on their text are measured (see BlockMeasurer); the key is the
    // block's own HTML, with question numbers set to 0 since the number column has a fixed width.
    // Blocks with fixed heights (name and date, sums, score strip…) return nil.
    static func measureKey(_ kind: PageBlock.Kind, metrics: BlockMetrics) -> String? {
        switch kind {
        case .header where metrics.style.banded:
            return nil                // a fixed-height band
        case .designed:
            return html(for: kind, metrics: metrics)
        case .header, .lesson, .sectionBar, .tip, .keyHeader, .keyNote, .bingo:
            return html(for: kind, metrics: metrics)
        case .question(_, let item):
            return html(for: .question(number: 0, item: item), metrics: metrics)
        case .continued, .nameDate, .sums, .workSums, .scoreStrip, .keyRow, .certificate, .cover, .scratch:
            return nil                // key rows are measured cell by cell (keyCellKey)
        }
    }

    // One column as wide as the page's content, with each block at its natural height.
    static func measuringDocument(_ blocks: [String], css: String, metrics: BlockMetrics) -> String {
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
        <body class="\(metrics.style.bodyClass)" style="\(variables(metrics))">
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
        case .header(let title, let minutes, let number) where metrics.style.banded:
            return bandHTML(title: title, minutes: minutes, number: number, metrics: metrics)

        case .header(let title, let minutes, let number):
            // The badge ("LEVEL 2") only shows in the game skin.
            let badge = "<div class=\"badge\"><small>\(escape(metrics.style.partLabel.uppercased()))</small><b>\(number)</b></div>"
            // Timed packs: the student writes their time next to the target.
            let clock = metrics.style.timed ? " · My time <span class=\"tline\"></span> min" : ""
            let mascot = metrics.style.mascot.map { "<div class=\"mascot\">\($0)</div>" } ?? ""
            return "<div class=\"hdr\">\(badge)<div class=\"htext\"><h1>\(escape(title))</h1>"
                + "<div class=\"meta\">\(minutes) minutes\(clock)</div></div>\(mascot)</div>"

        case .continued(let title):
            return "<div class=\"hdr cont\"><div class=\"meta\">\(escape(title)) · continued</div></div>"

        case .nameDate:
            return "<div class=\"namedate\"><b>Name</b><span class=\"line wide\"></span><b>Date</b><span class=\"line\"></span></div>"

        case .lesson(let lesson):
            // Line breaks are kept, so numbered steps ("1. …\n2. …") print one per line.
            let example = lesson.example.map { "<p class=\"ex\"><b>Example:</b> \(lines($0))</p>" } ?? ""
            return "<div class=\"lesson\"><div class=\"label\">\(escape(metrics.style.lessonLabel))</div><p>\(lines(lesson.text))</p>\(example)</div>"

        case .sectionBar(let heading, let instructions, let tone):
            let instr = instructions.map { "<p class=\"instr\">\(escape($0))</p>" } ?? ""
            return "<div class=\"sec t\(tone)\"><h2>\(escape(heading))</h2>\(instr)</div>"

        case .sums(let row, .inline):
            let cells = row.map { item in
                "<div class=\"sum\"><span class=\"n\">\(item.number).</span>"
                + "<span class=\"expr\">\(escape(item.expression)) =</span><span class=\"abox\"></span></div>"
            }.joined()
            return "<div class=\"sums\">\(cells)</div>"

        case .sums(let row, .vertical):
            let cells = row.compactMap { item -> String? in
                guard let sum = item.sum else { return nil }       // only whole-number sums go in columns
                let b = sum.b < 0 ? "(\(MathEngine.format(sum.b)))" : MathEngine.format(sum.b)
                return "<div class=\"v\"><span class=\"n\">\(item.number).</span><div class=\"stack\">"
                    + "<div>\(escape(MathEngine.format(sum.a)))</div>"
                    + "<div class=\"opline\"><span>\(sum.op.rawValue)</span><span>\(escape(b))</span></div>"
                    + "<div class=\"bar\"></div><div class=\"abox\"></div></div></div>"
            }.joined()
            return "<div class=\"vsums\">\(cells)</div>"

        case .question(let number, let item):
            var fill = ""
            if case .fill = item { fill = " q-fill" }
            // The BOSS question (the brief's reward) gets a badge instead of the word "BOSS:".
            var body = questionBody(item, stretch: stretch, metrics: metrics)
            if let range = body.range(of: "<p>BOSS:") {
                body.replaceSubrange(range, with: "<p><b class=\"boss\">BOSS</b>")
                fill += " q-boss"
            }
            return "<div class=\"q\(fill)\"><span class=\"n\">\(number).</span><div class=\"qb\">\(body)</div></div>"

        case .tip(let tip):
            return "<div class=\"tip\"><b>\(escape(metrics.style.tipLabel)):</b> \(escape(tip.text))</div>"

        case .bingo(let board):
            let squares = board.squares.map { square in
                square == BingoBuilder.free
                    ? "<div class=\"bcell free\"><svg class=\"icon\"><use href=\"#star\"/></svg>FREE</div>"
                    : "<div class=\"bcell\">\(escape(square))</div>"
            }.joined()
            return "<div class=\"bgame\"><p class=\"bcap\">\(escape(BingoBuilder.caption(for: board)))</p>"
                + "<div class=\"bboard\" style=\"grid-template-columns:repeat(\(board.size),52px)\">\(squares)</div></div>"

        case .keyNote(let note):
            return "<p class=\"knote\">\(escape(note))</p>"

        case .designed(let block):
            return "<div class=\"dz\">\(block.html)</div>"

        case .workSums(let row):
            let cards = row.map { item in
                "<div class=\"wcard\"><div class=\"wq\"><span class=\"n\">\(item.number).</span>"
                + "<span class=\"expr\">\(escape(item.expression)) =</span></div>"
                + "<div class=\"work\" style=\"height:\(px(metrics.workSmall + stretch))\"></div>"
                + "<div class=\"ans\"><b>Answer</b><span class=\"abox\"></span></div></div>"
            }.joined()
            return "<div class=\"wsums\">\(cards)</div>"

        case .scratch(let height):
            return "<div class=\"scratch\" style=\"height:\(px(height.rounded(.down)))\"><span>\(escape(metrics.style.scratchLabel))</span></div>"

        case .certificate(let title, let packTitle, let tutor):
            return certificateHTML(title: title, packTitle: packTitle, tutor: tutor, metrics: metrics)

        case .cover(let cover):
            return metrics.style.banded ? posterCoverHTML(cover, metrics: metrics)
                : coverHTML(cover, mascot: metrics.style.mascot)

        case .keyHeader(let packTitle):
            return "<div class=\"hdr key\"><div class=\"htext\"><h1>Answer key</h1>"
                + "<div class=\"meta\">For the tutor · \(escape(packTitle))</div></div></div>"

        case .keyRow(let answers):
            return "<div class=\"krow\">\(answers.map(keyCell).joined())</div>"

        case .scoreStrip(let questions):
            return "<div class=\"score\"><span class=\"label\">\(escape(metrics.style.scoreLabel))</span>"
                + "<span class=\"stars\">\(ratingIcons(metrics.style.icons))</span>"
                + (metrics.style.showScore ? "<span>Score <span class=\"line\"></span> / \(questions)</span>" : "") + "</div>"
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
        case .numberLine(let x):
            let answer = x.start != nil ? "<div class=\"ans\"><b>Answer</b><span class=\"abox\"></span></div>" : ""
            return "<p>\(escape(x.prompt))</p>" + numberLineSVG(x, metrics: metrics) + answer
        case .tenFrame(let x):
            return "<p>\(escape(x.prompt))</p><div class=\"visrow\">" + tenFrameSVG(x, metrics: metrics)
                + "<div class=\"ans\"><b>Answer</b><span class=\"abox\"></span></div></div>"
        case .barModel(let x):
            return "<p>\(escape(x.prompt))</p><div class=\"visrow\">" + barModelSVG(x, metrics: metrics)
                + "<div class=\"ans\"><b>Answer</b><span class=\"abox\"></span></div></div>"
        case .round(let x):
            return "<div class=\"row\"><p>\(escape(x.prompt))</p><span class=\"abox\"></span></div>"
        case .areaModel(let x):
            return "<p>\(escape(x.prompt))</p><div class=\"visrow\">" + areaModelSVG(x, metrics: metrics)
                + "<div class=\"ans\"><b>Total</b><span class=\"abox\"></span></div></div>"
        case .decimal(let x):
            guard let prompt = x.prompt else { return "" }     // without places it's in a row of sums
            return "<div class=\"row\"><p>\(escape(prompt))</p><span class=\"abox\"></span></div>"
        case .arithmetic, .fraction, .fractionOf, .tip:
            return ""                 // these have their own blocks (rows of sums, tips)
        }
    }

    // MARK: - Pictures (drawn by the app as SVG, so they're always exact)

    // Ticks from `from` to `to`, numbered (every other number on long lines), arrows at both ends.
    // Marks and jumps are left for the student; the answer key has the answer.
    static func numberLineSVG(_ line: NumberLine, metrics: BlockMetrics) -> String {
        let width = metrics.bodyWidth, height = metrics.numberLineHeight
        let left = 14.0, right = width - 14, y = 14.0
        let span = Double(line.to - line.from)
        let step = (right - left) / span
        let labelEvery = span <= 20 ? 1 : 2
        var parts = ["<line x1=\"\(left - 8)\" y1=\"\(y)\" x2=\"\(right + 8)\" y2=\"\(y)\" stroke=\"currentColor\" stroke-width=\"1.5\"/>",
                     "<polygon points=\"\(left - 13),\(y) \(left - 5),\(y - 4) \(left - 5),\(y + 4)\" fill=\"currentColor\"/>",
                     "<polygon points=\"\(right + 13),\(y) \(right + 5),\(y - 4) \(right + 5),\(y + 4)\" fill=\"currentColor\"/>"]
        for value in line.from...line.to {
            let x = left + Double(value - line.from) * step
            let tall = value == 0 ? 8.0 : 6.0
            parts.append("<line x1=\"\(x)\" y1=\"\(y - tall)\" x2=\"\(x)\" y2=\"\(y + tall)\" stroke=\"currentColor\" stroke-width=\"\(value == 0 ? 1.5 : 1)\"/>")
            if (value - line.from) % labelEvery == 0 || value == 0 || value == line.to {
                parts.append("<text x=\"\(x)\" y=\"\(y + 25)\" text-anchor=\"middle\" font-size=\"10\"\(value == 0 ? " font-weight=\"700\"" : "")>\(MathEngine.format(value))</text>")
            }
        }
        return svg(width: width, height: height, parts.joined())
    }

    // One 2 × 5 frame (two side by side for more than 10), dots filled row by row.
    static func tenFrameSVG(_ frame: TenFrame, metrics: BlockMetrics) -> String {
        let cell = 26.0, frameWidth = cell * 5, between = 16.0
        let width = Double(frame.frames) * frameWidth + Double(frame.frames - 1) * between + 2
        var parts: [String] = []
        for index in 0..<frame.frames {
            let x0 = 1 + Double(index) * (frameWidth + between)
            parts.append("<rect x=\"\(x0)\" y=\"1\" width=\"\(frameWidth)\" height=\"\(cell * 2)\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.5\"/>")
            for column in 1..<5 {
                let x = x0 + Double(column) * cell
                parts.append("<line x1=\"\(x)\" y1=\"1\" x2=\"\(x)\" y2=\"\(1 + cell * 2)\" stroke=\"currentColor\"/>")
            }
            parts.append("<line x1=\"\(x0)\" y1=\"\(1 + cell)\" x2=\"\(x0 + frameWidth)\" y2=\"\(1 + cell)\" stroke=\"currentColor\"/>")
            let dots = min(max(frame.count - index * 10, 0), 10)
            for dot in 0..<dots {
                let cx = x0 + (Double(dot % 5) + 0.5) * cell
                let cy = 1 + (Double(dot / 5) + 0.5) * cell
                parts.append("<circle cx=\"\(cx)\" cy=\"\(cy)\" r=\"8\" fill=\"currentColor\"/>")
            }
        }
        return svg(width: width, height: metrics.tenFrameHeight, parts.joined())
    }

    // The whole on top, the parts underneath, sized to their real values; the unknown shows "?".
    static func barModelSVG(_ bar: BarModel, metrics: BlockMetrics) -> String {
        let width = 300.0, row = 26.0, gap = 8.0
        let total = MathEngine.total(of: bar) ?? 0
        var parts: [String] = []
        func box(_ x: Double, _ y: Double, _ w: Double, _ label: String) {
            parts.append("<rect x=\"\(x)\" y=\"\(y)\" width=\"\(w)\" height=\"\(row)\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.5\"/>")
            parts.append("<text x=\"\(x + w / 2)\" y=\"\(y + row / 2 + 4)\" text-anchor=\"middle\" font-size=\"12\" font-weight=\"600\">\(escape(label))</text>")
        }
        let isTotalUnknown = bar.unknown == .total
        box(1, 1, width - 2, isTotalUnknown ? "?" : MathEngine.format(total))
        var x = 1.0
        for (index, value) in bar.parts.enumerated() {
            let share = total > 0 ? Double(value) / Double(total) : 1 / Double(bar.parts.count)
            let w = (width - 2) * share
            box(x, 1 + row + gap, w, bar.unknown == .part(index) ? "?" : MathEngine.format(value))
            x += w
        }
        return svg(width: width, height: metrics.barModelHeight, parts.joined())
    }

    // The grid: place-value parts of a along the top, of b down the side, empty cells to fill in.
    static func areaModelSVG(_ model: AreaModel, metrics: BlockMetrics) -> String {
        let cellWidth = 78.0, cellHeight = metrics.areaCellHeight, side = 44.0, top = 18.0
        let columns = model.columns, rows = model.rows
        let width = side + Double(columns.count) * cellWidth + 2
        let height = metrics.areaModelHeight(rows: rows.count)
        var parts: [String] = []
        for (index, value) in columns.enumerated() {
            let x = side + (Double(index) + 0.5) * cellWidth
            parts.append("<text x=\"\(x)\" y=\"12\" text-anchor=\"middle\" font-size=\"12\" font-weight=\"700\">\(MathEngine.format(value))</text>")
        }
        for (index, value) in rows.enumerated() {
            let y = top + (Double(index) + 0.5) * cellHeight + 4
            parts.append("<text x=\"\(side - 8)\" y=\"\(y)\" text-anchor=\"end\" font-size=\"12\" font-weight=\"700\">\(MathEngine.format(value))</text>")
            for column in columns.indices {
                parts.append("<rect x=\"\(side + Double(column) * cellWidth)\" y=\"\(top + Double(index) * cellHeight)\" "
                             + "width=\"\(cellWidth)\" height=\"\(cellHeight)\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.5\"/>")
            }
        }
        return svg(width: width, height: height, parts.joined())
    }

    private static func svg(width: Double, height: Double, _ content: String) -> String {
        "<svg class=\"vis\" width=\"\(width)\" height=\"\(height)\" viewBox=\"0 0 \(width) \(height)\" xmlns=\"http://www.w3.org/2000/svg\">\(content)</svg>"
    }

    static func keyCell(_ answer: KeyAnswer) -> String {
        "<div class=\"ka\"><span class=\"n\">\(answer.number).</span><span class=\"kv\">\(repeatBars(escape(answer.answer)))</span></div>"
    }

    // Repeating digits ("0.3̅", written with a combining overline after each digit) become
    // 0.<span class="rep">3</span>, drawn with a real overline: some fonts put the combining
    // mark slightly off its digit.
    static func repeatBars(_ html: String) -> String {
        let bar: Unicode.Scalar = "\u{0305}"
        let scalars = Array(html.unicodeScalars)
        var out = String.UnicodeScalarView()
        var run = String.UnicodeScalarView()
        func closeRun() {
            guard !run.isEmpty else { return }
            out.append(contentsOf: "<span class=\"rep\">".unicodeScalars)
            out.append(contentsOf: run)
            out.append(contentsOf: "</span>".unicodeScalars)
            run = String.UnicodeScalarView()
        }
        var index = 0
        while index < scalars.count {
            if index + 1 < scalars.count, scalars[index + 1] == bar {
                run.append(scalars[index])
                index += 2
            } else {
                closeRun()
                out.append(scalars[index])
                index += 1
            }
        }
        closeRun()
        return String(out)
    }

    // A key answer measured alone in a key row, so it gets the column's width.
    static func keyCellKey(_ answer: KeyAnswer) -> String {
        "<div class=\"krow\">\(keyCell(KeyAnswer(number: 0, answer: answer.answer)))</div>"
    }

    // The title page: the pack's title, Name and Date, today's plan of parts, and (when the plan
    // has it) "Building on last time" at the bottom. One page, the full content height.
    static func coverHTML(_ cover: CoverInfo, mascot: String? = nil) -> String {
        let count = cover.parts.count
        let kicker = "\(count) part\(count == 1 ? "" : "s")" + (cover.totalMinutes > 0 ? " · \(cover.totalMinutes) minutes" : "")
        let subtitle = cover.subtitle.map { "<p class=\"cv-sub\">\(escape($0))</p>" } ?? ""
        let rows = cover.parts.enumerated().map { index, part in
            let minutes = part.minutes.map { "<span class=\"cv-min\">\($0) min</span>" } ?? ""
            let summary = part.summary.map { "<small>\(escape($0))</small>" } ?? ""
            return "<div class=\"cv-row\"><span class=\"cv-num\">\(index + 1)</span>"
                + "<div class=\"cv-part\"><b>\(escape(part.label)) · \(escape(part.title))</b>\(summary)</div>\(minutes)</div>"
        }.joined()
        let building = cover.buildingOn.map {
            "<div class=\"cv-build\"><div class=\"blabel\">Building on last time</div><p>\(escape($0))</p></div>"
        } ?? ""
        return "<div class=\"cover\">"
            + "<div class=\"cv-top\"><div class=\"cv-text\"><div class=\"cv-kicker\">\(kicker)</div><h1>\(escape(cover.title))</h1>\(subtitle)</div>"
            + (mascot.map { "<div class=\"mascot\">\($0)</div>" } ?? "") + "</div>"
            + "<div class=\"namedate\"><b>Name</b><span class=\"line wide\"></span><b>Date</b><span class=\"line\"></span></div>"
            + "<div class=\"cv-plan\"><div class=\"blabel\">Today's plan</div>\(rows)</div>"
            + building
            + "</div>"
    }

    // MARK: - The v1-style pieces: part band, poster title page, certificate

    // The colour slot for part n: c1…c4, round and round.
    static func slot(_ number: Int) -> String { "c\((max(number, 1) - 1) % 4 + 1)" }

    // With 3–4 favourite colours each part has its own: its pages get that colour's shades.
    static func partColors(_ page: LaidOutPage, metrics: BlockMetrics) -> String {
        let palettes = metrics.style.partPalettes
        guard !palettes.isEmpty, page.part > 0 else { return "" }
        let palette = palettes[(page.part - 1) % palettes.count]
        let vars = ["--c1", "--c2", "--c3", "--c4", "--accent", "--band"]
            .compactMap { key in palette[key].map { "\(key):\($0)" } }.joined(separator: ";")
        return " style=\"\(vars)\""
    }

    // A part's band across the top of its first page: soft circles, the level badge, the
    // title, the minutes tag, and (cozy) the character in a circle.
    static func bandHTML(title: String, minutes: Int, number: Int, metrics: BlockMetrics) -> String {
        let style = metrics.style
        let gameMinutes = style.skin == "game" && style.mascot != nil ? "\(minutes) min" : ""
        let clock = style.timed ? "<p>\(gameMinutes.isEmpty ? "" : gameMinutes + " · ")My time <span class=\"tline\"></span> min</p>"
            : gameMinutes.isEmpty ? "" : "<p>\(gameMinutes)</p>"
        // Cozy: the part's animal friend in a soft circle. Game: the pack's hero in a white circle.
        let friend = style.partMascots.isEmpty ? style.mascot : style.partMascots[(max(number, 1) - 1) % style.partMascots.count]
        let ring = style.skin == "cozy" ? (friend.map { "<div class=\"ring\">\($0)</div>" } ?? "")
            : style.skin == "game" ? (style.mascot.map { "<div class=\"ring gring\">\($0)</div>" } ?? "") : ""
        let tag = style.banded && style.mascot != nil ? "" : "<div class=\"tag\">\(minutes) MIN</div>"
        let chip = style.skin == "cozy" ? "<span class=\"chap\">\(escape(style.partLabel.uppercased())) \(number) · \(minutes) MIN</span>" : ""
        let badge = style.skin == "game"
            ? "<div class=\"badge\"><small>\(escape(style.partLabel.uppercased()))</small><b>\(number)</b></div>" : ""
        return "<div class=\"pband \(style.partPalettes.isEmpty ? slot(number) : "c1")\">"
            + "<i class=\"dot\" style=\"width:160px;height:160px;right:-40px;top:-70px\"></i>"
            + "<i class=\"dot\" style=\"width:66px;height:66px;right:170px;bottom:-34px\"></i>"
            + badge + "<div class=\"text\">\(chip)<h1>\(escape(title))</h1>\(clock)</div>" + tag + ring + "</div>"
    }

    // The title page, after the v1 Game and Cozy covers: a big two-tone title on a band
    // with sparkles and the character, then the name box, the plan as coloured cards with
    // stars to colour, and a cheer at the bottom.
    static func posterCoverHTML(_ cover: CoverInfo, metrics: BlockMetrics) -> String {
        let style = metrics.style
        // The title on two balanced lines (the split that keeps the longer line shortest), the
        // second in the accent colour, as big as the longer line allows.
        let words = cover.title.uppercased().split(separator: " ").map(String.init)
        var first = words.joined(separator: " "), last = ""
        if words.count > 1 {
            var shortest = Int.max
            for cut in 1..<words.count {
                let top = words[..<cut].joined(separator: " "), bottom = words[cut...].joined(separator: " ")
                if max(top.count, bottom.count) < shortest {
                    shortest = max(top.count, bottom.count)
                    (first, last) = (top, bottom)
                }
            }
        }
        // Poppins ExtraBold capitals are about 0.68em wide; the words get about 360px beside the
        // character, or the whole width without one.
        let room = style.mascot == nil ? 520.0 : 360.0
        let longest = Double(max(first.count, last.count, 1))
        var size = max(26, min(56, Int(room / (0.68 * longest))))
        if style.deco < 2 { size = min(size, 36) }          // toned down: a smaller title
        let title = "<div class=\"cv-title\" style=\"font-size:\(size)px\">\(escape(first))"
            + (last.isEmpty ? "" : "<span>\(escape(last))</span>") + "</div>"
        // Playfulness decides the words: the motto and cheer from 2, the themed name box and plan
        // heading only at 3. The "new today" pill always shows; it's information, not decoration.
        let tagline = style.deco >= 2 ? cover.tagline : nil
        let cheer = style.deco >= 2 ? cover.cheer : nil
        let nameLabel = style.deco >= 3 ? cover.nameLabel : nil
        let planHeading = style.deco >= 3 ? cover.planHeading : nil
        let line2 = [cover.gradeLine, tagline].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "  ·  ")
        let sparks = [("left:16px;top:22px", 13), ("left:330px;top:34px", 11), ("right:44px;top:30px", 12), ("left:250px;bottom:30px", 10)]
            .map { "<span class=\"spark\" style=\"\($0.0);font-size:\($0.1)px\">✦</span>" }.joined()
        let hero = "<div class=\"cv-hero\">"
            + "<i class=\"dot\" style=\"width:150px;height:150px;left:-50px;top:-60px\"></i>"
            + "<i class=\"dot\" style=\"width:170px;height:170px;right:-40px;bottom:-80px\"></i>" + sparks
            + "<div class=\"cv-words\">" + title
            + (cover.subtitle.map { "<p class=\"l1\">\(escape($0))</p>" } ?? "")
            + (line2.isEmpty ? "" : "<p class=\"l2\">\(escape(line2))</p>")
            + (cover.highlight.map { "<div class=\"new\">\(escape($0))</div>" } ?? "") + "</div>"
            + (style.mascot.map { "<div class=\"cv-char\">\($0)</div>" } ?? "") + "</div>"

        let stars = planIcons(style.icons)
        let stages = cover.parts.enumerated().map { index, part in
            let detail = [part.minutes.map { "\($0) min" }, part.summary].compactMap { $0 }.joined(separator: "  ·  ")
            return "<div class=\"stage \(slot(index + 1))\"><span class=\"num\">\(index + 1)</span>"
                + "<div class=\"st\"><h4>\(escape(part.title))</h4><p>\(escape(detail))</p></div>"
                + "<div class=\"stars\">\(stars)</div></div>"
        }.joined()
        let minutes = cover.totalMinutes > 0 ? " (\(cover.totalMinutes) minutes)" : ""
        let building = cover.buildingOn.map {
            "<div class=\"cv-build\"><span class=\"tab\">BUILDING ON LAST TIME</span><p>\(escape($0))</p></div>"
        } ?? ""
        let body = "<div class=\"cv-body\">"
            + "<div class=\"namebox\">\(escape(nameLabel ?? "Name")): <span></span></div>"
            + "<h3>\(escape(planHeading ?? "Today's plan"))\(minutes)</h3>"
            + "<div class=\"stages\">\(stages)</div>" + building
            + (cheer.map { "<p class=\"cv-cheer\">\(escape($0))</p>" } ?? "") + "</div>"
        // Five or more parts: a shorter band and tighter cards, so it all fits on one page.
        return "<div class=\"poster\(cover.parts.count > 4 ? " compact" : "")\">" + hero + body + "</div>"
    }

    // The certificate, after the v1 design: a double border, twinkles, the character (or a
    // big star holding the award), the name line, five stars, and date and tutor lines.
    static func certificateHTML(title: String, packTitle: String, tutor: String, metrics: BlockMetrics) -> String {
        let star = "<path d=\"M12 1.8l3.05 6.55 7.15.82-5.3 4.86 1.45 7.07L12 17.55l-6.35 3.55 1.45-7.07-5.3-4.86 7.15-.82z\"/>"
        let twinkles = [("left:30px;top:44px", 22), ("left:120px;top:20px", 16), ("right:30px;top:44px", 22), ("right:120px;top:20px", 16)]
            .map { "<svg class=\"twinkle\" viewBox=\"0 0 24 24\" style=\"\($0.0);width:\($0.1)px;height:\($0.1)px\">\(star)</svg>" }.joined()
        // A short award title fits inside the star; a longer one ("Periodic Trends Achievement")
        // goes underneath it, like the character version, so it never spills over the points.
        let words = title.split(separator: " ")
        let fitsInStar = words.count <= 3 && words.allSatisfy { $0.count <= 8 } && title.count <= 22
        let medal = metrics.style.mascot.map { "<div class=\"medal\">\($0)</div><h2>\(escape(title))</h2>" }
            ?? (fitsInStar
                ? "<div class=\"medal star\"><svg viewBox=\"0 0 24 24\">\(star)</svg><span>\(escape(title))</span></div>"
                : "<div class=\"medal star\"><svg viewBox=\"0 0 24 24\">\(star)</svg></div><h2>\(escape(title))</h2>")
        let five = String(repeating: "<svg viewBox=\"0 0 24 24\">\(star)</svg>", count: 5)
        return "<div class=\"cert2\">" + twinkles
            + "<h1>Certificate</h1><small>\(escape(metrics.style.certificateSubtitle))</small>" + medal
            + "<p class=\"to\">This certificate proudly belongs to</p><div class=\"name\"></div>"
            + "<p class=\"for\">for finishing <b>\(escape(packTitle))</b></p>"
            + "<div class=\"stars\">\(five)</div>"
            + "<div class=\"sign\"><span>Date:</span><i></i><span>Tutor:</span><i>\(escape(tutor))</i></div>"
            + "</div>"
    }

    // The plan cards' rating, in the brief's choice: 3 stars or hearts to colour, 3 faces
    // (unhappy, okay, happy) to circle, or 1–3 to circle.
    static func planIcons(_ icons: String) -> String {
        switch icons {
        case "hearts": return String(repeating: "<svg class=\"icon\"><use href=\"#heart\"/></svg>", count: 3)
        case "faces": return [1, 3, 5].map { "<svg class=\"icon\"><use href=\"#face\($0)\"/></svg>" }.joined()
        case "circles": return (1...3).map { "<span class=\"rate-num\">\($0)</span>" }.joined()
        default: return String(repeating: "<svg class=\"icon\"><use href=\"#star\"/></svg>", count: 3)
        }
    }

    // Five rating icons in the brief's choice: stars, hearts, faces (unhappy to happy) or 1–5.
    static func ratingIcons(_ icons: String) -> String {
        (1...5).map { index in
            switch icons {
            case "hearts": return "<svg class=\"icon\"><use href=\"#heart\"/></svg>"
            case "faces": return "<svg class=\"icon\"><use href=\"#face\(index)\"/></svg>"
            case "circles": return "<span class=\"rate-num\">\(index)</span>"
            default: return "<svg class=\"icon\"><use href=\"#star\"/></svg>"
            }
        }.joined()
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
            ("gap", m.gap), ("sec-space", m.sectionSpace), ("num-w", m.numberWidth),
            ("fs", m.fontSize), ("lh", m.lineHeight), ("fs-s", m.smallSize), ("lh-s", m.smallLine),
            ("fs-title", m.titleSize), ("lh-title", m.titleLine),
            ("fs-head", m.headingSize), ("lh-head", m.headingLine), ("fs-sum", m.sumSize),
            ("namedate-h", m.nameDateHeight), ("box-w", m.answerBoxWidth), ("box-h", m.answerBoxHeight),
            ("sum-row", m.sumRowHeight), ("vsum", m.verticalSumHeight),
            ("chip-h", m.chipHeight), ("chip-gap", m.chipGap), ("chip-row-gap", m.chipRowGap),
            ("fill-line", m.fillLine), ("write-line", m.writingLine), ("score-h", m.scoreStripHeight),
            ("bingo-cell", m.bingoCell), ("band-h", m.bandHeight),
        ]
        return values
            .map { "--\($0.0):\(px($0.1))" }
            .joined(separator: ";") + ";--key-cols:\(m.keyColumns);" + m.style.cssVariables
    }

    static func px(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))px" : "\(value)px"
    }

    // Escaped text with its line breaks kept.
    static func lines(_ text: String) -> String {
        escape(text.trimmingCharacters(in: .whitespacesAndNewlines)).replacingOccurrences(of: "\n", with: "<br>")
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
    <symbol id="heart" viewBox="0 0 24 24"><path d="M12 20.5s-7.5-4.6-9.2-9.3C1.6 7.8 3.8 4.5 7.2 4.5c2 0 3.6 1.1 4.8 2.8 1.2-1.7 2.8-2.8 4.8-2.8 3.4 0 5.6 3.3 4.4 6.7-1.7 4.7-9.2 9.3-9.2 9.3z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/></symbol>
    <symbol id="face1" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M8 16.8Q12 13 16 16.8"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="face2" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M8.5 16.2Q12 14.4 15.5 16.2"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="face3" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M8.5 15.5H15.5"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="face4" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M8.5 14.6Q12 16.6 15.5 14.6"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="face5" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M7.8 14Q12 18.4 16.2 14"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    </svg>
    """
}
