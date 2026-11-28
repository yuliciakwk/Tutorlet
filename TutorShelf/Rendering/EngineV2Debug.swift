#if DEBUG
import Foundation

// Engine v2, milestone M2 check: lays out the sample content, draws it with the
// plain skin and makes a PDF. Run it from the "Engine v2 sample PDF" button on a
// student's Worksheets tab; the results print in the Xcode console.
@MainActor
enum EngineV2Debug {
    static func samplePDF() async throws -> URL {
        let start = ContinuousClock.now
        guard let part = PartContent.sample else {
            throw ContentError.unusable("the sample part didn't decode")
        }

        // Two parts, the second twice as long, so the check covers page breaks,
        // "continued" pages and a new part starting on a new page.
        var bossLevel = part
        bossLevel.title = "Boss Level"
        bossLevel.sections += part.sections

        let metrics = BlockMetrics.standard
        let layout = Paginator.layout(parts: [part, bossLevel], metrics: metrics)
        let html = BlockRenderer.document(for: layout, title: "Engine v2 sample",
                                          css: try BlockRenderer.stylesheet(), metrics: metrics)
        print("⏱ v2 layout: \(layout.pages.count) pages in \(Stopwatch.seconds(since: start))"
              + " (\(layout.skippedItems) number lines, ten-frames and bar models wait for M5)")

        let renderer = WorksheetRenderer()
        try await renderer.load(html: html)

        // The check: every page fits, and the drawn content ends where the plan said.
        let measured = try await renderer.measurePages()
        let overflowing = try await renderer.overflowingPages()
        for (index, page) in layout.pages.enumerated() where index < measured.count {
            // The score strip sits at the bottom of the page, so a page with one is planned to the bottom.
            let hasStrip = page.blocks.contains { if case .scoreStrip = $0.kind { return true } else { return false } }
            let planned = metrics.marginTop + (hasStrip ? metrics.contentHeight : page.usedHeight * page.scale)
            let real = measured[index].content
            let fits = !overflowing.contains(index)
            print("v2 page \(index + 1): planned to \(Int(planned)), drawn to \(Int(real)), "
                  + (fits ? "fits" : "❌ OVERFLOWS")
                  + (real > planned + 1 ? " ⚠️ an estimate was too small" : ""))
        }
        print(overflowing.isEmpty ? "✅ v2: every page fits" : "❌ v2: pages \(overflowing.map { $0 + 1 }) overflow")

        try await renderer.shrinkOverflowingPages(below: layout.pages.count)   // the safety net
        let pdf = try await renderer.makePDF(pageCount: layout.pages.count)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Engine v2 sample.pdf")
        try pdf.write(to: url)
        print("⏱ v2 sample PDF in \(Stopwatch.seconds(since: start))")
        return url
    }
}
#endif
