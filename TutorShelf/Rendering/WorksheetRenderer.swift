import Foundation
import UIKit
import WebKit
import PDFKit

// Builds one HTML document from the AI's pages, the style's CSS, fonts and mascots.
enum WorksheetHTML {
    static let pageWidth: CGFloat = 612
    static let pageHeight: CGFloat = 792

    @MainActor
    static func build(pack: GeneratedPack, style: String, keyPages: Int = 1, icons: String = "stars") throws -> String {
        let css = try WorksheetGenerator.resource(style, "css")
        let mascotData = Data(try WorksheetGenerator.resource("mascots", "json").utf8)
        let mascots = (try? JSONDecoder().decode([String: String].self, from: mascotData)) ?? [:]

        // Remove inline styles the rules don't allow (font sizes, colours, margins…),
        // so the AI can't override the design system.
        var pages = pack.pages.joined(separator: "\n")
            .replacing(/\s+style="([^"]*)"/) { match in
                allowedStyle(String(match.1)) ? String(match.0) : ""
            }

        // The AI copies whatever icons its style guide shows, so the app redraws every rating row.
        pages = ratingIcons(in: pages, icons: icons)

        // Swap each mascot placeholder for its drawing. The app's own mascots are drawn tall
        // to peek up from the bottom of a circle, so they're marked "peek".
        for (name, svg) in mascots {
            pages = pages.replacingOccurrences(
                of: "<div class=\"mascot-slot\" data-mascot=\"\(name)\"></div>",
                with: "<div class=\"mascot-slot peek\">\(svg)</div>")
        }

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=612">
        <style>
        \(fonts)
        /* Safety sizes: any rating icon the style doesn't size gets a sensible one. */
        .stars, .hearts { display: inline-flex; gap: 4px; color: var(--c, currentColor); }
        .stars svg, .hearts svg { width: 20px; height: 20px; display: inline-block; vertical-align: middle; }
        .rate-num { display: inline-flex; align-items: center; justify-content: center; width: 20px; height: 20px;
                    border: 1.5px solid currentColor; border-radius: 50%; font-size: 10px; font-weight: 700; line-height: 1; }
        svg { max-width: 100%; }
        \(css)
        /* Screen-only spacing off, so page N starts exactly at N x 792. */
        html, body { margin: 0 !important; padding: 0 !important; background: #fff !important; -webkit-text-size-adjust: 100%; }
        .page { margin: 0 !important; box-shadow: none !important; }
        /* The score strip follows the last question; only the footer sits at the bottom,
           so leftover space ends the page instead of opening a gap mid-page. */
        .page .selfcheck { margin-top: 14px; }
        .page .footer { margin-top: auto; }
        /* Mascot circles (part headers and the certificate medal): anything the AI drew
           (a car, a ball) sits in the middle; the app's own peeking mascots stay at the bottom edge. */
        .ring, .cert .medal:not(.star) { align-items: center; }
        .ring svg { width: 58px; max-height: 58px; margin-bottom: 0; }
        .cert .medal:not(.star) .mascot-slot, .cert .medal:not(.star) > svg { width: 110px; }
        .ring .mascot-slot.peek, .cert .medal .mascot-slot.peek { align-self: flex-end; }
        .ring .mascot-slot.peek svg { width: 62px; max-height: none; margin-bottom: -10px; }
        .cert .medal .mascot-slot.peek { width: 126px; }
        /* Self-check strip, one row: the label-and-icons part never gets narrower than its
           icons (only its words wrap); the write-in part on the right takes the space left and wraps. */
        .selfcheck { gap: 16px; }
        .selfcheck > * { flex: 0 1 auto; min-width: min-content; }
        .selfcheck > :last-child:not(:first-child):not(.stars):not(.hearts) { flex: 1 1 0; min-width: 0; text-align: right; overflow-wrap: anywhere; }
        .selfcheck .stars, .selfcheck .hearts { flex-shrink: 0; }
        \(icons == "hearts" ? "" : starDecorations)
        </style>
        </head>
        <body class="theme-\(style)" style="\(palette(pack.plan.palette))">
        \(symbols)
        \(pages)
        \(answerKey(pack: pack, style: style, pages: keyPages))
        </body>
        </html>
        """
    }

    // The app writes the answer key itself, from each part's answers.
    // If it's too long for one page, the parts are split across `pages` pages.
    static func answerKey(pack: GeneratedPack, style: String, pages: Int = 1) -> String {
        let label = pack.plan.partLabel ?? "Part"
        let sections = zip(pack.plan.parts, pack.answers).enumerated().map { index, item in
            let (part, answers) = item
            let items = answers.map { "<li>\(escape($0))</li>" }.joined()
            return "<h4>\(escape(label)) \(index + 1) · \(escape(part.title))</h4><ol>\(items)</ol>"
        }

        // Split the sections into `pages` roughly equal groups.
        let count = max(1, min(pages, sections.count))
        let perPage = Int((Double(sections.count) / Double(count)).rounded(.up))
        let groups = stride(from: 0, to: max(sections.count, 1), by: max(perPage, 1)).map {
            sections[$0..<min($0 + perPage, sections.count)].joined()
        }

        return groups.enumerated().map { index, group in
            let title = index == 0 ? "Answer key" : "Answer key (continued)"
            let heading = style == "classic"
                ? "<h1 class=\"title\">\(title)</h1><p class=\"sub\">For the tutor · \(escape(pack.plan.title))</p><div class=\"rule\"></div>"
                : "<h2>\(title)</h2><p class=\"for\">For the tutor · \(escape(pack.plan.title))</p>"
            // The spacer keeps a margin at the bottom; the fit check counts it, so text never touches the edge.
            return "<section class=\"page c1\"><div class=\"akey\">\(heading)\(group)<div style=\"height:40px;flex-shrink:0\"></div></div></section>"
        }.joined()
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    // Inline styles may only position or size things: left, right, top, bottom, width, height, flex.
    static func allowedStyle(_ style: String) -> Bool {
        let allowed: Set<String> = ["left", "right", "top", "bottom", "width", "height", "flex"]
        let properties = style.split(separator: ";").compactMap { declaration in
            declaration.split(separator: ":").first?.trimmingCharacters(in: .whitespaces).lowercased()
        }.filter { !$0.isEmpty }
        return properties.allSatisfy { allowed.contains($0) }
    }

    // Only the allowed colour slots, and only real hex colours.
    static func palette(_ palette: [String: String]?) -> String {
        let allowed: Set<String> = ["--band", "--accent", "--c1", "--c2", "--c3", "--c4", "--c5"]
        let hex = /^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})$/
        return (palette ?? [:])
            .filter { allowed.contains($0.key) && $0.value.wholeMatch(of: hex) != nil }
            .map { "\($0.key):\($0.value)" }
            .sorted()
            .joined(separator: ";")
    }

    // Rebuilds each rating row (<span class="stars"> or "hearts" with icons inside) with the
    // chosen icon, keeping the row's class so the style still places and colours it.
    static func ratingIcons(in pages: String, icons: String) -> String {
        pages.replacing(/<span class="(stars|hearts)">(.*?)<\/span>/.dotMatchesNewlines()) { match in
            let count = match.2.components(separatedBy: "<svg").count - 1
            guard count > 0 else { return String(match.0) }
            let items = (0..<count).map { index in
                switch icons {
                case "circles":
                    return "<span class=\"rate-num\">\(index + 1)</span>"
                case "faces":
                    // Unhappy on the left to happy on the right, spread over however many there are.
                    let level = count == 1 ? 5 : 1 + Int((Double(index) * 4 / Double(count - 1)).rounded())
                    return "<svg><use href=\"#face\(level)\"/></svg>"
                case "hearts":
                    return "<svg><use href=\"#heart\"/></svg>"
                default:
                    return "<svg><use href=\"#star\"/></svg>"
                }
            }
            return "<span class=\"\(match.1)\">\(items.joined())</span>"
        }
    }

    // Turns the cozy cover's little pink hearts into sparkles in the accent colour.
    static let starDecorations = """
    .heart-deco { font-size: 0 !important; color: var(--accent) !important; }
    .heart-deco > * { display: none; }
    .heart-deco::before { content: "✦"; font-size: 13px; }
    """

    // Poppins from the app bundle (the files you added earlier).
    static let fonts = [("Regular", 400), ("Medium", 500), ("SemiBold", 600), ("Bold", 700), ("ExtraBold", 800)]
        .map { "@font-face { font-family: 'Poppins'; font-weight: \($0.1); src: url('Poppins-\($0.0).ttf'); }" }
        .joined(separator: "\n")

    static let symbols = """
    <svg width="0" height="0" style="position:absolute" aria-hidden="true">
    <symbol id="star" viewBox="0 0 24 24"><path d="M12 2.8l2.75 5.9 6.45.75-4.8 4.4 1.3 6.35L12 17l-5.7 3.2 1.3-6.35-4.8-4.4 6.45-.75z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/></symbol>
    <symbol id="face1" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M8 16.8Q12 13 16 16.8"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="face2" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M8.5 16.2Q12 14.4 15.5 16.2"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="face3" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M8.5 15.5H15.5"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="face4" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M8.5 14.6Q12 16.6 15.5 14.6"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="face5" viewBox="0 0 24 24"><g fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="9.5"/><path d="M7.8 14Q12 18.4 16.2 14"/></g><circle cx="9" cy="10" r="1.1" fill="currentColor"/><circle cx="15" cy="10" r="1.1" fill="currentColor"/></symbol>
    <symbol id="heart" viewBox="0 0 24 24"><path d="M12 20.5s-7.5-4.6-9.2-9.3C1.6 7.8 3.8 4.5 7.2 4.5c2 0 3.6 1.1 4.8 2.8 1.2-1.7 2.8-2.8 4.8-2.8 3.4 0 5.6 3.3 4.4 6.7-1.7 4.7-9.2 9.3-9.2 9.3z" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linejoin="round"/></symbol>
    </svg>
    """
}

// Loads the HTML in a hidden web view, checks page heights, and prints each page to PDF.
@MainActor
final class WorksheetRenderer: NSObject, WKNavigationDelegate {
    private let webView: WKWebView
    private var loading: CheckedContinuation<Void, Error>?

    override init() {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false   // the AI's HTML can't run scripts
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: WorksheetHTML.pageWidth, height: WorksheetHTML.pageHeight),
                            configuration: config)
        super.init()
        webView.navigationDelegate = self
    }

    func load(html: String) async throws {
        attachOffscreen()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            loading = continuation
            webView.loadHTMLString(html, baseURL: Bundle.main.resourceURL)
        }
        // Wait until Poppins has loaded, or the page heights would be wrong.
        _ = try await webView.callAsyncJavaScript("await document.fonts.ready; return true;",
                                                  contentWorld: .page)
    }

    // Page numbers (starting at 0) whose content goes past the bottom of the page.
    // For each page: how far down its lowest element reaches, where its content ends
    // (score strip included, footer and header band not), and where the footer starts.
    // Only question pages (the ones with a score strip) get filled.
    struct PageSize {
        var lowest: Double
        var content: Double
        var stripTop: Double      // where the footer starts (the end of the usable space)
        var hasStrip: Bool
        var emptySpace: Double { hasStrip ? stripTop - content : 0 }
    }

    func measurePages() async throws -> [PageSize] {
        let script = """
        return [...document.querySelectorAll('section.page')].map(page => {
          const top = page.getBoundingClientRect().top;
          let lowest = 0, content = 0;
          page.querySelectorAll('*').forEach(el => {
            const box = el.getBoundingClientRect();
            if (!box.height) return;
            lowest = Math.max(lowest, box.bottom - top);
            // Count only things you can see: elements with no children, or with a bottom border.
            // Containers like .body stretch down to the footer, so counting them made every page look full.
            const visible = el.children.length === 0 || parseFloat(getComputedStyle(el).borderBottomWidth) > 0;
            if (visible && !el.closest('.footer, .band, .cover-band')) content = Math.max(content, box.bottom - top);
          });
          const strip = page.querySelector('.selfcheck');
          const footer = page.querySelector('.footer');
          const end = footer ? footer.getBoundingClientRect().top - top : 780;
          return [lowest, content, end, strip ? 1 : 0];
        });
        """
        let result = try await webView.callAsyncJavaScript(script, contentWorld: .page)
        return ((result as? [Any]) ?? []).compactMap { row in
            guard let values = row as? [NSNumber], values.count == 4 else { return nil }
            return PageSize(lowest: values[0].doubleValue, content: values[1].doubleValue,
                            stripTop: values[2].doubleValue, hasStrip: values[3].intValue == 1)
        }
    }

    // Fits every picture the AI drew inside its circle (part header, certificate medal, cover).
    // The AI draws on a big canvas with empty space around the picture, so first trim the canvas
    // to the picture's real edges, then give it a fixed size and centre it. The app's own
    // peeking mascots are left alone.
    // Pages that still run past the bottom get their content scaled down just enough to fit
    // (never below 85%). Only the content shrinks, not the page, so every page stays 792px tall
    // and the PDF still cuts each page in the right place.
    func shrinkOverflowingPages(below limit: Int) async throws {
        let script = """
        [...document.querySelectorAll('section.page')].forEach((page, i) => {
          if (i >= limit) return;
          const top = page.getBoundingClientRect().top;
          let lowest = 0;
          page.querySelectorAll('*').forEach(el => {
            const box = el.getBoundingClientRect();
            if (box.height) lowest = Math.max(lowest, box.bottom - top);
          });
          if (lowest <= 796) return;
          const scale = Math.max(0.85, 776 / lowest);
          [...page.children].forEach(child => { child.style.zoom = scale; });
        });
        """
        _ = try await webView.callAsyncJavaScript(script, arguments: ["limit": limit], contentWorld: .page)
    }

    func fitDrawings() async throws {
        let script = """
        const sizeFor = svg => {
          if (svg.closest('.ring')) return 60;
          if (svg.closest('.medal')) return 112;
          const friends = svg.closest('.friends');
          if (friends) return friends.querySelectorAll(':scope svg').length > 1 ? 92 : 118;
          return 96;
        };
        document.querySelectorAll('.ring svg, .cert .medal:not(.star) svg, .friends svg, .cover-band .mascot svg').forEach(svg => {
          if (svg.ownerSVGElement || svg.closest('.peek')) return;   // inner parts, or the app's own mascots
          let box;
          try { box = svg.getBBox(); } catch (e) { return; }
          if (!box.width || !box.height) return;
          const pad = Math.max(box.width, box.height) * 0.06;      // room for outlines
          svg.setAttribute('viewBox', [box.x - pad, box.y - pad, box.width + pad * 2, box.height + pad * 2].join(' '));
          svg.setAttribute('preserveAspectRatio', 'xMidYMid meet');
          svg.removeAttribute('width');
          svg.removeAttribute('height');
          const size = sizeFor(svg) + 'px';
          for (const [name, value] of [['width', size], ['height', size], ['max-height', 'none'], ['margin', '0']]) {
            svg.style.setProperty(name, value, 'important');
          }
          const slot = svg.closest('.mascot-slot');
          if (slot) slot.style.setProperty('width', 'auto', 'important');
          const parent = (slot || svg).parentElement;
          if (parent.matches('.ring, .medal')) (slot || svg).style.setProperty('align-self', 'center', 'important');
        });
        return true;
        """
        _ = try await webView.callAsyncJavaScript(script, contentWorld: .page)
    }

    // Uses up empty space at the bottom of question pages without adding anything new:
    // first makes work and drawing boxes taller, then spreads the rows out a little.
    // Runs on the loaded page right before printing, so it never needs the AI.
    func fillGaps() async throws {
        let script = """
        const spare = (page, footer) => {
          const top = page.getBoundingClientRect().top;
          let content = 0;
          page.querySelectorAll('*').forEach(el => {
            if (el.closest('.footer, .band')) return;
            const box = el.getBoundingClientRect();
            if (!box.height) return;
            const visible = el.children.length === 0 || parseFloat(getComputedStyle(el).borderBottomWidth) > 0;
            if (visible) content = Math.max(content, box.bottom - top);
          });
          return (footer.getBoundingClientRect().top - top) - content - 18;   // keep a little air
        };
        document.querySelectorAll('section.page').forEach(page => {
          const footer = page.querySelector('.footer');
          const special = page.matches('.cover, .certpage')
            || page.querySelector('.cozy-cover, .cover-band, .cert, .akey');
          if (!footer || special) return;

          // 1. Taller boxes. A few rounds, because boxes side by side only add their height once.
          const boxes = [...page.querySelectorAll('.work, .box-tall, .draw .box')];
          for (let round = 0; round < 3 && boxes.length; round++) {
            const extra = spare(page, footer);
            if (extra < 12) break;
            const each = Math.min(extra / boxes.length, 80);
            boxes.forEach(box => { box.style.height = (box.getBoundingClientRect().height + each) + 'px'; });
          }

          // 2. Whatever is left: more space between the rows, up to 16px each.
          const body = footer.closest('.body') || page.querySelector('.body');
          const extra = spare(page, footer);
          if (body && extra >= 12) {
            const gaps = Math.max(body.children.length - 1, 1);
            const now = parseFloat(getComputedStyle(body).rowGap) || 0;
            body.style.rowGap = (now + Math.min(extra / gaps, 16)) + 'px';
          }
        });
        return true;
        """
        _ = try await webView.callAsyncJavaScript(script, contentWorld: .page)
    }

    func overflowingPages() async throws -> [Int] {
        let script = """
        return [...document.querySelectorAll('section.page')].map((page, i) => {
          const top = page.getBoundingClientRect().top;
          let lowest = 0;
          page.querySelectorAll('*').forEach(el => {
            const box = el.getBoundingClientRect();
            if (box.height) lowest = Math.max(lowest, box.bottom - top);
          });
          return lowest > 796 ? i : -1;
        }).filter(i => i >= 0);
        """
        let result = try await webView.callAsyncJavaScript(script, contentWorld: .page)
        return (result as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
    }

    func makePDF(pageCount: Int) async throws -> Data {
        // Make the web view as tall as every page, so each one is fully drawn.
        webView.frame.size.height = WorksheetHTML.pageHeight * CGFloat(max(pageCount, 1))

        let merged = PDFDocument()
        var keepAlive: [PDFDocument] = []   // pages go blank if their original document is freed too early

        for index in 0..<pageCount {
            let config = WKPDFConfiguration()
            config.rect = CGRect(x: 0, y: WorksheetHTML.pageHeight * CGFloat(index),
                                 width: WorksheetHTML.pageWidth, height: WorksheetHTML.pageHeight)
            let data = try await webView.pdf(configuration: config)
            if let single = PDFDocument(data: data), let page = single.page(at: 0) {
                keepAlive.append(single)
                merged.insert(page, at: merged.pageCount)
            }
        }

        let output = merged.dataRepresentation() ?? Data()
        keepAlive.removeAll()
        webView.removeFromSuperview()
        return output
    }

    // A web view that isn't in a window may not draw, so park it off-screen in the app's window.
    private func attachOffscreen() {
        guard webView.superview == nil else { return }
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        webView.frame.origin = CGPoint(x: -10_000, y: 0)
        window?.addSubview(webView)
    }

    // MARK: WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loading?.resume()
        loading = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loading?.resume(throwing: error)
        loading = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loading?.resume(throwing: error)
        loading = nil
    }
}
