import Foundation

// Engine v2: the character on the title page, each part's header and the certificate.
// The drawings live in mascots.json (shared with v1). The plan can name one; otherwise it
// comes from the brief's theme, then the student's interests.
//
// Who gets one:
// - Primary (K–3): yes, any character.
// - Intermediate (4–7): yes, but only one that comes from the plan, theme or their own
//   interests, and the little-kid ones (bunny, bear, cat) only when they asked for that animal.
// - Secondary (8–12): never.
// Also never on Plain or Classic sheets, or when the brief's playfulness is 1–2.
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

    static let littleKid: Set<String> = ["bunny", "bear", "cat"]

    static let library: [String: String] = {
        guard let text = try? WorksheetGenerator.resource("mascots", "json"),
              let library = try? JSONDecoder().decode([String: String].self, from: Data(text.utf8)) else { return [:] }
        return library
    }()

    // The character's name for this pack, or nil for none.
    static func name(plan: PackPlan, brief: DesignBrief?, interests: String, skin: String, level: String) -> String? {
        guard skin == "cozy" || skin == "game", level != "Secondary" else { return nil }
        if let brief, brief.playfulness <= 2 { return nil }
        let older = level == "Intermediate"
        if let chosen = plan.mascot?.lowercased().trimmingCharacters(in: .whitespaces) {
            if chosen == "none" { return nil }
            if library[chosen] != nil, !(older && littleKid.contains(chosen) && !asked(for: chosen, in: interests)) {
                return chosen
            }
        }
        for text in [brief?.theme, plan.theme, interests].compactMap({ $0 }) {
            if let match = match(text, skipping: older ? ["cute"] : []) {
                if older && littleKid.contains(match) && !asked(for: match, in: interests) { continue }
                return match
            }
        }
        return nil
    }

    // "Cats" in the interests counts as asking for the cat; "Animals" or "Cute things" doesn't.
    static func asked(for name: String, in interests: String) -> Bool {
        let words = aliases.first { $0.name == name }?.words.filter { $0 != "cute" } ?? []
        return words.contains { contains($0, in: interests) }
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

    static func svg(_ name: String?) -> String? {
        name.flatMap { library[$0] }
    }
}
