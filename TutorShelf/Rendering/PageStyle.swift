import Foundation

// Engine v2: how the pages look. A skin sets colours, fonts and decoration in blocks.css;
// sizes always come from BlockMetrics, so every skin lays out exactly the same way.
nonisolated struct PageStyle: Equatable {
    var skin = "plain"                    // plain, classic, cozy or game
    var palette: [String: String] = [:]   // --accent, --band, --c1…--c4 as hex, colour level applied
    var icons = "stars"                   // score strip: stars, hearts, faces or circles
    var partLabel = "Part"                // the game header badge: "LEVEL 2"
    var mascot: String?                   // the character's SVG (cozy and game only), or nil
    var tone = "classic"                  // colour tone: "pastel", "classic" or "bright"
    var partPalettes: [[String: String]] = []   // 3–4 favourite colours: each part's own colour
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
    var bodyClass: String {
        "skin-\(skin) deco-\(deco)" + (reading ? " reading" : "") + (math ? " math" : "") + (tone == "pastel" ? " tone-pastel" : "")
    }

    static let plain = PageStyle(palette: PageStyle.palette(for: "plain", from: nil, colorLevel: "calm"))
    static let skins = ["plain", "classic", "cozy", "game"]

    // The style for a pack: the skin (plain only when the brief asks for it), the plan's
    // palette if it has one, the brief's colour level and rating icons.
    static func make(skin: String, planPalette: [String: String]?, colorLevel: String,
                     icons: String, partLabel: String, favorites: String = "", tone: String = "classic",
                     rotation: Int = 0) -> PageStyle {
        let skin = skins.contains(skin) ? skin : "classic"
        // Classic and plain pages use colour for text (headings, numbers), so no pastel or bright there.
        let tone = (skin == "cozy" || skin == "game") && ["pastel", "bright"].contains(tone) ? tone : "classic"
        var style = PageStyle(skin: skin, icons: ["stars", "hearts", "faces", "circles"].contains(icons) ? icons : "stars",
                              partLabel: partLabel)
        style.tone = tone
        // With 3–4 colours each new pack starts from the next one (`rotation` = packs made so far),
        // so every colour gets to lead.
        var picks = favoriteColors(favorites)
        if picks.count >= 3 {
            let start = rotation % picks.count
            picks = Array(picks[start...] + picks[..<start])
        }
        if skin != "plain", !picks.isEmpty {
            style.palette = favoritePalette(picks, skin: skin, tone: tone)
            if picks.count >= 3 { style.partPalettes = picks.map { shades($0, skin: skin, tone: tone) } }
        } else {
            style.palette = palette(for: skin, from: planPalette, colorLevel: colorLevel)
                .mapValues { skin == "plain" ? $0 : toned($0, tone) }
        }
        return style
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

    // The student's favourite colours (up to 4), each one print-safe colour.
    static let favoriteHex: [String: String] = [
        "pink": "#D45A8F", "purple": "#8A63C9", "blue": "#3F7FD1", "teal": "#2E8C85",
        "green": "#4E9A57", "yellow": "#E0A21B", "orange": "#E07A2E", "red": "#D2453F",
    ]

    static func favoriteColors(_ favorites: String) -> [String] {
        let picks = favorites.lowercased().split(separator: ",")
            .compactMap { favoriteHex[$0.trimmingCharacters(in: .whitespaces)] }
        var unique: [String] = []
        for pick in picks where !unique.contains(pick) { unique.append(pick) }
        return Array(unique.prefix(4))
    }

    // One colour: shades of it. Two: intertwined, section by section. Three or four: one per
    // part (partPalettes), with all of them together on the title page.
    static func favoritePalette(_ picks: [String], skin: String, tone: String) -> [String: String] {
        let colors = picks.map { finish($0, skin: skin, tone: tone) }
        var palette: [String: String]
        switch colors.count {
        case 1: palette = shades(picks[0], skin: skin, tone: tone)
        case 2: palette = ["--c1": colors[0], "--c2": colors[1], "--c3": colors[0], "--c4": colors[1]]
        default: palette = ["--c1": colors[0], "--c2": colors[1], "--c3": colors[2], "--c4": colors[colors.count == 4 ? 3 : 0]]
        }
        palette["--accent"] = colors[0]
        palette["--band"] = colors[0]
        return palette
    }

    // A colour and a deeper shade of it, alternating, so sections still stand apart.
    static func shades(_ hex: String, skin: String, tone: String) -> [String: String] {
        let base = finish(hex, skin: skin, tone: tone)
        let deep = finish(darker(hex, by: 0.82), skin: skin, tone: tone)
        return ["--c1": base, "--c2": deep, "--c3": base, "--c4": deep, "--accent": base, "--band": base]
    }

    static func finish(_ hex: String, skin: String, tone: String) -> String {
        toned(skin == "classic" ? darker(hex) : hex, tone)
    }

    // Pastel: mixed with white (text on it turns dark, see .tone-pastel). Bright: more saturated.
    static func toned(_ hex: String, _ tone: String) -> String {
        guard let value = Int(hex.dropFirst(), radix: 16), hex.count == 7 else { return hex }
        var rgb = [(value >> 16) & 255, (value >> 8) & 255, value & 255].map(Double.init)
        switch tone {
        case "pastel":
            rgb = rgb.map { $0 + (255 - $0) * 0.48 }
        case "bright":
            let mean = rgb.reduce(0, +) / 3
            rgb = rgb.map { min(255, max(0, mean + ($0 - mean) * 1.3)) * 0.97 }
        default:
            return hex
        }
        return String(format: "#%02X%02X%02X", Int(rgb[0].rounded()), Int(rgb[1].rounded()), Int(rgb[2].rounded()))
    }

    static func darker(_ hex: String, by factor: Double = 0.72) -> String {
        guard let value = Int(hex.dropFirst(), radix: 16), hex.count == 7 else { return hex }
        let parts = [(value >> 16) & 255, (value >> 8) & 255, value & 255].map { Int(Double($0) * factor) }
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
