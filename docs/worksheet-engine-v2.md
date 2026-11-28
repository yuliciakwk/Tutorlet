# Worksheet engine v2: building blocks

The plan for Tutorlet's next worksheet engine. Each session reads this file first and builds
the next unchecked milestone. The current engine (v1) stays the default until v2 matches it.

## Why

v1 asks Claude to write every page as full HTML. That is slow (long replies, about 5,000 tokens
per part), the layout varies from pack to pack, the app only learns a page doesn't fit after it's
written (then sends it back to Claude), and Claude computes every answer itself.

v2 splits the work:

| Who | Does what |
|---|---|
| Claude | decides **what** to ask: short structured JSON content |
| The app (Swift) | decides **how it looks**: lays out pages from fixed building blocks, computes math answers, builds answer keys and bingo boards, makes the PDF |

Goals: a pack in about 30–40 seconds, pages that always fit the first time, no wrong math answers,
the same content usable for slides later.

## The flow

1. **Design brief** (exists): how the pages should feel. Unchanged.
2. **Lesson plan** (exists, `PackPlan`): what to teach, parts, minutes. Unchanged for now.
3. **Content** (new): one request per part, all at the same time. Claude returns `PartContent` JSON,
   never HTML.
4. **Compute** (new): `MathEngine` fills in answers for arithmetic, ten-frames, number lines,
   bar models; `BingoBuilder` builds boards from a section's answers.
5. **Lay out** (new): `Paginator` places blocks onto 612 × 792 pages using each block's known height,
   starting a new page when the next block won't fit. No measuring and fixing afterwards.
6. **Render** (new): `BlockRenderer` turns each block into HTML with one shared stylesheet,
   `blocks.css`, plus a skin (CSS variables).
7. **PDF** (exists): `WorksheetRenderer.makePDF`, unchanged. Two files: student copy and tutor copy.
8. **Safety net** (exists): `shrinkOverflowingPages` still runs, in case an estimate was off.

## Content format (what Claude returns for one part)

```json
{
  "title": "Power-Up",
  "minutes": 10,
  "lesson": { "text": "A negative number is below zero…", "example": "-3 + 5 = 2: start at -3, move 5 right" },
  "sections": [
    {
      "heading": "Warm-up",
      "instructions": "Work out each one.",
      "items": [
        { "type": "arithmetic", "op": "+", "a": -3, "b": 5 },
        { "type": "short", "prompt": "Round 4,682 to the nearest hundred", "answer": "4,700" },
        { "type": "choice", "prompt": "Which is greater?", "options": ["-5", "-2"], "answer": 1 },
        { "type": "fill", "text": "7 × ___ = 56", "answer": "8" },
        { "type": "word", "prompt": "A gem is worth 4,000 coins…", "answer": "400,000", "work": "medium" },
        { "type": "written", "prompt": "Explain how you know.", "lines": 3 },
        { "type": "numberLine", "from": -10, "to": 10, "prompt": "Mark -4 and 3" },
        { "type": "tenFrame", "count": 7, "prompt": "How many dots?" },
        { "type": "barModel", "parts": [12, 8], "unknown": "total", "prompt": "Find the total" },
        { "type": "tip", "text": "Two negatives make a positive." }
      ]
    }
  ],
  "bingo": false
}
```

Rules:
- Arithmetic, ten-frame, number line (when it asks for a value) and bar-model items carry **no answer
  from Claude**: the app computes it. Every other item carries its answer.
- `work` is `small | medium | large`; `lines` is 1–6.
- Unknown `type` values are skipped, never shown broken.

## Building blocks

Each block has a fixed height formula, so the paginator can place it before anything is drawn.

| Block | Used for |
|---|---|
| Header band | part title, minutes, level badge (skin decides how it looks) |
| Name and date | first page of each part |
| Quick lesson | lesson text + worked example |
| Section bar | heading + instructions |
| Arithmetic row | inline (`24 + 17 = ☐`) or vertical (column sums) |
| Short answer row | prompt + answer box |
| Choice row | prompt + circle-one chips |
| Fill-in-the-blank | sentence with a blank |
| Word problem | prompt, work space (small/medium/large), answer box |
| Writing lines | prompt + ruled lines |
| Number line | ticks from `from` to `to` |
| Ten-frame | 2 × 5 grid with dots |
| Bar model | labelled bars with a `?` |
| Tip box | hint or "power tip" |
| Score strip | stars, hearts, faces or numbers (brief's reward and icons) |
| Bingo board | built by the app from a section's answers |
| Certificate | last page when the brief's reward is certificate |
| Answer key | tutor copy only |

## Skins

One stylesheet, `blocks.css`, uses CSS variables. A skin only sets variables:

| Skin | Look |
|---|---|
| plain | black and white, no band colour, serious sans-serif, no decoration |
| classic | neat, one accent colour |
| cozy | soft tints, rounded, hearts |
| game | bright band, level badges, stars, score boxes |

Colour level from the brief (calm / balanced / bright) decides how many palette colours are used.
Age sets size: Primary gets bigger text and boxes, Secondary smaller and denser.

## Copies

- **Student copy:** every page except the answer key.
- **Tutor copy:** the same pages plus the answer key at the end.
- Saved together on the worksheet; the preview shows both.

## The switch

`useEngineV2` (a stored setting, default **off**). On the plan screen, a "New engine (beta)" toggle.
v1 code is not changed while v2 is built. When v2 matches v1, flip the default, then remove v1.

## Files

New:
- `Models/PackContent.swift`: `PartContent`, `ContentSection`, `ContentItem` (Codable, `type` decides the case; not `Section`/`Item`, which would hide SwiftUI's `Section`)
- `Models/PackContentSample.swift`: DEBUG-only sample part and the M1 check (Xcode preview "Engine v2 · M1 check")
- `Services/MathEngine.swift`: answers for arithmetic, ten-frame, number line, bar model
- `Services/WorksheetGeneratorV2.swift`: content requests (parallel), compute, paginate, render, PDF
- `Rendering/Paginator.swift`: `BlockMetrics` (every size; passed to `blocks.css` as CSS variables), `PageBlock` heights and page breaks
- `Rendering/BlockRenderer.swift`: block → HTML
- `Rendering/EngineV2Debug.swift`: DEBUG-only M2 check, the "Engine v2 sample PDF" button on a student's Worksheets tab (console: planned vs drawn height per page)
- `Resources/Styles/blocks.css`: shared stylesheet with skin variables
- `Resources/Data/content-prompt.txt`: the content step's instructions and JSON format

Changed (small):
- `GenerateWorksheetView.swift`: the switch, and the two copies in the preview
- `Worksheet.swift`: optional tutor-copy data

## Milestones (one per session; each one builds and is committed)

- [x] **M1 Content format + math engine.** `PackContent.swift`, `MathEngine.swift`, a sample part in code.
  No UI. Check: the sample decodes and every arithmetic answer is right.
- [x] **M2 Renderer + plain skin + paginator.** `blocks.css` (plain skin), `BlockRenderer`, `Paginator`.
  A debug button renders the sample part to a PDF. Check: pages fit, nothing overlaps.
- [x] **M3 Content step behind the switch.** `content-prompt.txt`, `WorksheetGeneratorV2`, the toggle.
  Check: a real pack in under 45 s, `⏱` lines in the console.
  The prompt tells Claude to put every calculation the app can do in an `arithmetic` item (whole numbers
  only until M6), and only use `short`/`word` for answers the app can't compute.
- [x] **M4 Answer key + student/tutor copies.** One render: the tutor PDF is the pages plus the key;
  the student PDF drops the key pages. Saved as `fileData` (student) and `tutorFileData` (tutor).
- [x] **M5 Visual blocks:** number line, ten-frame, bar model, bingo, certificate. The app draws the pictures as
  SVG; `BingoBuilder` makes a 3 × 3 board from a part's answers when the part sets `"bingo": true`; the
  certificate is the last page when the plan has one. All offered in `content-prompt.txt`.
- [x] **M6 More math the app computes.** New item types, each a `ContentItem` case plus a `MathEngine.solve`:
  `decimal` (2.5 + 1.3, using `Decimal`), `fraction` (1/2 + 1/4 = 3/4, simplified), `round` (4,682 to the
  nearest 100), `fractionOf` (1/4 of 12). Optional `check` on word problems (e.g. `"4000 × 100"`): the app
  computes it and flags a mismatch with Claude's answer. Prompt updated to use them.
  Check: sample items for each type give the right answers; a word problem with a wrong answer is flagged.
- [x] **M7 Skins:** classic, cozy, game; colour levels; age sizing. `PageStyle` holds the skin, the plan's colours at
  the brief's colour level, and the rating icons; it travels inside `BlockMetrics`, so headers and other
  blocks are measured in the chosen skin. `BlockMetrics.forLevel` sets Primary / Intermediate / Secondary sizes.
- [ ] **M8 Make v2 the default**, then remove v1.

## Later (not part of this plan)

Slides for online lessons reuse the same content and blocks; packs that keep building after the
screen closes; pages that appear as they finish; "Prep this week".
