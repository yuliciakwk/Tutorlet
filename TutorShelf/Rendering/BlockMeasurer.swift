import Foundation
import UIKit
import WebKit

// Engine v2: measures every block whose height depends on its text (questions, the quick
// lesson, headings, tips) in a hidden web view, the same engine that prints the PDF.
// The paginator then plans pages with real heights instead of estimates, so a page is
// never planned too full or too empty. One load for the whole pack, about a second.
@MainActor
final class BlockMeasurer: NSObject, WKNavigationDelegate {
    private let webView: WKWebView
    private var loading: CheckedContinuation<Void, Error>?

    override init() {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false   // the page itself runs no scripts
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 612, height: 792), configuration: config)
        super.init()
        webView.navigationDelegate = self
    }

    // Returns the metrics with the measured heights filled in. Anything that can't be
    // measured keeps its estimate, so this never makes a layout worse.
    func measure(_ parts: [PartContent], metrics: BlockMetrics, css: String,
                 packTitle: String = "", partLabel: String = "Part") async throws -> BlockMetrics {
        var keys: [String] = []
        var seen: Set<String> = []
        for (index, part) in parts.enumerated() {
            for block in Paginator.blocks(for: part, number: index + 1, metrics: metrics).blocks {
                if let key = BlockRenderer.measureKey(block.kind, metrics: metrics), seen.insert(key).inserted {
                    keys.append(key)
                }
            }
            for answer in Paginator.keyAnswers(for: part) {
                let key = BlockRenderer.keyCellKey(answer)
                if seen.insert(key).inserted { keys.append(key) }
            }
        }
        // The answer key's own heading and part headings.
        let keyHeadings = [PageBlock.Kind.keyHeader(packTitle: packTitle)]
            + parts.enumerated().map { PageBlock.Kind.sectionBar(heading: "\(partLabel) \($0.offset + 1) · \($0.element.title)",
                                                         instructions: nil, tone: $0.offset % 4 + 1) }
        let keyNotes = parts.compactMap { Paginator.bingoNote(for: $0) }.map { PageBlock.Kind.keyNote($0) }
        for kind in keyHeadings + keyNotes {
            if let key = BlockRenderer.measureKey(kind, metrics: metrics), seen.insert(key).inserted {
                keys.append(key)
            }
        }
        guard !keys.isEmpty else { return metrics }

        attachOffscreen()
        defer { webView.removeFromSuperview() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            loading = continuation
            webView.loadHTMLString(BlockRenderer.measuringDocument(keys, css: css, metrics: metrics),
                                   baseURL: Bundle.main.resourceURL)
        }
        let result = try await webView.callAsyncJavaScript("""
            await document.fonts.ready;
            return [...document.querySelectorAll('.measure > .blk')].map(b => b.getBoundingClientRect().height);
            """, contentWorld: .page)
        let heights = (result as? [Any])?.compactMap { ($0 as? NSNumber)?.doubleValue } ?? []

        var measured = metrics
        if heights.count == keys.count {
            for (key, height) in zip(keys, heights) where height > 0 {
                measured.measured[key] = height.rounded(.up)
            }
        }
        #if DEBUG
        print("v2: measured \(measured.measured.count) of \(keys.count) blocks")
        #endif
        return measured
    }

    // A web view that isn't in a window may not lay out, so park it off-screen (as v1 does).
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
