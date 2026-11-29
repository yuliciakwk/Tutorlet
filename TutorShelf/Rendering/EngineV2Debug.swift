#if DEBUG
import Foundation

// Engine v2 checks that never call Claude, so they cost nothing to run:
// - samplePDF: the built-in sample content (the M2 check).
// - lastPackPDF: the questions from the last v2 pack you made (or saved to a lesson),
//   laid out again with the current code. Use it to test layout changes for free.
// Both print the fit check in the Xcode console.
@MainActor
enum EngineV2Debug {
    // The sample in any skin, at the student's level, with the skin's own colours ("bright").
    static func samplePDF(skin: String = "plain", level: String = "Intermediate") async throws -> URL {
        guard var part = PartContent.sample else {
            throw ContentError.unusable("the sample part didn't decode")
        }
        // An area model too, so the grid shows up in the free sample (added here, not in the
        // sample JSON, so the M1 checks still count the same items).
        if part.sections.count > 1 {
            part.sections[1].items.append(.areaModel(AreaModel(
                a: 32, b: 14, prompt: "Fill in the area model for 32 × 14, then add the parts.")))
            part.sections[1].items.append(.word(WordProblem(
                prompt: "BOSS: A submarine is at -240 m. It rises 85 m, then dives twice as far as it rose. Where is it now?",
                answer: "-325 m", work: .medium, check: nil)))
        }
        // Two parts: the sample (it runs onto a second page, so page breaks are covered) and a
        // short practice part with a bingo board, like a real 10-minute part.
        let practice: [(Int, MathOp, Int)] = [
            (-3, .add, 8), (-7, .add, 2), (4, .subtract, 13), (-6, .subtract, 4),
            (-2, .multiply, 7), (-3, .multiply, -6), (24, .divide, -4), (-36, .divide, -9),
            (15, .add, -22), (-8, .multiply, 3), (-12, .add, 33), (-9, .multiply, -4),
        ]
        let signBingo = PartContent(
            title: "Sign Bingo",
            minutes: 10,
            sections: [ContentSection(
                heading: "Practice round",
                instructions: "Work out each one, then find your answers on the board.",
                items: practice.map { .arithmetic(Arithmetic(op: $0.1, a: $0.0, b: $0.2)) }
            )],
            bingo: true
        )
        var metrics = BlockMetrics.forLevel(level)
        metrics.style = PageStyle.make(skin: skin, planPalette: nil, colorLevel: "bright",
                                       icons: ["plain": "stars", "classic": "circles", "cozy": "stars", "game": "faces"][skin] ?? "stars",
                                       partLabel: skin == "game" ? "Level" : "Part")
        if skin == "cozy" || skin == "game" {
            metrics.style.mascot = Mascots.svg(skin == "game" ? "hero" : "owl", skin: skin)
            if skin == "cozy" {
                metrics.style.partMascots = Mascots.friends(main: "owl", interests: "animals", level: level)
                    .compactMap { Mascots.svg($0, skin: "cozy") }
            }
        }
        metrics.style.timed = skin == "game"          // shows "My time ___ min" in the headers
        if skin == "game" {                            // fully playful: themed words inside too
            metrics.style.deco = 3
            metrics.style.tipLabel = "Hero hint"
            metrics.style.lessonLabel = "Mission brief"
            metrics.style.scoreLabel = "Hero power"
        }
        let label = metrics.style.partLabel
        let cover = CoverInfo(
            title: "Negative Numbers",
            subtitle: "Adding, subtracting and multiplying below zero",
            parts: [CoverInfo.Part(label: "\(label) 1", title: part.title, minutes: part.minutes,
                                   summary: "Quick lesson and warm-up with negative numbers."),
                    CoverInfo.Part(label: "\(label) 2", title: signBingo.title, minutes: signBingo.minutes,
                                   summary: "Twelve sums, then find your answers on the bingo board."),
                    CoverInfo.Part(label: "\(label) 3", title: "Multiply Dojo", minutes: 12,
                                   summary: "A designed part, like Claude will make")],
            buildingOn: "Last time we placed negative numbers on a number line. Today we add, subtract and multiply them.",
            gradeLine: "Grade 7 Math", tagline: "Dive below zero!", highlight: "NEW TODAY: multiplying two negatives",
            nameLabel: "Hero name", planHeading: "My mission log", cheer: "Every try makes you stronger. You've got this!"
        )
        // Part 3 is a hand-written designed part (the "Claude designs the pages" beta).
        let designedPart = PartContent.designedSample.map { [$0] } ?? []
        return try await pdf(parts: [part, signBingo] + designedPart, title: "Engine v2 sample (\(skin))",
                             certificate: "Negative Numbers Champion", cover: cover, metrics: metrics)
    }

    static func lastPackPDF(for student: Student) async throws -> URL {
        guard let pack = lastPack(for: student) else {
            throw ContentError.unusable("no v2 pack yet: make one with the beta switch on first")
        }
        return try await pdf(parts: pack.parts, title: pack.plan.title, certificate: pack.plan.certificate,
                             cover: WorksheetGeneratorV2.cover(for: pack.plan, level: student.level,
                                                               gradeLine: WorksheetGeneratorV2.gradeLine(student: student)),
                             metrics: WorksheetGeneratorV2.metrics(for: student, plan: pack.plan))
    }

    // The last pack made on this device, or else the newest v2 pack saved to one of this student's lessons.
    static func lastPack(for student: Student) -> GeneratedPackV2? {
        if let data = try? Data(contentsOf: WorksheetGeneratorV2.lastPackURL),
           let pack = try? JSONDecoder().decode(GeneratedPackV2.self, from: data) {
            return pack
        }
        for worksheet in student.worksheets.sorted(by: { $0.addedOn > $1.addedOn }) {
            if let data = worksheet.content, let pack = try? JSONDecoder().decode(GeneratedPackV2.self, from: data) {
                return pack
            }
        }
        return nil
    }

    // Same steps as a real pack after Claude: measure, lay out, draw, PDF (tutor copy). Then prints how much
    // room each page has left; with measured heights that is what you'll see on the page.
    private static func pdf(parts: [PartContent], title: String, certificate: String? = nil,
                            cover: CoverInfo? = nil, metrics: BlockMetrics) async throws -> URL {
        let start = ContinuousClock.now
        let (layout, _, tutorPDF) = try await WorksheetGeneratorV2.render(parts: parts, title: title,
                                                                         certificate: certificate, cover: cover,
                                                                         metrics: metrics)

        for (index, page) in (layout.pages + layout.keyPages).enumerated() {
            let hasStrip = page.blocks.contains { if case .scoreStrip = $0.kind { return true } else { return false } }
            let empty = metrics.contentHeight - page.usedHeight * page.scale
            print("v2 page \(index + 1) (\(page.partTitle)): "
                  + (hasStrip ? "score strip at the bottom, " : "")
                  + "\(Int(max(empty, 0)))pt left empty"
                  + (page.scale < 1 ? ", drawn at \(Int((page.scale * 100).rounded()))%" : ""))
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(title.replacingOccurrences(of: "/", with: "-")).pdf")
        try tutorPDF.write(to: url)      // the tutor copy, so the answer key shows too
        print("⏱ v2 \(title): \(layout.pages.count) pages + \(layout.keyPages.count) answer key in \(Stopwatch.seconds(since: start)), no Claude calls")
        return url
    }
}
#endif
