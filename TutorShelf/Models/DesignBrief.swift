import Foundation

// How one student's worksheets should look and feel. The AI infers it once from the
// profile and lesson feedback; it's saved on the student and the tutor can edit it.
nonisolated struct DesignBrief: Codable, Equatable {
    var playfulness: Int        // 1 = plain and serious … 5 = full game
    var skin: String            // "plain", "classic", "cozy" or "game"
    var theme: String?          // e.g. "ninjas"; nil means no theme
    var reward: String          // "none", or one or more of "certificate", "bingo", "boss", e.g. "certificate, boss"
    var visuals: String         // "mostly text", "balanced" or "mostly pictures"
    var tone: String            // e.g. "calm and encouraging"
    var rationale: String       // one line: why this fits the student
    var editedByTutor: Bool?    // true once the tutor has changed it by hand
    var colors: String?         // "calm", "balanced" or "bright"; nil means decide from playfulness
    var icons: String?          // "stars", "hearts", "faces" or "circles" for ratings; nil means stars
    var colorTone: String?      // "pastel", "classic" or "bright"; nil means automatic (see defaultTone)
    // Themes. `theme` is what the student is "into right now", typed by the tutor: while it's set,
    // every pack uses it. Otherwise packs rotate through the student's interests, one per pack.
    var skippedThemes: [String]?  // interests the tutor left out of the rotation (lowercased)
    var noTheme: Bool?            // "No theme": packs have no theme at all
    var themeHistory: [String]?   // themes of recent packs, newest first, so the rotation moves on

    static let skins = ["plain", "classic", "cozy", "game"]
    static let rewards = ["none", "certificate", "bingo", "boss"]
    static let endingOptions = ["certificate", "bingo", "boss"]

    // The endings chosen. Reads both the old single choice ("bingo") and a list ("certificate, boss").
    var endings: [String] {
        let chosen = reward.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        return Self.endingOptions.filter { chosen.contains($0) }
    }

    // Turns one ending on or off, keeping the others. No endings left means "none".
    mutating func setEnding(_ ending: String, on: Bool) {
        var chosen = endings.filter { $0 != ending }
        if on { chosen.append(ending) }
        let ordered = Self.endingOptions.filter { chosen.contains($0) }
        reward = ordered.isEmpty ? "none" : ordered.joined(separator: ", ")
    }
    static let visualOptions = ["mostly text", "balanced", "mostly pictures"]
    static let colorOptions = ["calm", "balanced", "bright"]
    static let iconOptions = ["stars", "hearts", "faces", "circles"]
    static let toneOptions = ["pastel", "classic", "bright"]

    // Automatic tone: bright for game packs, pastel for cozy packs below Grade 8, else classic.
    static func defaultTone(skin: String, level: String) -> String {
        if skin == "game" { return "bright" }
        if skin == "cozy" && level != "Secondary" { return "pastel" }
        return "classic"
    }

    func resolvedTone(level: String) -> String {
        if let colorTone, Self.toneOptions.contains(colorTone) { return colorTone }
        return Self.defaultTone(skin: skin, level: level)
    }

    // The icon to use for ratings and decorations: stars unless another was chosen.
    var iconStyle: String {
        if let icons, Self.iconOptions.contains(icons) { return icons }
        return "stars"
    }

    // How the worksheet's self-check wording should match the icons.
    var iconWording: String {
        switch iconStyle {
        case "faces": "faces from unhappy to happy. Self-check label under 6 words, e.g. \"Circle how it felt:\""
        case "circles": "numbers 1 to 5. Self-check label under 6 words, e.g. \"Circle a number:\""
        default: "\(iconStyle). Self-check label under 6 words, e.g. \"How did I do?\""
        }
    }

    // The colour level to use: the one set, or one that matches playfulness.
    var colorLevel: String {
        if let colors, Self.colorOptions.contains(colors) { return colors }
        switch playfulness {
        case ...2: return "calm"
        case 3: return "balanced"
        default: return "bright"
        }
    }

    // MARK: Themes

    // What they're into right now, when the tutor typed it. It pauses the rotation.
    var intoRightNow: String? {
        guard let theme = theme?.trimmingCharacters(in: .whitespaces), !theme.isEmpty else { return nil }
        return theme
    }

    // The student's interests, one per comma, as the rotation's chips.
    static func interestList(_ interests: String) -> [String] {
        var list: [String] = []
        for item in interests.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
            where !item.isEmpty && item.count <= 30 && !list.contains(where: { $0.lowercased() == item.lowercased() }) {
            list.append(item)
        }
        return list
    }

    // The interests the packs take turns with (all of them, minus any the tutor left out).
    func rotation(interests: String) -> [String] {
        let skipped = Set((skippedThemes ?? []).map { $0.lowercased() })
        return Self.interestList(interests).filter { !skipped.contains($0.lowercased()) }
    }

    // This pack's one theme: what they're into right now; else the next interest in turn (the one
    // used longest ago, or never); else none. Playfulness 1–2 never has a theme.
    func packTheme(interests: String) -> String? {
        guard playfulness >= 3 else { return nil }
        if let intoRightNow { return intoRightNow }
        if noTheme == true { return nil }
        let history = (themeHistory ?? []).map { $0.lowercased() }
        var next: String?
        var longestAgo = -1
        for option in rotation(interests: interests) {
            let age = history.firstIndex(of: option.lowercased()) ?? Int.max
            if age > longestAgo {
                next = option
                longestAgo = age
            }
        }
        return next
    }

    // After a pack is made: remember its theme so the next pack moves on to another interest.
    mutating func remember(theme: String) {
        var history = (themeHistory ?? []).filter { $0.lowercased() != theme.lowercased() }
        history.insert(theme, at: 0)
        themeHistory = Array(history.prefix(10))
    }

    // The AI's reply can drift outside the allowed values. This pulls every field back in.
    func cleaned() -> DesignBrief {
        var brief = self
        brief.playfulness = min(max(playfulness, 1), 5)
        if !Self.skins.contains(skin) { brief.skin = playfulness <= 2 ? "plain" : "classic" }
        brief.reward = endings.isEmpty ? "none" : endings.joined(separator: ", ")   // any combination, or none
        if !Self.visualOptions.contains(visuals) { brief.visuals = "balanced" }
        if let colors, !Self.colorOptions.contains(colors) { brief.colors = nil }
        if let icons, !Self.iconOptions.contains(icons) { brief.icons = nil }
        if let colorTone, !Self.toneOptions.contains(colorTone) { brief.colorTone = nil }
        if let theme, theme.trimmingCharacters(in: .whitespaces).isEmpty { brief.theme = nil }
        return brief
    }
}
