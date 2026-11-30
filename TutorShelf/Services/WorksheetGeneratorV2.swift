import Foundation
import PDFKit

// Engine v2: Claude writes each part's content as short JSON (all parts at the same time),
// then the app computes, lays out, draws and prints it. Turned on by the "New engine (beta)"
// switch on the plan screen; v1 (WorksheetGenerator) stays the default.

// The finished v2 pack, saved with the worksheet so it can be rebuilt later.
struct GeneratedPackV2: Codable {
    var engine = 2
    var plan: PackPlan
    var parts: [PartContent]
    var styleNote: String? = nil   // the shared look and voice every designed part followed (never printed)
}

@MainActor
enum WorksheetGeneratorV2 {

    static func write(plan: PackPlan, student: Student, lesson: Lesson,
                      progress: @escaping (String) -> Void) async throws -> (pack: GeneratedPackV2, pdf: Data, tutorPDF: Data) {
        let packStarted = ContinuousClock.now
        // Claude designs each part's pages itself (design-prompt.txt). The fixed question types
        // (content-prompt.txt) are kept for quick fixes to packs made before this.
        let designed = true   // was the "Claude designs the pages" beta switch; now always on
        let system = try WorksheetGenerator.resource(designed ? "design-prompt" : "content-prompt", "txt")
        let base = try request(student: student, lesson: lesson, plan: plan)

        // 0. Designed packs: one quick shared style note first, so parts written side by side
        // still feel like one pack (same voice, theme thread, bar pattern and colours).
        // Parts are all sent at once, so none could read the instructions from the cache. One tiny
        // request first puts them there (alongside the style note), and every part reads them
        // at the cheaper cached price.
        async let warmed: Void = ClaudeClient.warm(system: system, needed: plan.parts.count > 1)
        var styleNote: String?
        if designed {
            progress("Choosing the pack's look…")
            styleNote = await Self.styleNote(context: base)
        }
        await warmed
        let context = withStyleNote(base, styleNote) + pageSpace(metrics(for: student, plan: plan))

        // 1. Content: one request per part, all at the same time.
        let total = plan.parts.count
        var written: [Int: PartContent] = [:]
        progress("Writing the questions… 0 of \(total) done")
        try await withThrowingTaskGroup(of: (Int, PartContent).self) { group in
            for index in plan.parts.indices {
                group.addTask {
                    (index, try await content(part: index, plan: plan, system: system, context: context, designed: designed))
                }
            }
            for try await (index, part) in group {
                written[index] = part
                progress("Writing the questions… \(written.count) of \(total) done")
            }
        }
        // Bingo is for math only, whatever the reply asked for.
        let mathLesson = isMath(student: student, lesson: lesson)
        let bingoOK = bingoAllowed(student: student, lesson: lesson)
        var parts = plan.parts.indices.compactMap { written[$0] }.map { part -> PartContent in
            var part = part
            if !bingoOK || part.isDesigned { part.bingo = false }
            return part
        }
        var packMetrics = metrics(for: student, plan: plan)
        packMetrics.style.scratchLabel = mathLesson ? "Working space" : "Notes"
        packMetrics.style.math = mathLesson && student.level != "Secondary"   // K–7: boxes grow, not writing

        // Designed parts whose last page is under-filled get more questions before anything else.
        if designed {
            parts = await topUp(parts, plan: plan, system: system, context: context,
                                metrics: packMetrics, progress: progress)
        }
        #if DEBUG
        print("⏱ v2 content: \(Stopwatch.seconds(since: packStarted))")
        saveLastPack(GeneratedPackV2(plan: plan, parts: parts, styleNote: styleNote))   // so the layout can be re-run for free
        #endif

        // 2–5. Measure, lay out, draw and print. MathEngine already checked every arithmetic
        // item while decoding; the answers go into the answer key in M4.
        progress("Laying out the pages…")
        let (layout, pdf, tutorPDF) = try await render(parts: parts, title: plan.title,
                                                       certificate: certificate(for: plan, student: student),
                                                       cover: cover(for: plan, level: student.level, gradeLine: gradeLine(student: student, lesson: lesson)),
                                                       metrics: packMetrics)

        #if DEBUG
        // Per part: what was asked for and what came back, to see where extra pages come from.
        for (index, part) in parts.enumerated() {
            let minutes = plan.parts[index].minutes ?? 10
            let items = part.isDesigned ? (part.answers?.count ?? 0) : part.sections.reduce(0) { $0 + $1.items.count }
            let pagesUsed = layout.pages.filter { $0.partTitle == Self.partTitle(part.title) }.count
            print("v2 part \(index + 1) \"\(part.title)\": \(minutes) min, asked for \(pages(forMinutes: minutes)) "
                  + "page\(pages(forMinutes: minutes) == 1 ? "" : "s"), got \(items) items → \(pagesUsed) pages")
        }
        print("⏱ v2 whole pack: \(Stopwatch.seconds(since: packStarted)) · \(layout.pages.count) pages")
        #endif
        // Save the content as laid out (after any trimming), so the answer key will match the pages.
        return (GeneratedPackV2(plan: plan, parts: layout.parts, styleNote: styleNote), pdf, tutorPDF)
    }

    // Measures the blocks, lays out the pages, draws them and makes both PDFs. Never calls Claude,
    // so it can be re-run on saved content for free (see EngineV2Debug).
    // One render: the tutor copy is every page plus the answer key; the student copy is the
    // same PDF without the key pages, so page numbers match in both.
    static func render(parts rawParts: [PartContent], title: String, certificate: String? = nil, cover: CoverInfo? = nil,
                       metrics base: BlockMetrics = .standard) async throws -> (layout: PackLayout, pdf: Data, tutorPDF: Data) {
        let started = ContinuousClock.now
        // The app numbers the parts itself, so a title like "Level 1: Learn the Moves" loses its
        // own number (also fixes packs saved before this).
        let parts = rawParts.map { part in
            var part = part
            part.title = partTitle(part.title)
            // Math stays visual: spare room goes to work boxes and pictures, never more writing lines.
            if base.style.math, let blocks = part.designed {
                part.designed = blocks.map { block in
                    var block = block
                    block.grow = min(DesignedBlock.growSpaces(in: block.html, writing: false), 4)
                    return block
                }
            }
            return part
        }
        // The toolkit plus any CSS Claude wrote for its designed parts.
        let css = try BlockRenderer.stylesheet() + "\n" + parts.compactMap(\.css).joined(separator: "\n")
        let partLabel = base.style.partLabel
        let metrics = try await BlockMeasurer().measure(parts, metrics: base, css: css,
                                                        packTitle: title, partLabel: partLabel)
        let tutorName = UserDefaults.standard.string(forKey: "tutorName") ?? ""   // signs the certificate
        let layout = Paginator.layout(parts: parts, metrics: metrics, packTitle: title, partLabel: partLabel,
                                      certificate: certificate, tutorName: tutorName, cover: cover)
        let html = BlockRenderer.document(for: layout, title: title, css: css, metrics: metrics,
                                          includeAnswerKey: true)
        let totalPages = layout.pages.count + layout.keyPages.count

        let renderer = WorksheetRenderer()
        try await renderer.load(html: html)
        #if DEBUG
        let overflowing = try await renderer.overflowingPages()
        print(overflowing.isEmpty ? "✅ v2: every page fits"
                                  : "⚠️ v2: pages \(overflowing.map { $0 + 1 }) ran long and were shrunk")
        if layout.trimmedItems > 0 {
            print("v2: \(layout.trimmedItems) questions dropped so parts fit their pages")
        }
        #endif
        try await renderer.shrinkOverflowingPages(below: totalPages)   // the safety net
        let tutorPDF = try await renderer.makePDF(pageCount: totalPages)
        let pdf = firstPages(of: tutorPDF, count: layout.pages.count)
        #if DEBUG
        print("⏱ v2 measure, layout and PDF: \(Stopwatch.seconds(since: started))")
        #endif
        return (layout, pdf, tutorPDF)
    }

    // The student copy: the tutor copy without the answer key pages at the end.
    static func firstPages(of pdf: Data, count: Int) -> Data {
        guard let document = PDFDocument(data: pdf) else { return pdf }
        while document.pageCount > count {
            document.removePage(at: document.pageCount - 1)
        }
        return document.dataRepresentation() ?? pdf
    }

    #if DEBUG
    // The last pack's content exactly as Claude wrote it, kept for EngineV2Debug.
    static var lastPackURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("last-v2-pack.json")
    }

    static func saveLastPack(_ pack: GeneratedPackV2) {
        try? JSONEncoder().encode(pack).write(to: lastPackURL)
    }
    #endif

    // The certificate page. Secondary students only get one when the tutor turns it on in their
    // worksheet style (Edit, Ending: Certificate); everyone else follows the plan.
    static func certificate(for plan: PackPlan, student: Student) -> String? {
        guard let title = plan.certificate, !title.isEmpty else { return nil }
        if student.level == "Secondary" {
            guard let brief = student.designBrief, brief.editedByTutor == true,
                  brief.endings.contains("certificate") else { return nil }
        }
        return title
    }

    // MARK: - Style note

    // A short note on the pack's voice, theme thread, section bars and colours, from the fast
    // model. Never printed. nil if it fails: the parts are still written, just without it.
    static func styleNote(context: String) async -> String? {
        guard let system = try? WorksheetGenerator.resource("style-note-prompt", "txt"),
              let reply = try? await ClaudeClient.ask(system: system, prompt: context, maxTokens: 1000, timeout: 45,
                                                      model: ClaudeClient.fastModel, effort: "low", label: "style note") else { return nil }
        let note = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        #if DEBUG
        print("v2 style note:\n\(note)")
        #endif
        return note.isEmpty ? nil : String(note.prefix(1500))
    }

    // The real page space for this student's level and needs, so Claude plans each part to fit
    // instead of guessing ("Primary is about 20% bigger").
    static func pageSpace(_ metrics: BlockMetrics) -> String {
        // Game and cozy bands start at the paper's top edge, so they also use the top margin.
        let band = metrics.style.banded ? metrics.bandHeight - metrics.marginTop : metrics.headingLine + metrics.gap
        let first = Int(metrics.contentHeight - band - metrics.nameDateHeight - metrics.scoreStripHeight - 3 * metrics.gap)
        let later = Int(metrics.contentHeight - metrics.gap)
        return """


        PAGE SPACE FOR THIS STUDENT (use these instead of the general numbers in your instructions):
        The first page of each part holds about \(first)px of blocks; each later page about \(later)px.
        This student's sizes: text \(Int(metrics.fontSize))px on \(Int(metrics.lineHeight))px lines, answer boxes \(Int(metrics.answerBoxHeight))px tall, writing lines \(Int(metrics.writingLine))px apart. Scale the rough block heights in your instructions by these sizes, and plan each part to fill its pages without running over.
        """
    }

    static func withStyleNote(_ context: String, _ note: String?) -> String {
        guard let note, !note.isEmpty else { return context }
        return context + """


        PACK STYLE NOTE (shared by every part of this pack so it feels like one piece; follow it, never print it):
        \(note)
        """
    }

    // Asks for one part's content. If the reply can't be read, or has no questions, asks once more.
    static func content(part index: Int, plan: PackPlan, system: String, context: String,
                        designed: Bool = false) async throws -> PartContent {
        let planned = plan.parts[index]
        let minutes = planned.minutes ?? 10
        let prompt = """
        WRITE PART \(index + 1) OF \(plan.parts.count)
        Title: \(planned.title)
        Minutes: \(minutes)
        Pages: \(pages(forMinutes: minutes))
        What it covers: \(planned.summary ?? "see the plan")

        \(context)
        """
        let label = "v2 part \(index + 1)"

        for attempt in 1...2 {
            // Designed pages are HTML, so the replies are longer and take longer.
            let reply = try await ClaudeClient.ask(system: system, prompt: prompt,
                                                   maxTokens: designed ? 24000 : 4000, timeout: designed ? 420 : 90,
                                                   // The first try thinks fully. If it failed (usually by thinking so
                                                   // long the page was cut off), the retry thinks less and finishes.
                                                   effort: attempt == 1 ? nil : "medium",
                                                   label: attempt == 1 ? label : "\(label) retry")
            // Designed parts: on the last try, a cut-off reply still gives its finished blocks.
            let decoded = try? WorksheetGenerator.decode(PartContent.self, from: reply, step: label,
                                                         salvage: designed && attempt == 2)
            #if DEBUG
            if decoded == nil { print("❌ \(label): couldn't read the reply (\(reply.count) characters), asking again") }
            #endif
            if var part = decoded,
               designed ? part.isDesigned : part.sections.contains(where: { !$0.items.isEmpty }) {
                // The approved plan decides titles and minutes, whatever the reply says.
                part.title = planned.title
                part.minutes = planned.minutes ?? part.minutes
                return part
            }
        }
        throw GeneratorError.unreadableReply("questions for part \(index + 1)")
    }

    // MARK: - Quick fix

    // Rewrites only the chosen parts with the tutor's note, all at the same time, then lays the
    // pack out again. Parts keep the way they were written (designed or not).
    static func fix(pack: GeneratedPackV2, parts chosen: Set<Int>, note: String, student: Student, lesson: Lesson,
                    progress: @escaping (String) -> Void) async throws -> (pack: GeneratedPackV2, pdf: Data, tutorPDF: Data) {
        let plan = pack.plan
        let base = try withStyleNote(request(student: student, lesson: lesson, plan: plan), pack.styleNote)
            + pageSpace(metrics(for: student, plan: plan))
        let context = base + """


        THE TUTOR'S CHANGE FOR THIS REWRITE (follow it above everything else):
        \(note)
        The tutor saw the first version of this part and asked for this change. Keep the theme and style; fix what they asked.
        """
        var parts = pack.parts
        let indices = chosen.filter { parts.indices.contains($0) }.sorted()
        progress("Rewriting \(indices.count) part\(indices.count == 1 ? "" : "s")…")
        try await withThrowingTaskGroup(of: (Int, PartContent).self) { group in
            for index in indices {
                let designed = parts[index].isDesigned
                let system = try WorksheetGenerator.resource(designed ? "design-prompt" : "content-prompt", "txt")
                group.addTask {
                    (index, try await content(part: index, plan: plan, system: system, context: context, designed: designed))
                }
            }
            for try await (index, part) in group {
                parts[index] = part
            }
        }
        let mathLesson = isMath(student: student, lesson: lesson)
        let bingoOK = bingoAllowed(student: student, lesson: lesson)
        parts = parts.map { part in
            var part = part
            if !bingoOK || part.isDesigned { part.bingo = false }
            return part
        }
        var packMetrics = metrics(for: student, plan: plan)
        packMetrics.style.scratchLabel = mathLesson ? "Working space" : "Notes"
        packMetrics.style.math = mathLesson && student.level != "Secondary"   // K–7: boxes grow, not writing
        if parts.contains(where: \.isDesigned) {
            let system = try WorksheetGenerator.resource("design-prompt", "txt")
            let rewritten = await topUp(indices.map { parts[$0] }, plan: plan, system: system, context: context,
                                        metrics: packMetrics, progress: progress)
            for (offset, index) in indices.enumerated() where offset < rewritten.count {
                parts[index] = rewritten[offset]
            }
        }
        progress("Laying out the pages…")
        let (layout, pdf, tutorPDF) = try await render(parts: parts, title: plan.title, certificate: certificate(for: plan, student: student),
                                                       cover: cover(for: plan, level: student.level,
                                                                    gradeLine: gradeLine(student: student, lesson: lesson)),
                                                       metrics: packMetrics)
        let fixed = GeneratedPackV2(plan: plan, parts: layout.parts, styleNote: pack.styleNote)
        #if DEBUG
        saveLastPack(fixed)
        #endif
        return (fixed, pdf, tutorPDF)
    }

    // MARK: - Top-up for designed parts

    // Measures each designed part as laid out. A part whose last page is more than 30% empty
    // gets one follow-up request for more activities in the same style, to fill that gap.
    // If a top-up fails, the part is kept as it was.
    static func topUp(_ parts: [PartContent], plan: PackPlan, system: String, context: String,
                      metrics base: BlockMetrics, progress: @escaping (String) -> Void) async -> [PartContent] {
        guard parts.contains(where: \.isDesigned),
              let css = try? BlockRenderer.stylesheet() + "\n" + parts.compactMap(\.css).joined(separator: "\n"),
              let metrics = try? await BlockMeasurer().measure(parts, metrics: base, css: css) else { return parts }
        // The lesson time sets how much there is to do. A part that runs a little long is spread
        // over its pages (Paginator.balance), never padded. Only a part Claude made too short gets
        // more questions, and only one far too long for its minutes (over 1.5×) gets trimmed.
        var parts = parts
        var gaps: [Int: Double] = [:]
        for (index, original) in parts.enumerated() where original.isDesigned {
            let minutes = plan.parts.indices.contains(index) ? (plan.parts[index].minutes ?? 10) : 10
            let budget = pages(forMinutes: minutes)
            func laidOut(_ part: PartContent) -> [LaidOutPage] {
                Paginator.paginate(Paginator.blocks(for: part, number: index + 1, metrics: metrics).blocks,
                                   partTitle: part.title, metrics: metrics)
            }
            var part = original
            var pagesUsed = laidOut(part)
            let limit = Double(budget) * metrics.contentHeight * 1.5
            while pagesUsed.reduce(0.0, { $0 + $1.usedHeight }) > limit, let shorter = part.droppingDesignedBlock() {
                part = shorter
                pagesUsed = laidOut(part)
            }
            // Spilled just over onto an extra page (a lone question and lots of empty space):
            // drop one or two activities from an earlier section so it fits its pages again.
            if pagesUsed.count > budget, let last = pagesUsed.last, last.usedHeight < metrics.contentHeight * 0.4 {
                var shorter = part
                for _ in 1...2 {
                    guard let next = shorter.droppingDesignedBlock() else { break }
                    shorter = next
                    let attempt = laidOut(shorter)
                    if attempt.count <= budget {
                        part = shorter
                        pagesUsed = attempt
                        break
                    }
                }
            }
            #if DEBUG
            if part != original { print("v2 part \(index + 1): too much for \(minutes) min, trimmed to \(pagesUsed.count) pages") }
            #endif
            parts[index] = part
            guard let last = pagesUsed.last else { continue }
            let empty = metrics.contentHeight - last.usedHeight
            if pagesUsed.count < budget {
                gaps[index] = empty + Double(budget - pagesUsed.count) * metrics.contentHeight
            } else if pagesUsed.count == budget && empty > metrics.contentHeight * 0.3 {
                gaps[index] = empty
            } else if pagesUsed.count > budget && empty > metrics.contentHeight * 0.4 {
                // Still spilling onto a mostly empty page: fill it with a real section, not a
                // "Working space" box.
                gaps[index] = empty
            }
        }
        guard !gaps.isEmpty else { return parts }
        progress("Adding more questions so every page is full…")
        var result = parts
        await withTaskGroup(of: (Int, PartContent?).self) { group in
            for (index, empty) in gaps {
                let part = parts[index]
                group.addTask {
                    (index, await moreContent(for: part, index: index, empty: empty, plan: plan, system: system, context: context))
                }
            }
            for await (index, more) in group {
                if let more { result[index] = more }
            }
        }
        return result
    }

    static func moreContent(for part: PartContent, index: Int, empty: Double, plan: PackPlan,
                            system: String, context: String) async -> PartContent? {
        let next = ((part.answers ?? []).map(\.n).max() ?? 0) + 1
        let existing = (part.designed ?? []).map(\.html).joined(separator: "\n")
        let prompt = """
        TOP UP PART \(index + 1) OF \(plan.parts.count): \(part.title)
        You already designed this part (its blocks are below), but its last page still has about \(Int(empty))px of empty space.
        Design ONE more full-width section (a section bar plus one activity, following the page rules) on this part's focus, sized to fill about \(Int(empty * 0.9))px, in the same style, colours and theme, a step harder than the last section. Make it roomy (big answer spaces) rather than many small questions. Number the new questions from \(next).
        Reply with ONE JSON object and nothing else: { "blocks": [ … ], "answers": [ … ] }

        THE BLOCKS YOU ALREADY DESIGNED:
        \(existing)

        \(context)
        """
        let label = "v2 part \(index + 1) top-up"
        guard let reply = try? await ClaudeClient.ask(system: system, prompt: prompt, maxTokens: 8000, timeout: 240, effort: "medium", label: label),
              let more = try? WorksheetGenerator.decode(DesignedTopUp.self, from: reply, step: label),
              !more.blocks.isEmpty else {
            #if DEBUG
            print("⚠️ \(label): no extra blocks, keeping the part as it was")
            #endif
            return nil
        }
        var part = part
        part.designed = (part.designed ?? []) + more.blocks
        part.answers = (part.answers ?? []) + more.answers
        return part
    }

    // "Level 1: Learn the Moves" → "Learn the Moves". The app adds "Level 2 ·" itself, so a
    // number in the plan's title would show twice (and can be off by one).
    static func partTitle(_ title: String) -> String {
        let pattern = #"^\s*(level|part|chapter|round|stage|mission|quest|step|section)\s*\d+\s*[:.\-–—·)]\s*"#
        guard let range = title.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else {
            return title
        }
        let rest = String(title[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? title : rest
    }

    // The title page, from the approved plan.
    // Under each part: the plan's short line for the student. Without one (older plans), Primary
    // and Intermediate students get just the titles, since the tutor's summary is too wordy for
    // them; Secondary students get the summary.
    static func cover(for plan: PackPlan, level: String = "Intermediate", gradeLine: String? = nil) -> CoverInfo {
        let label = plan.partLabel ?? "Part"
        let parts = plan.parts.enumerated().map { index, part in
            let line = part.studentLine?.trimmingCharacters(in: .whitespaces)
            let summary = (line?.isEmpty == false) ? line : (level == "Secondary" ? part.summary : nil)
            return CoverInfo.Part(label: "\(label) \(index + 1)", title: partTitle(part.title), minutes: part.minutes,
                                  summary: summary)
        }
        let building = plan.buildingOn?.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = plan.coverWords
        func clean(_ text: String?) -> String? {
            let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines)
            return (trimmed?.isEmpty ?? true) ? nil : trimmed
        }
        return CoverInfo(title: plan.title, subtitle: plan.subtitle, parts: parts,
                         buildingOn: (building?.isEmpty ?? true) ? nil : building,
                         gradeLine: gradeLine, tagline: clean(words?.tagline), highlight: clean(words?.highlight),
                         nameLabel: clean(words?.nameLabel), planHeading: clean(words?.planHeading), cheer: clean(words?.cheer))
    }

    // "Grade 5 Math", from the profile and the lesson's subject.
    static func gradeLine(student: Student, lesson: Lesson? = nil) -> String? {
        let grade = student.grade.trimmingCharacters(in: .whitespaces)
        guard !grade.isEmpty else { return nil }
        let prefix = grade.lowercased().hasPrefix("grade") || grade.lowercased().hasPrefix("k") ? grade : "Grade \(grade)"
        let subject = (lesson?.roadmapTopic?.track ?? (student.tracks.count == 1 ? student.tracks.first : nil))?.name
            ?? student.subjects.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) }
        return [prefix, subject].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    // The sizes for the student's level and the look from their brief: the skin (plain only
    // when the brief says so; otherwise the style picked on the plan screen), the plan's colours
    // at the brief's colour level, and the brief's rating icons.
    static func needs(for student: Student) -> StudentNeeds {
        StudentNeeds(learningStyle: student.learningStyle, notes: student.notes)
    }

    static func metrics(for student: Student, plan: PackPlan) -> BlockMetrics {
        let brief = student.designBrief
        let skin = brief?.skin == "plain" ? "plain" : student.worksheetStyle.lowercased()
        var metrics = BlockMetrics.forLevel(student.level)
        metrics.style = PageStyle.make(skin: skin, planPalette: plan.palette,
                                       colorLevel: brief?.colorLevel ?? "balanced",
                                       icons: brief?.iconStyle ?? "stars",
                                       partLabel: plan.partLabel ?? "Part",
                                       favorites: student.favoriteColors,
                                       tone: brief?.resolvedTone(level: student.level)
                                           ?? DesignBrief.defaultTone(skin: skin, level: student.level),
                                       rotation: student.worksheets.count)
        // What the student likes, wherever the tutor wrote it: interests, the brief's theme, notes.
        let likes = [student.interests, brief?.theme ?? "", student.notes].joined(separator: ". ")
        let mascotName = Mascots.name(plan: plan, brief: brief, interests: student.interests, likes: likes,
                                      skin: metrics.style.skin, level: student.level)
        metrics.style.mascot = Mascots.svg(mascotName, skin: metrics.style.skin)
        if metrics.style.skin == "cozy" {
            metrics.style.partMascots = Mascots.friends(main: mascotName, interests: likes, level: student.level)
                .compactMap { Mascots.svg($0, skin: "cozy") }
        }
        // Roomier pages, reading support, and for a student who gets anxious with tests no clock
        // and no score out of N, whatever the plan says.
        // How decorated the pages are: playfulness 3 → 1, 4 → 2, 5 → 3; Secondary at most 1.
        let playful = brief?.playfulness ?? 4
        var deco = playful >= 5 ? 3 : playful == 4 ? 2 : 1
        if student.level == "Secondary" { deco = min(deco, 1) }
        metrics.style.deco = deco
        if deco >= 2, let words = plan.coverWords {
            func label(_ text: String?) -> String? {
                let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return trimmed.isEmpty || trimmed.count > 22 ? nil : trimmed
            }
            metrics.style.tipLabel = label(words.tipLabel) ?? metrics.style.tipLabel
            metrics.style.lessonLabel = label(words.lessonLabel) ?? metrics.style.lessonLabel
            metrics.style.scoreLabel = label(words.scoreLabel) ?? metrics.style.scoreLabel
        }

        let studentNeeds = Self.needs(for: student)
        metrics.apply(studentNeeds)
        // "Likes timers" in the profile always gets the time box; the plan can add it too.
        let likesTimers = (student.learningStyle + " " + student.notes).lowercased().contains("timer")
        metrics.style.timed = (plan.timed == true || likesTimers) && !studentNeeds.anxious
        metrics.style.scratchLabel = student.subjects.lowercased().contains("math") ? "Working space" : "Notes"
        metrics.style.showScore = !studentNeeds.anxious
        if student.level == "Secondary" { metrics.style.certificateSubtitle = "of achievement" }
        return metrics
    }

    // Bingo is for math lessons with Primary (K–3) students only.
    static func bingoAllowed(student: Student, lesson: Lesson) -> Bool {
        student.level == "Primary" && isMath(student: student, lesson: lesson)
    }

    // Whether this lesson is math, from its roadmap track (or the student's only track), or else
    // from the lesson topic. Used to keep bingo to math sheets.
    static func isMath(student: Student, lesson: Lesson) -> Bool {
        let track = lesson.roadmapTopic?.track ?? (student.tracks.count == 1 ? student.tracks.first : nil)
        var words = [track?.name, lesson.roadmapTopic?.title, lesson.topic].compactMap { $0 }
        if track == nil { words.append(student.subjects) }
        let text = words.joined(separator: " ").lowercased()
        // A known non-math subject wins, so "English" with a math-sounding topic stays English.
        let otherSubjects = ["english", "reading", "writing", "phonics", "spelling", "grammar", "french",
                             "science", "chemistry", "biology", "physics", "history", "piano", "music"]
        if let name = track?.name.lowercased(), otherSubjects.contains(where: { name.contains($0) }) {
            return false
        }
        let mathWords = ["math", "algebra", "geometry", "calculus", "arithmetic", "numeracy", "fraction",
                         "decimal", "integer", "multipl", "divid", "addition", "subtract", "times table"]
        return mathWords.contains { text.contains($0) }
    }

    // About one printed page per 12 minutes of a part, so longer lessons get more pages:
    // 10 min → 1, 25 min → 2, 35 min → 3.
    static let minutesPerPage = 12.0

    static func pages(forMinutes minutes: Int) -> Int {
        max(1, Int((Double(minutes) / minutesPerPage).rounded()))
    }

    // The same student and lesson details v1 sends (with the name already removed),
    // minus v1's HTML class lists, which v2 doesn't need. Then the whole plan.
    static func request(student: Student, lesson: Lesson, plan: PackPlan) throws -> String {
        let full = try WorksheetGenerator.request(student: student, lesson: lesson)
        let details = full.range(of: "STUDENT (no name is shared)").map { String(full[$0.lowerBound...]) } ?? full
        return details + Self.needs(for: student).requestLines
            + "\n\nTHE WHOLE PLAN (write only your part):\n" + WorksheetGenerator.json(plan)
    }
}

// The reply to a top-up request: more blocks and their answers.
nonisolated struct DesignedTopUp: Decodable {
    var blocks: [DesignedBlock]
    var answers: [DesignedAnswer]

    nonisolated enum CodingKeys: String, CodingKey { case blocks, answers }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        blocks = (try? c.decode([DesignedBlock].self, forKey: .blocks)) ?? []
        answers = (try? c.decode([DesignedAnswer].self, forKey: .answers)) ?? []
    }
}
