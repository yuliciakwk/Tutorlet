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
                Text(BriefWords.headline(brief))
                    .font(.rounded(.title3, .heavy))
                Text(BriefWords.details(brief))
                    .font(.rounded(.subheadline, .bold))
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

    static func headline(_ brief: DesignBrief) -> String {
        guard let theme = brief.theme else { return playfulness(brief.playfulness) }
        return "\(playfulness(brief.playfulness)) · \(firstCapital(theme)) theme"
    }

    static func details(_ brief: DesignBrief) -> String {
        // Just the three things a tutor scans for; tone, visuals and the reason live in Edit.
        ["\(firstCapital(brief.skin)) look", colors(brief.colorLevel), reward(brief.reward)]
            .joined(separator: " · ")
    }
}
