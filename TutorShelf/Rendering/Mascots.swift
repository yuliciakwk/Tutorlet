import Foundation

// Engine v2: the character on the title page, each part's header and the certificate.
// The drawings live in mascots.json (shared with v1). The plan can name one; otherwise it
// comes from the brief's theme, then the student's interests. Plain and Classic sheets, and
// briefs with playfulness 1–2, get none.
enum Mascots {
    // Words in a theme or interest that point to each character. The first match wins.
    static let aliases: [(name: String, words: [String])] = [
        ("hero", ["superhero", "super hero", "hero", "comic"]),
        ("gamepad", ["video game", "videogame", "gaming", "gamer", "console"]),
        ("robot", ["robot", "coding", "code", "tech", "computer", "lego"]),
        ("dino", ["dinosaur", "dino", "jurassic", "fossil", "t-rex"]),
        ("dragon", ["dragon", "fantasy", "magic", "wizard"]),
        ("knight", ["knight", "castle", "quest", "medieval", "adventure"]),
        ("ninja", ["ninja", "dojo", "karate", "martial art", "samurai"]),
        ("rocket", ["space", "rocket", "planet", "galaxy", "astronaut", "solar system"]),
        ("car", ["car", "racing", "race", "truck", "vehicle", "train"]),
        ("ball", ["soccer", "football", "sport", "basketball", "hockey", "baseball", "tennis"]),
        ("note", ["music", "piano", "song", "singing", "guitar", "violin", "band"]),
        ("palette", ["art", "drawing", "painting", "paint", "craft"]),
        ("chef", ["cooking", "baking", "chef", "food", "kitchen"]),
        ("owl", ["nature", "forest", "owl", "bird", "outdoor", "camping"]),
        ("dog", ["dog", "puppy", "puppies", "animal", "pet"]),
        ("cat", ["cat", "kitten", "kitty"]),
        ("bunny", ["bunny", "rabbit", "cute"]),
        ("bear", ["bear", "teddy"]),
    ]

    static let library: [String: String] = {
        guard let text = try? WorksheetGenerator.resource("mascots", "json"),
              let library = try? JSONDecoder().decode([String: String].self, from: Data(text.utf8)) else { return [:] }
        return library
    }()

    // The character's name for this pack, or nil for none.
    static func name(plan: PackPlan, brief: DesignBrief?, interests: String, skin: String) -> String? {
        guard skin == "cozy" || skin == "game" else { return nil }
        if let brief, brief.playfulness <= 2 { return nil }
        if let chosen = plan.mascot?.lowercased().trimmingCharacters(in: .whitespaces) {
            if chosen == "none" { return nil }
            if library[chosen] != nil { return chosen }
        }
        for text in [brief?.theme, plan.theme, interests].compactMap({ $0 }) {
            if let match = match(text) { return match }
        }
        return nil
    }

    // The character whose word appears first in the text ("Video games, soccer" → gamepad).
    static func match(_ text: String) -> String? {
        let lower = " " + text.lowercased() + " "
        var best: (name: String, at: String.Index)?
        for (name, words) in aliases where library[name] != nil {
            for word in words {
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

    static func svg(_ name: String?) -> String? {
        name.flatMap { library[$0] }
    }
}
