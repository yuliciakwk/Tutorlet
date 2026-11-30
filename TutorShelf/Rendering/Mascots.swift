import Foundation

// Engine v2: the character on the title page, each part's header and the certificate.
// The drawings are heads only, in two styles (mascot-heads.json): flat for game packs,
// outlined for everything else. v1 keeps its own full-body drawings (mascots.json).
// The plan can name one; otherwise it comes from the brief's theme, then the interests.
//
// Who gets one:
// - Primary (K–3): yes, any character.
// - Intermediate (4–7): yes, but only one that comes from the plan, theme or their own
//   interests, and the little-kid ones (bunny, bear, cat) only when they asked for that animal
//   or for animals or cute things.
// Cozy packs also give each part's header its own animal friend (friends(main:)).
// - Secondary (8–12): never.
// Also never on Plain or Classic sheets, or when the brief's playfulness is 1–2.
nonisolated enum Mascots {
    // Words in a theme or interest that point to each character. The first match wins.
    static let aliases: [(name: String, words: [String])] = [
        ("hero", ["superhero", "super hero", "hero", "comic"]),
        ("gamer", ["video game", "videogame", "gaming", "gamer", "console", "minecraft", "roblox"]),
        ("robot", ["robot", "coding", "code", "tech", "computer", "lego"]),
        ("dino", ["dinosaur", "dino", "jurassic", "fossil", "t-rex"]),
        ("dragon", ["dragon", "fantasy", "magic", "wizard"]),
        ("knight", ["knight", "castle", "quest", "medieval", "adventure"]),
        ("ninja", ["ninja", "dojo", "karate", "martial art", "samurai"]),
        ("astronaut", ["space", "rocket", "planet", "galaxy", "astronaut", "solar system"]),
        ("racer", ["car", "racing", "race", "truck", "vehicle", "train"]),
        ("basketball", ["basketball", "nba", "hoops"]),
        ("hockey", ["hockey", "nhl"]),
        ("baseball", ["baseball", "softball", "t-ball"]),
        ("tennis", ["tennis", "badminton"]),
        ("soccer", ["soccer", "football", "sport", "league"]),
        ("music", ["music", "piano", "song", "singing", "guitar", "violin", "band"]),
        ("artist", ["art", "drawing", "painting", "paint", "craft"]),
        ("frog", ["frog", "pond", "swamp"]),
        ("chef", ["cooking", "baking", "chef", "food", "kitchen"]),
        ("owl", ["nature", "forest", "owl", "bird", "outdoor", "camping"]),
        ("dog", ["dog", "puppy", "puppies", "animal", "pet"]),
        ("cat", ["cat", "kitten", "kitty"]),
        ("bunny", ["bunny", "rabbit", "cute"]),
        ("bear", ["bear", "teddy"]),
    ]

    static let littleKid: Set<String> = ["bunny", "bear", "cat"]

    // style → name → SVG
    static let heads: [String: [String: String]] = {
        guard let url = Bundle.main.url(forResource: "mascot-heads", withExtension: "json"),
              let text = try? String(contentsOf: url, encoding: .utf8),
              let heads = try? JSONDecoder().decode([String: [String: String]].self, from: Data(text.utf8)) else { return [:] }
        return heads
    }()

    // The names that exist (the same in both styles).
    static var library: [String: String] { heads["outline"] ?? [:] }

    // Older plans used the earlier names.
    static let renamed = ["gamepad": "gamer", "ball": "soccer", "note": "music", "palette": "artist",
                          "car": "racer", "rocket": "astronaut"]

    // The character's name for this pack, or nil for none.
    // `likes` is everything the tutor wrote about what the student likes (interests, the brief's
    // theme, notes): it decides whether an older student asked for cute animals.
    static func name(plan: PackPlan, brief: DesignBrief?, interests: String, likes: String? = nil,
                     skin: String, level: String) -> String? {
        let likes = likes ?? interests
        guard skin == "cozy" || skin == "game", level != "Secondary" else { return nil }
        if let brief, brief.playfulness <= 2 { return nil }
        let older = level == "Intermediate"
        if var chosen = plan.mascot?.lowercased().trimmingCharacters(in: .whitespaces) {
            chosen = renamed[chosen] ?? chosen
            if chosen == "none" { return nil }
            if library[chosen] != nil, !(older && littleKid.contains(chosen) && !asked(for: chosen, in: likes)) {
                // The character always fits this pack's own theme: a "ninjas" pack whose plan
                // picked a basketball gets the ninja. A theme that names both ("space ninjas")
                // keeps the plan's pick.
                if let theme = plan.theme, let fits = match(theme), fits != chosen, !mentions(chosen, in: theme),
                   !(older && littleKid.contains(fits) && !asked(for: fits, in: likes)) {
                    return fits
                }
                return chosen
            }
        }
        // No usable pick: this pack's theme first, then the style's theme, then the interests.
        return themed([plan.theme, brief?.theme, interests].compactMap { $0 }, likes: likes, older: older)
    }

    // The character from the themes and interests, in that order (no plan yet). Used by name(plan:)
    // and by the About tab's worksheet recipe.
    static func themed(_ texts: [String], likes: String, older: Bool) -> String? {
        for text in texts {
            if let match = match(text, skipping: older && !wantsCute(likes) ? ["cute"] : []) {
                if older && littleKid.contains(match) && !asked(for: match, in: likes) { continue }
                return match
            }
        }
        // Said anywhere that they like animals or cute things: a cute animal friend.
        if wantsCute(likes) {
            if let animal = match(likes), animals.contains(animal) { return animal }
            return "bunny"
        }
        return nil
    }

    // What the About tab shows for a student's packs before any plan exists.
    static func preview(theme: String?, interests: String, likes: String, skin: String,
                        level: String, playfulness: Int?) -> String? {
        guard skin == "cozy" || skin == "game", level != "Secondary", (playfulness ?? 4) > 2 else { return nil }
        return themed([theme, interests].compactMap { $0 }, likes: likes, older: level == "Intermediate")
    }

    // "Cats" in the interests counts as asking for the cat; "Animals" or "Cute things" doesn't.
    static func asked(for name: String, in interests: String) -> Bool {
        if littleKid.contains(name) && wantsCute(interests) { return true }
        let words = aliases.first { $0.name == name }?.words.filter { $0 != "cute" } ?? []
        return words.contains { contains($0, in: interests) }
    }

    // "Animals", "cute things", "kawaii": an older student who asks for cute gets the cute animals too.
    static func wantsCute(_ interests: String) -> Bool {
        ["cute", "animal", "kawaii", "plush", "stuffie", "pet"].contains { contains($0, in: interests) }
    }

    // Cozy packs: a different animal friend on each part's header, like the Cozy Math Journal.
    // Only when the pack's character is an animal: it comes first, then animals the student
    // named, then the rest.
    static let animals = ["bunny", "cat", "bear", "dog", "owl", "frog"]
    static func friends(main: String?, interests: String, level: String) -> [String] {
        guard let main else { return [] }
        // A superhero, robot or ninja pack keeps its own character on every part.
        guard animals.contains(main) else { return [main] }
        let cuteOK = level == "Primary" || wantsCute(interests)
        let allowed = animals.filter { cuteOK || !littleKid.contains($0) }
        let named = allowed.filter { asked(for: $0, in: interests) }
        var list = [main]
        for name in named + allowed where !list.contains(name) && library[name] != nil { list.append(name) }
        return list
    }

    // Whether the text uses one of this character's words.
    static func mentions(_ name: String, in text: String) -> Bool {
        aliases.first { $0.name == name }?.words.contains { Self.contains($0, in: text) } ?? false
    }

    static func contains(_ word: String, in text: String) -> Bool {
        let pattern = "[^a-z]" + NSRegularExpression.escapedPattern(for: word) + "s?[^a-z]"
        return (" " + text.lowercased() + " ").range(of: pattern, options: .regularExpression) != nil
    }

    // The character whose word appears first in the text ("Video games, soccer" → gamepad).
    static func match(_ text: String, skipping skipped: Set<String> = []) -> String? {
        let lower = " " + text.lowercased() + " "
        var best: (name: String, at: String.Index)?
        for (name, words) in aliases where library[name] != nil {
            for word in words where !skipped.contains(word) {
                // Whole words only, so "art" doesn't match "smart" (a trailing "s" is fine).
                let pattern = "[^a-z]" + NSRegularExpression.escapedPattern(for: word) + "s?[^a-z]"
                if let range = lower.range(of: pattern, options: .regularExpression),
                   best == nil || range.lowerBound < best!.at {
                    best = (name, range.lowerBound)
                }
            }
        }
        return best?.name
    }

    // Flat heads for game packs, outlined heads for the rest.
    static func svg(_ name: String?, skin: String = "cozy") -> String? {
        guard let name else { return nil }
        let style = skin == "game" ? "flat" : "outline"
        return heads[style]?[renamed[name] ?? name]
    }
}
