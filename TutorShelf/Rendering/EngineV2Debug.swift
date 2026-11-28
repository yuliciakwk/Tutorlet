#if DEBUG
import Foundation

// Engine v2 checks that never call Claude, so they cost nothing to run:
// - samplePDF: the built-in sample content (the M2 check).
// - lastPackPDF: the questions from the last v2 pack you made (or saved to a lesson),
//   laid out again with the current code. Use it to test layout changes for free.
// Both print the fit check in the Xcode console.
@MainActor
enum EngineV2Debug {
    static func samplePDF() async throws -> URL {
        guard let part = PartContent.sample else {
            throw ContentError.unusable("the sample part didn't decode")
        }
        // Two parts, the second twice as long, so the check covers page breaks,
        // "continued" pages, a new part starting on a new page, and a bingo board.
        var bossLevel = part
        bossLevel.title = "Boss Level"
        bossLevel.sections += part.sections
        bossLevel.bingo = true          // shows a bingo board, with decoys, and its line in the key
        return try await pdf(parts: [part, bossLevel], title: "Engine v2 sample",
                             certificate: "Negative Numbers Champion")
    }

    static func lastPackPDF(for student: Student) async throws -> URL {
        guard let pack = lastPack(for: student) else {
            throw ContentError.unusable("no v2 pack yet: make one with the beta switch on first")
        }
        return try await pdf(parts: pack.parts, title: pack.plan.title, certificate: pack.plan.certificate)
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
    private static func pdf(parts: [PartContent], title: String, certificate: String? = nil) async throws -> URL {
        let start = ContinuousClock.now
        let (layout, _, tutorPDF) = try await WorksheetGeneratorV2.render(parts: parts, title: title,
                                                                         certificate: certificate)

        let metrics = BlockMetrics.standard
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
