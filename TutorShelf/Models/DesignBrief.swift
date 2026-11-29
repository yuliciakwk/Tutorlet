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
