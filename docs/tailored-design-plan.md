# Tailored design: plan

**Tutorlet's promise:** a worksheet pack made for *this* student. Their age, subject, interests, needs and history show up in what they see on the page, not just in the questions.

Status: draft for Yuli to check. No code yet.

---

## 1. The problem

Claude already gets the whole profile: grade, level, challenge, interests, learning style, notes, recent lessons, feedback, the design brief and the plan. The information is lost **on the way back**:

- v2 tells Claude "decide only WHAT to ask, never how it looks", and allows only about 16 generic item types. Tailored ideas (skip-count trains, ten-frames to cross out, sorting bins, story cards, boss grids, a lab-report frame for chemistry…) have nowhere to go.
- Items that don't fit the format are **dropped silently**.
- v2 removed v1's design system (`style-guides.json`) from the request, so Claude no longer knows the visual vocabulary.

The result is reliable pages that all look the same.

## 2. The idea in one line

**Claude designs, the app makes it print right.** Claude designs each pack from scratch for the student, in real HTML and CSS. The app measures it, fits it to pages, fills the space, checks the maths and makes the answer key.

## 3. What stays from v2

- The plan step, which the tutor approves first.
- One request per part, **all at the same time** (speed).
- Measuring in the real renderer, page fitting, the safety net, the tutor and student copies, the answer key and MathEngine checks.
- Profile needs: roomy pages, reading support, anxious students, level sizes.
- Characters, colours from the plan (never from gender), the brief's rating icons.

## 4. The flow

```
Plan (approved by the tutor)
   ↓
Look for the month: reuse this student's series, or design a new one (one short request)
   ↓
Parts: one request each, all at the same time. Claude designs each part's pages.
   ↓
App: clean up → measure each piece → split into pages → fill → score strip + footer → answer key → PDF
```

### 4.1 Series: one look per student per month

The first pack of a month creates a **series**, saved on the student:

- the name and theme ("Number Ninjas")
- the palette and fonts
- the character
- the part label ("Level", "Chapter", "Mission")
- how a part opens (band, pill, journal tab…)
- recurring motifs (sparkles, hearts, grid paper…)
- the reward system (belt chart, chapters with hearts, XP with badges, or none)
- the themed words (name box, plan heading, tip label, cheer)

Packs later that month reuse it and count the weeks ("Week 3"). The tutor can tap **New theme** at any time. A new month **always starts fresh**: a new theme from the student's current interests, steered by the feedback on last month's look.

**Plain and classic students** get no series and no theme: the same clean layout every time, with the colours shifting slightly each month so packs from different months are easy to tell apart.

### 4.2 What Claude sends back for each part

```json
{
  "blocks": [
    { "html": "<div class=\"card c2\">…</div>", "grow": "draw" },
    { "html": "…" }
  ],
  "answers": [ { "n": 1, "answer": "12", "check": "3 × 4" } ],
  "css": "/* optional extra styles, only for this part */"
}
```

- A **block** is one piece that must stay whole on a page: a card, a row of cards, a passage, a section bar plus its first question.
- `grow` marks a space that can get taller when there's room (a drawing box, work space, writing lines).
- `answers` feed the answer key, and maths answers are checked like now. A wrong check is flagged to the tutor, never printed silently.

### 4.3 The toolkit (replaces the fixed item types)

The toolkit is a starting kit, not a template:

- **Fixed:** page size, fonts (Poppins plus a serif), spacing scale, minimum text size by level, colour slots per part, print-safe margins.
- **Base pieces:** answer box, work space, drawing box, writing lines, chips, numbered circle, tabbed card, section bar, self-check strip. Built from the v1 CSS so they look as good as the packs Yuli sent.
- **Free to invent:** anything else the lesson needs, with the base classes or its own CSS for that part.
- **Examples:** Number Ninjas (Grade 2 math), the Writing Journal (Grade 4 English), Word Warriors (Grade 2 English) and *Atomic Structure and Isotopes* (Grade 11 chemistry, classic style, saved in `docs/`). They show the **quality bar**, with a clear rule: never copy their themes or layouts.
  - Young and playful: designed activities, a character, a reward system.
  - Older (the chemistry pack): clean and serious, marks per question, "show every step", guided steps before independent work, big work boxes, explain questions. What it lacked shows the gap: its warm-up refers to an atom diagram that couldn't be drawn. With this plan, Claude draws the Bohr diagram itself.

### 4.4 Quality rules Claude follows

- Every part is a designed activity whose shape teaches the skill (trains for skip counting, bins for sorting, a timeline for history), not a list of identical rows.
- One colour per part, carried through its cards, boxes, chips and numbers.
- Lay out across the page (cards side by side, grids) as well as down, so pages are full but calm.
- The quick lesson teaches with a worked example, and a picture when it helps.
- Small hints sit where they're needed, and answer spaces fit the answer.
- Look matches age: playful for young kids, clean and exam-like for older students, unless the brief says otherwise.
- Every profile and brief item has a visible effect (see §5).

## 5. Profile to page: what drives what

| From the profile or brief | Shows up as |
|---|---|
| Grade, level, challenge | difficulty (BC curriculum), text size, how playful or exam-like it looks |
| Interests, theme | series theme, character, names in word problems, activity framing |
| Learning style: games, competitive | levels, missions, timers, BOSS, XP or belt chart |
| Learning style: visual, loves drawing | pictures and drawing boxes over long text |
| Learning style: clear steps | numbered steps, step-by-step first questions |
| Easily distracted, short tasks | fewer questions, more space, one instruction each |
| Reading needs in notes | bigger, spaced-out text, plain short prompts |
| Gets anxious with tests | no clocks, no score out of N, gentle wording |
| Brief: playfulness, visuals, colours, icons, ending | amount of decoration, pictures vs text, palette level, rating icons, certificate, bingo or BOSS |
| Recent lessons, feedback | "Building on last time", what gets more practice, harder or easier |
| Month and series | same look all month, "Week n" |

## 6. Safety net (the app)

- **Clean-up:** remove scripts, outside links and images, and fixed positioning. Raise text below the level's minimum size. Keep each part's CSS from touching other parts.
- **Measure** every block in the real renderer, then **split pages between blocks**, never inside one.
- **Fill:** grow the marked spaces first, then a working-space box. Gaps stay small.
- A block taller than a page gets scaled down, and only that block.
- A part that can't be read is **asked for once more**, and the failure is logged. Nothing is dropped silently.
- The score strip and footer are always at the bottom. No page holds only a score strip.

## 7. Waiting (2–3 minutes)

- Generation runs app-wide, not tied to the screen, so the tutor can go anywhere in the app.
- Progress says what's happening: "Designing the look for October…", "Level 2 · Multiply Dojo: done".
- Each part's **page preview appears as soon as it's ready**.
- **While you wait:** a few real things to do in the app, such as writing feedback on the last pack, adding a lesson note, planning the next lesson or checking the roadmap. Each is one tap.
- When it's done: a notification, a badge on the lesson, and the pack opens.
- If the app is closed partway (iOS pauses it after about 30 seconds in the background), the pack **resumes** when the app reopens. Finished parts are kept, so nothing is paid for twice.

## 8. Milestones

- **D1 Toolkit:** turn the v1 CSS into the shared toolkit, and gather examples (the 3 packs plus older and other subjects).
- **D2 Series:** design the month's look once and save it on the student, with Week n and a New theme button.
- **D3 Designed parts:** the new reply format, clean-up, measuring and fitting blocks, and the free re-layout button for testing.
- **D4 Answers:** answer key and maths checks from `answers`, with flags for the tutor.
- **D5 Waiting:** app-wide generation, live page previews, "while you wait", notifications, resume.
- **D6 Quality check:** compare packs for 3–4 real students side by side and tune the rules.

## 9. Questions for Yuli

1. ~~An older-student example?~~ Done: `docs/Atomic Structure and Isotopes.pdf`.
2. ~~Plain or classic series?~~ Decided: no series; the same layout, with colours shifting slightly each month.
3. ~~When a month ends?~~ Decided: start fresh every month.
