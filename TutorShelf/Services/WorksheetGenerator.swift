import Foundation

// STEP: PLAN — the outline the tutor checks before any pages are written.
struct PackPlan: Codable {
    var title: String
    var subtitle: String?
    var theme: String?
    var defaultTheme: Bool?
    var partLabel: String?
    var timed: Bool?
    var reward: String?
    var certificate: String?
    var palette: [String: String]?
    var buildingOn: String?
    var parts: [GeneratedPart]
    var mascot: String?            // engine v2: the character's name from mascots.json, or "none"
    var coverWords: CoverWords?    // engine v2: the themed words on the title page
    var check: String?             // one line for the tutor: focus split and level, e.g. "Grammar 60% · Reading 40% · Grade 3, one step harder"
}

// Lenient reading: only the title and parts are required. Any other field Claude writes in an
// unexpected way (a number as text, null, a missing key) is skipped instead of failing the plan.
extension PackPlan {
    enum CodingKeys: String, CodingKey {
        case title, subtitle, theme, defaultTheme, partLabel, timed, reward, certificate, palette,
             buildingOn, parts, mascot, coverWords, check
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        parts = try c.decode([GeneratedPart].self, forKey: .parts)
        // Reads one optional field; if it's there but written oddly, skips it and says so in
        // the Xcode console, so a less tailored pack is never a mystery.
        func soft<T: Decodable>(_ type: T.Type, _ key: CodingKeys) -> T? {
            do {
                return try c.decodeIfPresent(T.self, forKey: key)
            } catch {
                #if DEBUG
                print("⚠️ plan: skipped \(key.stringValue) (written in an unexpected way)")
                #endif
                return nil
            }
        }
        subtitle = soft(String.self, .subtitle)
        theme = soft(String.self, .theme)
        defaultTheme = soft(Bool.self, .defaultTheme)
        partLabel = soft(String.self, .partLabel)
        timed = soft(Bool.self, .timed)
        reward = soft(String.self, .reward)
        certificate = soft(String.self, .certificate)
        palette = soft([String: String].self, .palette)
        buildingOn = soft(String.self, .buildingOn)
        mascot = soft(String.self, .mascot)
        coverWords = soft(CoverWords.self, .coverWords)
        check = soft(String.self, .check)
    }
}

// Engine v2: the title page's themed words ("Ninja name", "My belt chart"…). All optional.
struct CoverWords: Codable {
    var nameLabel: String?         // "Ninja name"
    var planHeading: String?       // "My belt chart"
    var tagline: String?           // "Basics first, big ninja brain!"
    var highlight: String?         // "NEW THIS WEEK: the double-double trick!"
    var cheer: String?             // "Mistakes are how ninjas get strong. Every try counts!"
    var tipLabel: String?          // "Ninja check" (instead of "Tip")
    var lessonLabel: String?       // "Sensei says" (instead of "Quick lesson")
    var scoreLabel: String?        // "Ninja power" (instead of "How did it go?")
}

struct GeneratedPart: Codable {
    var title: String
    var minutes: Int?
    var summary: String?
    var studentLine: String?       // engine v2: a few words for the student, shown on the title page
}

extension GeneratedPart {
    enum CodingKeys: String, CodingKey { case title, minutes, summary, studentLine }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        // "minutes": 10 or "10"
        minutes = (try? c.decodeIfPresent(Int.self, forKey: .minutes))
            ?? (try? c.decodeIfPresent(String.self, forKey: .minutes)).flatMap { Int($0.filter(\.isNumber)) }
        summary = try? c.decodeIfPresent(String.self, forKey: .summary)
        studentLine = try? c.decodeIfPresent(String.self, forKey: .studentLine)
    }
}

// STEP: FRONT and STEP: PART n replies.
struct FrontPages: Codable {
    var cover: String
    var certificate: String?
}

struct PartPages: Codable {
    var pages: [String]
    var answers: [String]?
}

// The finished pack, saved with the worksheet so it can be rebuilt or shown later.
struct GeneratedPack: Codable {
    var plan: PackPlan
    var pages: [String]
    var answers: [[String]]      // one list per part
}

enum GeneratorError: LocalizedError {
    case missingFile(String)
    case unreadableReply(String)

    var errorDescription: String? {
        switch self {
        case .missingFile(let name): "\(name) isn't in the app. Check it's ticked for the TutorShelf target."
        case .unreadableReply(let step): "The AI's reply for the \(step) wasn't in the expected format. Try again."
        }
    }
}

@MainActor
enum WorksheetGenerator {

    // MARK: - Step 1: the plan

    static func plan(student: Student, lesson: Lesson,
                     previous: PackPlan? = nil, changes: String = "",
                     progress: (String) -> Void = { _ in }) async throws -> PackPlan {
        // Make or refresh the design brief first; request() below reads it from the student.
        let saved = student.designBrief
        if saved == nil || (student.briefIsStale && saved?.editedByTutor != true) {
            progress("Working out the style…")
        }
        _ = await DesignBriefMaker.current(for: student)
        progress("Planning the lesson…")
        var prompt = "STEP: PLAN\n\n" + (try request(student: student, lesson: lesson))
        if let previous, !changes.isEmpty {
            prompt += "\n\nPREVIOUS PLAN:\n\(json(previous))\n\nTUTOR'S CHANGES: \(changes)"
        }
        let reply = try await ClaudeClient.ask(system: try resource("system-prompt", "txt"),
                                               prompt: prompt, maxTokens: 6000, timeout: 120, label: "plan")
        return try decode(PackPlan.self, from: reply, step: "plan")
    }

    // MARK: - Step 2: the pages, written in parallel, then checked and printed

    static func write(plan: PackPlan, student: Student, lesson: Lesson,
                      progress: @escaping (String) -> Void) async throws -> (pack: GeneratedPack, pdf: Data) {
        let style = student.worksheetStyle.lowercased()
        let icons = student.designBrief?.iconStyle ?? "stars"
        let system = try resource("system-prompt", "txt")
        let context = try request(student: student, lesson: lesson)
            + "\n\nAPPROVED PLAN:\n\(json(plan))"

        // Request 0 is the cover and certificate; 1…N are the parts.
        let total = plan.parts.count + 1
        var replies: [Int: String] = [:]
        let packStarted = ContinuousClock.now
        progress("Writing the pages… 0 of \(total) done")

        try await withThrowingTaskGroup(of: (Int, String).self) { group in
            group.addTask {
                (0, try await ClaudeClient.ask(system: system, prompt: "STEP: FRONT\n\n" + context,
                                               maxTokens: 16000, timeout: 240, label: "cover"))
            }
            for number in 1...plan.parts.count {
                group.addTask {
                    (number, try await ClaudeClient.ask(system: system, prompt: "STEP: PART \(number)\n\n" + context,
                                                        maxTokens: 16000, timeout: 240, label: "part \(number)"))
                }
            }
            for try await (index, reply) in group {
                replies[index] = reply
                progress("Writing the pages… \(replies.count) of \(total) done")
            }
        }
        #if DEBUG
        print("⏱ all pages written: \(Stopwatch.seconds(since: packStarted))")
        #endif

        // If a reply can't be read, ask for that one piece again before giving up.
        func read<T: Decodable>(_ type: T.Type, index: Int, step: String, prompt: String) async throws -> T {
            if let value = try? decode(T.self, from: replies[index] ?? "", step: step) { return value }
            progress("Rewriting \(step)…")
            let again = try await ClaudeClient.ask(system: system, prompt: prompt, maxTokens: 16000, timeout: 240,
                                                   label: "rewrite \(step)")
            return try decode(T.self, from: again, step: step)
        }

        let front = try await read(FrontPages.self, index: 0, step: "cover",
                                   prompt: "STEP: FRONT\n\n" + context)
        var partPages: [PartPages] = []
        for number in 1...plan.parts.count {
            partPages.append(try await read(PartPages.self, index: number, step: "part \(number)",
                                            prompt: "STEP: PART \(number)\n\n" + context))
        }

        var pages = [front.cover] + partPages.flatMap(\.pages)
        if let certificate = front.certificate, !certificate.isEmpty { pages.append(certificate) }
        var pack = GeneratedPack(plan: plan, pages: pages, answers: partPages.map { $0.answers ?? [] })
        if let brief = student.designBrief {
            pack.plan.palette = tone(pack.plan.palette, colors: brief.colorLevel)
        }

        // Lay out, fix pages that run long (up to twice), then print.
        progress("Checking every page fits…")
        let checkStarted = ContinuousClock.now
        let renderer = WorksheetRenderer()
        try await renderer.load(html: WorksheetHTML.build(pack: pack, style: style, icons: icons))
        // Only pages that run well past the bottom (over 850px) go back to Claude, in one round.
        // Smaller overflows are shrunk on the device below, and empty space is filled by fillGaps(),
        // so neither needs a round trip.
        let answerKeyPage = pack.pages.count          // the app's own page, never sent back
        var tooTall: [Int: Double] = [:]
        for (index, size) in try await renderer.measurePages().enumerated()
            where index < answerKeyPage && size.lowest > 850 {
            tooTall[index] = size.lowest
        }
        if !tooTall.isEmpty {
            progress("Tidying \(tooTall.count) page\(tooTall.count == 1 ? "" : "s") that ran long…")
            pack = try await fix(tooTall: tooTall, tooShort: [:], in: pack, style: style)
            try await renderer.load(html: WorksheetHTML.build(pack: pack, style: style, icons: icons))
        }

        // If the answer key runs long, spread it over more pages (up to 3).
        var keyPages = 1
        while keyPages < 3,
              try await renderer.overflowingPages().contains(where: { $0 >= pack.pages.count }) {
            keyPages += 1
            try await renderer.load(html: WorksheetHTML.build(pack: pack, style: style, keyPages: keyPages, icons: icons))
        }

        // Last step before printing: shrink anything still a little too tall, then stretch work boxes
        // and spacing into any room that's still empty.
        // Done here, after every reload above, because a reload would undo it.
        try await renderer.shrinkOverflowingPages(below: answerKeyPage)
        try await renderer.fitDrawings()
        try await renderer.fillGaps()

        #if DEBUG
        print("⏱ fit check and fixes: \(Stopwatch.seconds(since: checkStarted))")
        #endif
        progress("Making the PDF…")
        let pdf = try await renderer.makePDF(pageCount: pack.pages.count + keyPages)   // + answer key pages
        #if DEBUG
        print("⏱ whole pack: \(Stopwatch.seconds(since: packStarted))")
        #endif
        return (pack, pdf)
    }

    // Sends each page that doesn't fit nicely back on its own, all at the same time, with the
    // exact measurement, and swaps in the fixed versions. If a fix fails, the original page is kept.
    // Fills never add questions, so the answer key always still matches.
    static func fix(tooTall: [Int: Double], tooShort: [Int: Double],
                    in pack: GeneratedPack, style: String) async throws -> GeneratedPack {
        let system = try resource("system-prompt", "txt")
        let classList = try classes(for: style)

        var jobs: [(index: Int, instruction: String, label: String)] = []
        for (index, height) in tooTall {
            let over = Int(height) - 760
            jobs.append((index, """
            This page is \(Int(height))px tall but must end by 760px, so trim about \(over)px. \
            Trim only that much, in this order: make work boxes, drawing boxes and writing lines shorter, \
            tighten wording, shrink passages. Keep every question if you can; drop the last question \
            only if nothing else is enough. Keep the same answers.
            """, "page fix \(index + 1)"))
        }
        for (index, gap) in tooShort {
            jobs.append((index, """
            This page has about \(Int(gap))px of empty space at the bottom. Fill most of it \
            (leave about 30px) without going past 780px. Do NOT add new questions: make the existing \
            work boxes, drawing boxes and answer areas taller (height on .work, .box-tall or .lines), \
            add .lines for "explain your thinking" under problems, or add a short .tipbox.
            """, "page fill \(index + 1)"))
        }

        var replies: [Int: String] = [:]
        await withTaskGroup(of: (Int, String?).self) { group in
            for job in jobs {
                let prompt = """
                STYLE: \(style)
                CLASSES:
                \(classList)

                \(job.instruction)

                \(pack.pages[job.index])

                Reply with only this JSON: {"pages": ["<section class=\\"page\\">…</section>"]}
                """
                group.addTask {
                    (job.index, try? await ClaudeClient.ask(system: system, prompt: prompt,
                                                            maxTokens: 6000, timeout: 180,
                                                            label: job.label))
                }
            }
            for await (index, reply) in group {
                if let reply { replies[index] = reply }
            }
        }

        var updated = pack
        for (index, reply) in replies {
            if let fixed = try? decode(PartPages.self, from: reply, step: "page fix").pages.first,
               fixed.contains("class=\"page") {
                updated.pages[index] = fixed
            }
        }
        return updated
    }

    // MARK: - The request (never includes the student's name)

    static func request(student: Student, lesson: Lesson) throws -> String {
        let style = student.worksheetStyle.lowercased()
        let topic = lesson.roadmapTopic
        let track = topic?.track ?? student.tracks.first
        let sortedTopics = (track?.topics ?? []).sorted { $0.order < $1.order }

        let subject: String
        if let track {
            subject = track.kind == "Goal" ? "\(track.name) (Goal: \(track.goal))" : "\(track.name) (Curriculum)"
        } else {
            subject = student.subjects
        }

        let needsReview = sortedTopics.filter { $0.status == "Needs review" }.map(\.title)
        let after = sortedTopics.first {
            $0.order > (topic?.order ?? -1) && $0.status != "Mastered" && $0 !== topic
        }

        // Lessons planned before this one: when a pack is made ahead, these will have been taught first.
        let plannedBefore = student.lessons
            .filter { $0.isUpcoming && $0.date < lesson.date }
            .sorted { $0.date < $1.date }
            .map(\.topic)

        let notes = student.lessons
            .filter(\.isTaught)
            .sorted { $0.date > $1.date }
            .prefix(4)
            .map { "\($0.date.formatted(date: .abbreviated, time: .omitted)) · \($0.topic) · \($0.ratingLabel) · \($0.note)" }

        let text = """
        STYLE: \(style)
        CLASSES:
        \(try classes(for: style))

        STUDENT (no name is shared)
        Grade: \(student.grade)    Level: \(student.level)
        Challenge: \(student.challenge) (\(student.challengeMeaning))
        Subject: \(subject)
        Strengths: \(student.strengths)
        Focus areas: \(student.focusAreas)
        Main focus (most questions go here): \(student.mainFocus.isEmpty ? "not set: follow the lesson and roadmap" : student.mainFocus)
        Working levels (pitch each skill here, not just at the grade): \(student.workingLevels.isEmpty ? "not set: use the grade" : student.workingLevels)
        Difficulty signal: \(student.difficultySignal)
        Bingo: \(WorksheetGeneratorV2.bingoAllowed(student: student, lesson: lesson)
            ? "allowed (a math lesson for a Primary student)"
            : "NOT allowed (bingo is only for math lessons with Primary K–3 students). Never plan or design a bingo activity; if the design brief's ending includes bingo, use another ending instead (a BOSS round or a certificate).")
        Interests: \(student.interests)
        Favourite colours: \(student.favoriteColors.isEmpty ? "not set" : student.favoriteColors + " (the app colours the pages with these; pick a palette in these colours)")
        Learning style: \(student.learningStyle)
        Notes: \(student.notes)

        LESSON
        Lesson length: \(student.lessonMinutes) minutes    Format: Print
        Roadmap topic: \(topic?.title ?? lesson.topic)
        Focus for this lesson: \(lesson.focus.isEmpty ? "none given" : lesson.focus)
        Needs review: \(needsReview.isEmpty ? "none" : needsReview.joined(separator: ", "))
        Next on the roadmap after this: \(after?.title ?? "none")
        Planned before this lesson (will be taught first, no notes yet): \(plannedBefore.isEmpty ? "none" : plannedBefore.joined(separator: ", "))

        RECENT LESSON NOTES (newest first)
        \(notes.isEmpty ? "No lessons yet." : notes.joined(separator: "\n"))

        WORKSHEET FEEDBACK FROM THE TUTOR (newest first)
        \(student.feedbackSummary)

        DESIGN BRIEF (how this student's pages should look and feel)
        \(briefText(student.designBrief, interests: student.interests))
        """
        return scrub(text, name: student.name)
    }

    // Calm: one colour for everything. A few: two colours, alternating. Bright: the AI's palette as is.
    static func tone(_ palette: [String: String]?, colors: String) -> [String: String]? {
        guard var palette, colors != "bright" else { return palette }
        let main = palette["--accent"] ?? palette["--c1"] ?? palette["--band"]
        guard let main else { return palette }
        let second = palette["--c2"] ?? main
        let slots = ["--c1", "--c2", "--c3", "--c4", "--c5"]
        for (index, slot) in slots.enumerated() {
            palette[slot] = (colors == "balanced" && index % 2 == 1) ? second : main
        }
        palette["--band"] = main
        return palette
    }

    // The brief as plain lines for the prompt.
    static func briefText(_ brief: DesignBrief?, interests: String = "") -> String {
        guard let brief else { return "None yet: decide from the profile, with ONE interest as the theme." }
        // One theme per pack, chosen by the app: what they're into right now, or the next interest in turn.
        let theme: String
        if let pick = brief.packTheme(interests: interests) {
            theme = pick + (pick == brief.intoRightNow
                ? " (what the student is into right now). Use this one theme only."
                : " (the app takes the student's interests in turn, one per pack). Use only this one; leave their other interests out of this pack.")
        } else {
            theme = "none"
        }
        return """
        Theme: \(theme)
        Playfulness: \(brief.playfulness)/5    Reward ending: \(brief.reward)
        Visuals: \(brief.visuals)    Colours: \(brief.colorLevel)    Tone: \(brief.tone)
        Rating icons: \(brief.iconWording). Write the self-check wording to match, even if the style guide shows other icons (the app draws the icons).
        Why: \(brief.rationale)
        """
    }

    // Replaces the student's name (full or first) if a tutor typed it into a note.
    static func scrub(_ text: String, name: String) -> String {
        var result = text
        let full = name.trimmingCharacters(in: .whitespaces)
        guard !full.isEmpty else { return result }
        for part in [full] + full.split(separator: " ").map(String.init) where part.count > 1 {
            result = result.replacingOccurrences(of: part, with: "the student", options: .caseInsensitive)
        }
        return result
    }

    // MARK: - Helpers

    static func resource(_ name: String, _ ext: String) throws -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw GeneratorError.missingFile("\(name).\(ext)")
        }
        return text
    }

    static func classes(for style: String) throws -> String {
        let data = Data(try resource("style-guides", "json").utf8)
        let guides = try JSONDecoder().decode([String: String].self, from: data)
        return guides[style] ?? guides["classic"] ?? ""
    }

    static func json<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        return (try? String(data: encoder.encode(value), encoding: .utf8)) ?? "{}"
    }

    // Claude sometimes wraps JSON in ```json fences or adds a sentence. Keep only the {...} part.
    // salvage: if the reply was cut off, keep every block and answer that came through whole
    // (for designed parts, where a long reply can hit the length limit).
    static func decode<T: Decodable>(_ type: T.Type, from reply: String, step: String, salvage: Bool = false) throws -> T {
        if let value = parse(T.self, reply) { return value }
        // A stray backslash (\d, \s, \') makes the whole reply unreadable: double the ones that
        // don't start a real JSON escape, and try again.
        let cleaned = reply.replacingOccurrences(of: #"(?<!\\)\\(?![\\"/bfnrtu])"#, with: #"\\\\"#,
                                                 options: .regularExpression)
        if cleaned != reply, let value = parse(T.self, cleaned) { return value }
        if salvage, let start = cleaned.firstIndex(of: "{"),
           let closed = JSONRepair.closeTruncated(String(cleaned[start...])),
           let part = try? JSONDecoder().decode(T.self, from: Data(closed.utf8)) {
            #if DEBUG
            print("⚠️ \(step): the reply was cut off; kept everything up to the last whole piece")
            #endif
            return part
        }
        guard let start = reply.firstIndex(of: "{"),
              let end = reply.lastIndex(of: "}") else {
            #if DEBUG
            print("❌ \(step): no JSON in the reply (\(reply.count) characters): …\(reply.suffix(200))")
            #endif
            throw GeneratorError.unreadableReply(step)
        }
        do {
            return try JSONDecoder().decode(T.self, from: Data(reply[start...end].utf8))
        } catch {
            #if DEBUG
            // Why it failed, and how the reply ends (a cut-off reply ends mid-sentence).
            print("❌ \(step): couldn't read the reply: \(error)")
            print("❌ \(step): reply ends with: …\(reply.suffix(200))")
            #endif
            throw GeneratorError.unreadableReply(step)
        }
    }
}

// MARK: -

extension WorksheetGenerator {
    static func parse<T: Decodable>(_ type: T.Type, _ reply: String) -> T? {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(reply[start...end].utf8))
    }
}

// Closes a JSON reply that was cut off mid-way: cuts back to just after the last complete
// object or array, then adds the missing closing brackets. nil if the reply wasn't cut off.
nonisolated enum JSONRepair {
    static func closeTruncated(_ json: String) -> String? {
        var stack: [Character] = []
        var inString = false, escaped = false
        var safe: (end: String.Index, stack: [Character])?
        var index = json.startIndex
        while index < json.endIndex {
            let c = json[index]
            if inString {
                if escaped { escaped = false }
                else if c == "\\" { escaped = true }
                else if c == "\"" { inString = false }
            } else {
                switch c {
                case "\"": inString = true
                case "{", "[": stack.append(c)
                case "}", "]":
                    guard !stack.isEmpty else { return nil }
                    stack.removeLast()
                    if stack.isEmpty { return nil }               // already whole
                    safe = (json.index(after: index), stack)
                default: break
                }
            }
            index = json.index(after: index)
        }
        guard !stack.isEmpty, let safe else { return nil }
        let closers = safe.stack.reversed().map { $0 == "{" ? "}" : "]" }.joined()
        return String(json[..<safe.end]) + closers
    }
}
