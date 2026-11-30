import SwiftUI

// Shows how this student's worksheets will look and feel, in plain words.
struct DesignBriefCard: View {
    let student: Student
    @State private var making = false
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Worksheet style")
                Spacer()
                if student.designBrief?.editedByTutor == true {
                    Text("Edited by you")
                }
            }
            .font(.rounded(.caption, .bold))
            .foregroundStyle(Theme.secondaryText)

            if making {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading the profile…").font(.rounded(.subheadline, .medium))
                }
                .padding(.vertical, 6)
            } else if let brief = student.designBrief {
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 6) {
                        PagePreview(student: student)
                        ColorDots(student: student)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(BriefWords.headline(brief, interests: student.interests))
                            .font(.rounded(.title3, .heavy))
                        Text(PackGist.line(for: student))
                            .font(.rounded(.subheadline, .semibold))
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                if student.briefIsStale && brief.editedByTutor != true {
                    Label("New feedback since this was made. It updates with the next worksheet.",
                          systemImage: "arrow.triangle.2.circlepath")
                        .font(.rounded(.footnote, .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
                HStack(spacing: 10) {
                    NavigationLink {
                        EditBriefView(student: student)
                    } label: {
                        Text("Edit").frame(maxWidth: .infinity)
                    }
                    Button {
                        Task { await remake() }
                    } label: {
                        Text(brief.editedByTutor == true ? "Let the app decide" : "Redo")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(SecondaryButtonStyle())
            } else {
                Text("Not made yet")
                    .font(.rounded(.title3, .bold))
                Text("The app works out the style from the profile when you make the first worksheet.")
                    .font(.rounded(.subheadline, .medium))
                    .foregroundStyle(Theme.secondaryText)
                Button {
                    Task { await remake() }
                } label: {
                    Label("Make it now", systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }

            if failed {
                Text("Couldn't reach the AI. Try again in a moment.")
                    .font(.rounded(.footnote, .medium))
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // Asks for a fresh brief. This replaces any hand edits, which is what "Let the app decide" means.
    func remake() async {
        making = true
        failed = false
        do {
            let brief = try await DesignBriefMaker.make(for: student)
            student.designBrief = brief
            student.worksheetStyle = DesignBriefMaker.style(for: brief)
        } catch {
            failed = true
        }
        making = false
    }
}

// Turns the brief's values into words a tutor reads at a glance.
enum BriefWords {
    static func playfulness(_ level: Int) -> String {
        switch level {
        case 1: "Plain and serious"
        case 2: "Mostly plain"
        case 3: "A little fun"
        case 4: "Playful"
        default: "Full game"
        }
    }

    // "Ends with a certificate", or for several: "Ends with a certificate, bingo and a boss question".
    static func reward(_ reward: String) -> String {
        let words: [String: String] = ["certificate": "a certificate", "bingo": "bingo", "boss": "a boss question"]
        var names: [String] = []
        for part in reward.split(separator: ",") {
            if let name = words[part.trimmingCharacters(in: .whitespaces)] {
                names.append(name)
            }
        }
        guard let last = names.last else { return "No reward page" }
        if names.count == 1 { return "Ends with " + last }
        return "Ends with " + names.dropLast().joined(separator: ", ") + " and " + last
    }

    // Each ending in the brief editor's Ending menu.
    static func ending(_ ending: String) -> String {
        switch ending {
        case "certificate": "Ends with a certificate"
        case "bingo": "Ends with bingo (math)"
        default: "Ends with a boss question"
        }
    }

    // What the Ending row shows: "Certificate, Bingo, Boss" or "None".
    static func endingsSummary(_ endings: [String]) -> String {
        let names: [String: String] = ["certificate": "Certificate", "bingo": "Bingo", "boss": "Boss"]
        let chosen = endings.compactMap { names[$0] }
        return chosen.isEmpty ? "None" : chosen.joined(separator: ", ")
    }

    static func colors(_ level: String) -> String {
        switch level {
        case "calm": "Calm colours"
        case "balanced": "A few colours"
        default: "Bright colours"
        }
    }

    static func icons(_ icons: String) -> String {
        switch icons {
        case "hearts": "Hearts"
        case "faces": "Faces"
        case "circles": "Numbers 1–5"
        default: "Stars"
        }
    }

    static func firstCapital(_ text: String) -> String {
        text.prefix(1).uppercased() + text.dropFirst()
    }

    // "Playful · Pokémon theme", or "Playful · Sports next" while the interests take turns.
    static func headline(_ brief: DesignBrief, interests: String) -> String {
        guard let theme = brief.packTheme(interests: interests) else { return playfulness(brief.playfulness) }
        let rotating = brief.intoRightNow == nil && brief.rotation(interests: interests).count > 1
        return "\(playfulness(brief.playfulness)) · \(firstCapital(theme)) \(rotating ? "next" : "theme")"
    }

    static func details(_ brief: DesignBrief) -> String {
        // Just the three things a tutor scans for; tone, visuals and the reason live in Edit.
        ["\(firstCapital(brief.skin)) look", firstCapital(brief.colorTone ?? "automatic") + " colours", reward(brief.reward)]
            .joined(separator: " · ")
    }
}

// What a student's packs will look like, worked out the same way the worksheets do it.
enum PackGist {
    static func skin(for student: Student) -> String {
        student.designBrief?.skin == "plain" ? "plain" : student.worksheetStyle.lowercased()
    }

    static func palette(for student: Student) -> [String: String] {
        let brief = student.designBrief
        return PageStyle.make(skin: skin(for: student), planPalette: nil, colorLevel: brief?.colorLevel ?? "balanced",
                              icons: brief?.iconStyle ?? "stars", partLabel: "Part",
                              favorites: student.favoriteColors, tone: tone(for: student),
                              rotation: student.worksheets.count).palette
    }

    static func tone(for student: Student) -> String {
        student.designBrief?.resolvedTone(level: student.level)
            ?? DesignBrief.defaultTone(skin: skin(for: student), level: student.level)
    }

    // The pack's colours in order, for the preview: favourites, or the look's own two.
    static func colors(for student: Student) -> [String] {
        let skin = skin(for: student)
        var picks = PageStyle.favoriteColors(student.favoriteColors)
        if picks.count >= 3 {
            let start = student.worksheets.count % picks.count
            picks = Array(picks[start...] + picks[..<start])
        }
        if skin != "plain", !picks.isEmpty {
            return picks.map { PageStyle.finish($0, skin: skin, tone: tone(for: student)) }
        }
        let palette = palette(for: student)
        return [palette["--c1"], palette["--c2"]].compactMap { $0 }
    }

    static func character(for student: Student) -> String? {
        let brief = student.designBrief
        let likes = [student.interests, brief?.theme ?? "", student.notes].joined(separator: ". ")
        return Mascots.preview(theme: brief?.packTheme(interests: student.interests), interests: student.interests, likes: likes,
                               skin: skin(for: student), level: student.level, playfulness: brief?.playfulness)
    }

    // "Cozy · pink and purple · animal friends · calm colours"
    static func line(for student: Student) -> String {
        let skin = skin(for: student)
        var words = [skin.capitalized]
        let picked = student.favoriteColors.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        if skin == "plain" {
            words.append("black and white")
        } else if !picked.isEmpty {
            words.append(picked.count == 1 ? picked[0] : picked.dropLast().joined(separator: ", ") + " and " + picked.last!)
        }
        if let name = character(for: student) {
            words.append(skin == "cozy" && Mascots.animals.contains(name) ? "animal friends" : "\(name) character")
        }
        if skin == "cozy" || skin == "game" {
            words.append("\(tone(for: student)) colours")
        }
        return words.joined(separator: " · ")
    }

    // An SF Symbol standing in for the character in the little preview.
    static func symbol(for name: String) -> String {
        let symbols = ["hero": "bolt.fill", "robot": "cpu", "dino": "lizard.fill", "dragon": "flame.fill",
                       "knight": "shield.fill", "ninja": "figure.martial.arts", "astronaut": "moon.stars.fill",
                       "racer": "car.fill", "soccer": "soccerball", "basketball": "basketball.fill", "hockey": "hockey.puck.fill", "baseball": "baseball.fill", "tennis": "tennisball.fill", "music": "music.note", "artist": "paintbrush.fill",
                       "chef": "fork.knife", "gamer": "gamecontroller.fill", "frog": "leaf.fill"]
        return symbols[name] ?? "pawprint.fill"
    }
}

// A tiny drawing of the top of a part's first page, in the student's style and colours.
struct PagePreview: View {
    let student: Student

    func color(_ key: String, _ palette: [String: String]) -> Color {
        let hex = palette[key].flatMap { UInt32($0.dropFirst(), radix: 16) } ?? 0x1E1B2E
        return Color(hex: hex)
    }

    var body: some View {
        let palette = PackGist.palette(for: student)
        let skin = PackGist.skin(for: student)
        let first = color("--c1", palette), second = color("--c2", palette)
        let banded = skin == "cozy" || skin == "game"
        VStack(alignment: .leading, spacing: 0) {
            // The part's header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Capsule().fill(banded ? (skin == "game" ? .white : first) : first).frame(width: 30, height: 6)
                    Capsule().fill(skin == "game" ? .white : Theme.ink).frame(width: 56, height: 7)
                }
                Spacer()
                if let name = PackGist.character(for: student) {
                    Image(systemName: PackGist.symbol(for: name))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(skin == "game" ? first : first.mix(with: .black, by: 0.3))
                        .frame(width: 24, height: 24)
                        .background(skin == "game" ? .white : first.opacity(0.25), in: Circle())
                }
            }
            .padding(8)
            .frame(height: 38)
            .background(banded ? (skin == "game" ? first : first.opacity(0.15)) : .clear)
            .overlay(alignment: .bottom) {
                if !banded { Rectangle().fill(first).frame(height: 1).padding(.horizontal, 8) }
            }
            // A section bar and two answer boxes
            VStack(alignment: .leading, spacing: 6) {
                if banded {
                    Capsule().fill(second).frame(width: 84, height: 9)
                } else {
                    Rectangle().fill(second).frame(width: 84, height: 2)
                }
                HStack(spacing: 5) {
                    ForEach(0..<2, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: banded ? 5 : 2).stroke(second, lineWidth: 1).frame(height: 24)
                    }
                }
            }
            .padding(8)
        }
        .frame(width: 124)
        .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.background, lineWidth: 1.5))
        .accessibilityHidden(true)
    }
}

// The pack's colours under the preview: two are intertwined; three or four, one per part.
struct ColorDots: View {
    let student: Student

    var body: some View {
        let colors = PackGist.colors(for: student)
        if colors.count >= 2 {
            HStack(spacing: 4) {
                ForEach(Array(colors.enumerated()), id: \.offset) { _, hex in
                    Circle()
                        .fill(Color(hex: UInt32(hex.dropFirst(), radix: 16) ?? 0))
                        .frame(width: 12, height: 12)
                }
            }
            .accessibilityHidden(true)
        }
    }
}
