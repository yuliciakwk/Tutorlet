import Foundation

// Engine v2: how the pages look. A skin sets colours, fonts and decoration in blocks.css;
// sizes always come from BlockMetrics, so every skin lays out exactly the same way.
nonisolated struct PageStyle: Equatable {
    var skin = "plain"                    // plain, classic, cozy or game
    var palette: [String: String] = [:]   // --accent, --band, --c1…--c4 as hex, colour level applied
    var icons = "stars"                   // score strip: stars, hearts, faces or circles
    var partLabel = "Part"                // the game header badge: "LEVEL 2"
    var mascot: String?                   // the character's SVG (cozy and game only), or nil
    var partMascots: [String] = []        // cozy: one animal friend per part header (SVGs), in turn
    var timed = false                     // a "My time" line in each part's header
    var showScore = true                  // "Score __ / N" in the strip (off for anxious students)
    var roomy = false                     // StudentNeeds: more space
    var reading = false                   // StudentNeeds: reading support (letter and word spacing)
    var math = false                      // math packs: writing lines keep their size; boxes and pictures grow

    // How decorated game and cozy pages are, from the brief's playfulness and the level:
    // 1 = bands, plan cards and the character, 2 = plus sparkles and circles,
    // 3 = plus the theme's own words on the title page. Secondary students get at most 1.
    var deco = 2
    // Labels inside the pages, in the theme's words when deco is 2 or more.
    var tipLabel = "Tip"
    var lessonLabel = "Quick lesson"
    var scoreLabel = "How did it go?"
    var certificateSubtitle = "of awesomeness"   // Secondary: "of achievement"
    var scratchLabel = "Working space"     // the last-resort box: "Notes" on non-math packs

    // Game and cozy pages open each part with a full-width band, like the v1 designs.
    var banded: Bool { skin == "game" || skin == "cozy" }

    // The <body> classes: the skin, plus "reading" for wider letter spacing and "math".
    var bodyClass: String { "skin-\(skin) deco-\(deco)" + (reading ? " reading" : "") + (math ? " math" : "") }

    static let plain = PageStyle(palette: PageStyle.palette(for: "plain", from: nil, colorLevel: "calm"))
    static let skins = ["plain", "classic", "cozy", "game"]

    // The style for a pack: the skin (plain only when the brief asks for it), the plan's
    // palette if it has one, the brief's colour level and rating icons.
    static func make(skin: String, planPalette: [String: String]?, colorLevel: String,
                     icons: String, partLabel: String, favorites: String = "", rotation: Int = 0) -> PageStyle {
        let skin = skins.contains(skin) ? skin : "classic"
        return PageStyle(skin: skin,
                         palette: palette(for: skin, from: favoritePalette(favorites, skin: skin, rotation: rotation) ?? planPalette,
                                          colorLevel: colorLevel),
                         icons: ["stars", "hearts", "faces", "circles"].contains(icons) ? icons : "stars",
                         partLabel: partLabel)
    }

    // Each skin's own colours, used when the plan has none (or a colour isn't a valid hex).
    static let defaults: [String: [String: String]] = [
        "plain":   ["--accent": "#111111", "--band": "#111111",
                    "--c1": "#111111", "--c2": "#111111", "--c3": "#111111", "--c4": "#111111"],
        "classic": ["--accent": "#3B4A8C", "--band": "#3B4A8C",
                    "--c1": "#3B4A8C", "--c2": "#2F7A6B", "--c3": "#A3532E", "--c4": "#6B4C9A"],
        "cozy":    ["--accent": "#2E8C85", "--band": "#2E8C85",          // warm teal, soft orange, sage, dusty blue
                    "--c1": "#2E8C85", "--c2": "#D98A3D", "--c3": "#6E9B5E", "--c4": "#5C7FB0"],
        "game":    ["--accent": "#5B3FD0", "--band": "#5B3FD0",
                    "--c1": "#5B3FD0", "--c2": "#E0457B", "--c3": "#1E9E6A", "--c4": "#F08A00"],
    ]

    // The student's favourite colours, each a family of four that print well under white text.
    // A pack uses at most two favourites so it never looks like a rainbow; with more picks they
    // take turns from pack to pack (`rotation` = how many packs the student already has).
    static let colorFamilies: [String: [String]] = [
        "pink":    ["#D45A8F", "#9B6BD1", "#E58A5C", "#4FA3A5"],
        "purple":  ["#8A63C9", "#D45A8F", "#5B7FD6", "#4FA3A5"],
        "pastels": ["#A08DE0", "#6FAEDD", "#EE9CB2", "#6FC2A0"],   // lavender, sky, blush, mint (a pair no other family leads with)
        "blue":    ["#3F7FD1", "#2E9C9A", "#6C63C9", "#E9A23B"],
        "teal":    ["#2E8C85", "#D98A3D", "#5C7FB0", "#6E9B5E"],
        "green":   ["#4E9A57", "#2E8C85", "#E0A21B", "#5C7FB0"],
        "yellow":  ["#E0A21B", "#E07A2E", "#4E9A57", "#3F7FD1"],
        "orange":  ["#E07A2E", "#2E8C85", "#E0A21B", "#8A63C9"],
        "red":     ["#D2453F", "#3F7FD1", "#E0A21B", "#4E9A57"],
        "rainbow": ["#E0533D", "#F2A31B", "#2F9E6E", "#3F7FD1"],
    ]

    // nil when no favourite is set (or for plain, which stays black and white).
    static func favoritePalette(_ favorites: String, skin: String, rotation: Int = 0) -> [String: String]? {
        guard skin != "plain" else { return nil }
        let all = favorites.lowercased().split(separator: ",")
            .compactMap { colorFamilies[$0.trimmingCharacters(in: .whitespaces)] }
        guard !all.isEmpty else { return nil }
        let start = all.count > 2 ? (rotation * 2) % all.count : 0
        let families = all.count > 2 ? [all[start], all[(start + 1) % all.count]] : all
        var picked: [String] = []
        for index in 0..<4 {
            for family in families where !picked.contains(family[index]) { picked.append(family[index]) }
        }
        // Classic uses the colours for headings and numbers in text, so they go a shade darker.
        let colors = Array(picked.prefix(4)).map { skin == "classic" ? darker($0) : $0 }
        return ["--accent": colors[0], "--band": colors[0],
                "--c1": colors[0], "--c2": colors[1], "--c3": colors[2], "--c4": colors[3]]
    }

    static func darker(_ hex: String) -> String {
        guard let value = Int(hex.dropFirst(), radix: 16), hex.count == 7 else { return hex }
        let parts = [(value >> 16) & 255, (value >> 8) & 255, value & 255].map { Int(Double($0) * 0.72) }
        return String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
    }

    // Plain stays black and white. Otherwise the plan's colours win, then the colour level
    // decides how many are used: calm = one colour, balanced = two alternating, bright = all four.
    static func palette(for skin: String, from plan: [String: String]?, colorLevel: String) -> [String: String] {
        var colors = defaults[skin] ?? defaults["classic"] ?? [:]
        guard skin != "plain" else { return colors }
        for (key, value) in plan ?? [:] where colors[key] != nil && isHex(value) {
            colors[key] = value
        }
        let main = colors["--accent"] ?? "#111111"
        let second = colors["--c2"] ?? main
        switch colorLevel {
        case "calm":
            for slot in ["--c1", "--c2", "--c3", "--c4"] { colors[slot] = main }
        case "balanced":
            colors["--c1"] = main; colors["--c3"] = main
            colors["--c2"] = second; colors["--c4"] = second
        default:
            break
        }
        return colors
    }

    static func isHex(_ text: String) -> Bool {
        text.wholeMatch(of: /#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})/) != nil
    }

    // For the <body> style attribute.
    var cssVariables: String {
        palette.sorted { $0.key < $1.key }.map { "\($0.key):\($0.value)" }.joined(separator: ";")
    }
}
