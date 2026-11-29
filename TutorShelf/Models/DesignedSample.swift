#if DEBUG
import Foundation

// A hand-written Claude-style designed part (the "Claude designs the pages" beta), so the
// toolkit and the designed-block layout can be checked for free in the sample PDF.
let designedSampleJSON = #"""
{
 "title": "Multiply Dojo",
 "minutes": 12,
 "blocks": [
  {
   "html": "<div class=\"k-card c2 soft k-tabbed\"><span class=\"k-tab\">Secret move</span><div class=\"k-row spread\"><div><b>× means EQUAL GROUPS.</b><br>3 bags, 4 stars in each bag:<div class=\"k-ex\" style=\"margin-top:4px\">4 + 4 + 4 = 12 &nbsp;so&nbsp; 3 × 4 = 12</div></div><div class=\"k-row\"><svg width=\"52\" height=\"44\" viewBox=\"0 0 52 44\"><rect x=\"1\" y=\"1\" width=\"50\" height=\"42\" rx=\"8\" fill=\"#fff\" stroke=\"currentColor\" style=\"color:var(--c)\"/><g fill=\"#F5B700\"><circle cx=\"16\" cy=\"14\" r=\"5\"/><circle cx=\"36\" cy=\"14\" r=\"5\"/><circle cx=\"16\" cy=\"30\" r=\"5\"/><circle cx=\"36\" cy=\"30\" r=\"5\"/></g></svg><svg width=\"52\" height=\"44\" viewBox=\"0 0 52 44\"><rect x=\"1\" y=\"1\" width=\"50\" height=\"42\" rx=\"8\" fill=\"#fff\" stroke=\"currentColor\" style=\"color:var(--c)\"/><g fill=\"#F5B700\"><circle cx=\"16\" cy=\"14\" r=\"5\"/><circle cx=\"36\" cy=\"14\" r=\"5\"/><circle cx=\"16\" cy=\"30\" r=\"5\"/><circle cx=\"36\" cy=\"30\" r=\"5\"/></g></svg><svg width=\"52\" height=\"44\" viewBox=\"0 0 52 44\"><rect x=\"1\" y=\"1\" width=\"50\" height=\"42\" rx=\"8\" fill=\"#fff\" stroke=\"currentColor\" style=\"color:var(--c)\"/><g fill=\"#F5B700\"><circle cx=\"16\" cy=\"14\" r=\"5\"/><circle cx=\"36\" cy=\"14\" r=\"5\"/><circle cx=\"16\" cy=\"30\" r=\"5\"/><circle cx=\"36\" cy=\"30\" r=\"5\"/></g></svg></div></div></div>"
  },
  {
   "html": "<div class=\"k-bar c2\"><b>PART A</b> Draw the stars in each group, then multiply.</div>",
   "keep": true
  },
  {
   "html": "<div class=\"k-grid c2\" style=\"--cols:3\"><div class=\"k-card k-center\"><div class=\"k-title\">3 groups of 2</div><svg width=\"120\" height=\"40\" viewBox=\"0 0 120 40\"><g fill=\"color-mix(in srgb, var(--c) 12%, #fff)\" stroke=\"currentColor\" style=\"color:var(--c)\" stroke-width=\"1.5\"><circle cx=\"20\" cy=\"20\" r=\"17\"/><circle cx=\"60\" cy=\"20\" r=\"17\"/><circle cx=\"100\" cy=\"20\" r=\"17\"/></g></svg><div class=\"k-row k-center\"><span class=\"k-num\">1</span><span class=\"k-big\">3 × 2 =</span><span class=\"k-box\"></span></div></div><div class=\"k-card k-center\"><div class=\"k-title\">4 groups of 5</div><svg width=\"150\" height=\"40\" viewBox=\"0 0 150 40\"><g fill=\"#fff\" stroke=\"currentColor\" style=\"color:var(--c)\" stroke-width=\"1.5\"><circle cx=\"18\" cy=\"20\" r=\"16\"/><circle cx=\"56\" cy=\"20\" r=\"16\"/><circle cx=\"94\" cy=\"20\" r=\"16\"/><circle cx=\"132\" cy=\"20\" r=\"16\"/></g></svg><div class=\"k-row k-center\"><span class=\"k-num\">2</span><span class=\"k-big\">4 × 5 =</span><span class=\"k-box\"></span></div></div><div class=\"k-card k-center\"><div class=\"k-title\">5 groups of 3</div><svg width=\"160\" height=\"40\" viewBox=\"0 0 160 40\"><g fill=\"#fff\" stroke=\"currentColor\" style=\"color:var(--c)\" stroke-width=\"1.5\"><circle cx=\"16\" cy=\"20\" r=\"14\"/><circle cx=\"48\" cy=\"20\" r=\"14\"/><circle cx=\"80\" cy=\"20\" r=\"14\"/><circle cx=\"112\" cy=\"20\" r=\"14\"/><circle cx=\"144\" cy=\"20\" r=\"14\"/></g></svg><div class=\"k-row k-center\"><span class=\"k-num\">3</span><span class=\"k-big\">5 × 3 =</span><span class=\"k-box\"></span></div></div></div>"
  },
  {
   "html": "<div class=\"k-bar c3\"><b>PART B</b> Skip-count trains. Fill the empty cars!</div>",
   "keep": true
  },
  {
   "html": "<div class=\"k-stack c3\"><div class=\"k-row\"><span class=\"k-hint\" style=\"width:70px\">count by 2s</span><div class=\"k-train\" style=\"flex:1\"><span>2</span><span>4</span><span class=\"empty\"></span><span>8</span><span class=\"empty\"></span><span>12</span></div></div><div class=\"k-row\"><span class=\"k-hint\" style=\"width:70px\">count by 5s</span><div class=\"k-train\" style=\"flex:1\"><span>5</span><span class=\"empty\"></span><span>15</span><span class=\"empty\"></span><span>25</span><span class=\"empty\"></span></div></div><div class=\"k-row\"><span class=\"k-hint\" style=\"width:70px\">count by 4s <svg class=\"k-icon\" style=\"width:12px;height:12px\"><use href=\"#star\"/></svg></span><div class=\"k-train\" style=\"flex:1\"><span>4</span><span>8</span><span class=\"empty\"></span><span>16</span><span class=\"empty\"></span><span class=\"empty\"></span></div></div></div>"
  },
  {
   "html": "<div class=\"k-bar c1\"><b>PART C</b> NEW! ×4 = double, then double again.</div>",
   "keep": true
  },
  {
   "html": "<div class=\"k-stack c1\"><div class=\"k-row\"><span class=\"k-num\">4</span><b style=\"width:44px\">4 × 3</b><span style=\"width:52px\">2 × 3 =</span><span class=\"k-box\"></span><span class=\"k-arrow\">double</span><span class=\"k-box\"></span></div><div class=\"k-row\"><span class=\"k-num\">5</span><b style=\"width:44px\">4 × 6</b><span style=\"width:52px\">2 × 6 =</span><span class=\"k-box\"></span><span class=\"k-arrow\">double</span><span class=\"k-box\"></span></div></div>"
  },
  {
   "html": "<div class=\"k-card c4 dashed\"><div class=\"k-row\"><span class=\"k-num\">6</span><b>Ninja mission:</b> 4 ninjas each have 7 throwing stars. How many stars? Draw it, then write the multiplication.</div><div class=\"k-draw grow\" style=\"--gh:70px;margin-top:6px\"><small>draw it</small></div><div class=\"k-row\" style=\"margin-top:6px\"><span class=\"k-hint\">Stars:</span><span class=\"k-box wide\"></span></div></div>",
   "grow": 1
  }
 ],
 "answers": [
  {
   "n": 1,
   "answer": "6",
   "check": "3 × 2"
  },
  {
   "n": 2,
   "answer": "20",
   "check": "4 × 5"
  },
  {
   "n": 3,
   "answer": "15",
   "check": "5 × 3"
  },
  {
   "n": 4,
   "answer": "12 (2 × 3 = 6, doubled)",
   "check": "4 × 3"
  },
  {
   "n": 5,
   "answer": "24 (2 × 6 = 12, doubled)",
   "check": "4 × 6"
  },
  {
   "n": 6,
   "answer": "28 (4 × 7)",
   "check": "4 × 7"
  }
 ]
}
"""#

nonisolated extension PartContent {
    static var designedSample: PartContent? {
        try? JSONDecoder().decode(PartContent.self, from: Data(designedSampleJSON.utf8))
    }
}
#endif
