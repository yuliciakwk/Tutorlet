import SwiftUI
import WebKit

// The waiting screen while a pack is made: the real progress, and (only if the tutor taps Play)
// a little merge game. The pack finishing never interrupts the game: a banner offers to open it.

// The saved game between waits, and the five packs (their drawings live in merge-game.html).
enum MergeGameStore {
    static let packs: [(name: String, symbol: String, tiles: [String])] = [
        ("Garden", "leaf.fill", ["seed", "sprout", "seedling", "bud", "flower", "bouquet", "tree", "blossom tree"]),
        ("Sweets", "birthday.cake.fill", ["sugar cube", "cookie", "donut", "cupcake", "cake slice", "layer cake", "tiered cake", "grand cake"]),
        ("Space", "sparkles", ["spark", "star", "comet", "moon", "planet", "earth", "sun", "galaxy"]),
        ("Ocean", "fish.fill", ["bubble", "shell", "starfish", "fish", "pufferfish", "turtle", "octopus", "whale"]),
        ("Castle", "building.columns.fill", ["brick", "wall", "hut", "cottage", "tower", "gatehouse", "castle", "palace"]),
    ]

    struct Saved: Codable {
        var pack: Int
        var grid: [Int]
        var score: Int
        var best: Int
    }

    private static let key = "mergeGameSaved"

    // The saved board as the game wrote it, and the bits the waiting screen shows.
    static func load() -> (json: String, game: Saved)? {
        guard let json = UserDefaults.standard.string(forKey: key),
              let game = try? JSONDecoder().decode(Saved.self, from: Data(json.utf8)),
              packs.indices.contains(game.pack), game.grid.count == 16 else { return nil }
        return (json, game)
    }

    static func save(_ json: String) {
        UserDefaults.standard.set(json, forKey: key)
    }

    // A random pack, never the same one twice in a row.
    static func randomPack(excluding last: Int?) -> Int {
        let choices = packs.indices.filter { $0 != last }
        return choices.randomElement() ?? 0
    }
}

// The game itself: merge-game.html in a web view. It tells the app when it's ready and sends
// the board after every move, so the app can save it.
struct MergeGameView: UIViewRepresentable {
    let startJSON: String     // {"pack":2} for a new game, or {"state":{…}} to continue

    func makeCoordinator() -> Coordinator { Coordinator(startJSON: startJSON) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.userContentController.add(context.coordinator, name: "game")
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        context.coordinator.webView = webView
        if let url = Bundle.main.url(forResource: "merge-game", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "game")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        let startJSON: String
        weak var webView: WKWebView?

        init(startJSON: String) { self.startJSON = startJSON }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let text = message.body as? String,
                  let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
                  let type = object["type"] as? String else { return }
            switch type {
            case "ready":
                webView?.evaluateJavaScript("startGame(\(startJSON))")
            case "save":
                if let state = object["state"],
                   let data = try? JSONSerialization.data(withJSONObject: state),
                   let json = String(data: data, encoding: .utf8) {
                    MergeGameStore.save(json)
                }
            default:
                break
            }
        }
    }
}

struct WaitingRoom: View {
    let status: String
    let hint: String
    let studentName: String
    let readyToOpen: Bool         // the pack (or an error) is waiting behind the banner
    let failed: Bool
    let onOpen: () -> Void
    @Binding var playing: Bool

    @State private var startJSON: String?
    @State private var saved = MergeGameStore.load()
    @State private var newPack = MergeGameStore.randomPack(excluding: MergeGameStore.load()?.game.pack)

    // Roughly how far along the pack is, from the step the engine reports.
    var progress: Double {
        if status.contains("look") { return 0.05 }
        if let match = status.firstMatch(of: /(\d+) of (\d+) done/),
           let done = Double(match.1), let total = Double(match.2), total > 0 {
            return 0.1 + 0.75 * done / total
        }
        if status.contains("Adding more") { return 0.88 }
        if status.contains("Laying out") { return 0.94 }
        return 0.1
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {
                    if readyToOpen { banner }
                    progressCard
                    if playing, let startJSON {
                        // The board fits the space left on screen (the page sizes it to fit).
                        MergeGameView(startJSON: startJSON)
                            .frame(maxWidth: 460)
                            .frame(height: max(380, min(560, geo.size.height - (readyToOpen ? 270 : 190))))
                    } else {
                        inviteCard
                    }
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .animation(.snappy, value: readyToOpen)
            }
            // Swipes on the board move the tiles, not the page.
            .scrollDisabled(playing)
        }
        .sensoryFeedback(failed ? .error : .success, trigger: readyToOpen)
    }

    var banner: some View {
        HStack(spacing: 12) {
            Image(systemName: failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(failed ? "That didn't work" : "\(studentName)'s pack is ready")
                    .font(.rounded(.headline, .bold))
                Text(failed ? "Your game is saved." : "Keep playing, or open it now.")
                    .font(.rounded(.footnote, .medium))
                    .opacity(0.8)
            }
            Spacer()
            Button(failed ? "See what happened" : "Open pack", action: onOpen)
                .font(.rounded(.subheadline, .bold))
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
                .foregroundStyle(Theme.ink)
                .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(16)
        .background(Theme.ink, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    var progressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(readyToOpen ? (failed ? "Stopped" : "Done") : status)
                    .font(.rounded(.headline, .bold))
                Spacer()
                if !readyToOpen { ProgressView() }
            }
            ProgressView(value: readyToOpen ? 1 : progress)
                .tint(Theme.ink)
                .animation(.easeInOut, value: progress)
            Text(hint)
                .font(.rounded(.footnote, .medium))
                .foregroundStyle(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder
    var inviteCard: some View {
        let pack = MergeGameStore.packs[saved?.game.pack ?? newPack]
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: pack.symbol)
                    .font(.title2)
                    .frame(width: 52, height: 52)
                    .background(Theme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    if let saved {
                        Text("Continue your \(pack.name) game")
                            .font(.rounded(.headline, .bold))
                        Text("Best so far: \(pack.tiles[min(max(saved.game.best, 0), pack.tiles.count - 1)])")
                            .font(.rounded(.footnote, .medium))
                            .foregroundStyle(Theme.secondaryText)
                    } else {
                        Text("Play while you wait")
                            .font(.rounded(.headline, .bold))
                        Text("Today: \(pack.name) · grow a \(pack.tiles.last ?? "")")
                            .font(.rounded(.footnote, .medium))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            }
            HStack(spacing: 10) {
                if let saved {
                    Button {
                        begin(#"{"pack":\#(MergeGameStore.randomPack(excluding: saved.game.pack))}"#)
                    } label: {
                        Text("New game").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Button {
                        begin(#"{"state":\#(saved.json)}"#)
                    } label: {
                        Text("Continue").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button {
                        begin(#"{"pack":\#(newPack)}"#)
                    } label: {
                        Text("Play").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    func begin(_ json: String) {
        startJSON = json
        withAnimation(.snappy) { playing = true }
    }
}
