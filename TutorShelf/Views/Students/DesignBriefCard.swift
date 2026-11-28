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

    static func reward(_ reward: String) -> String {
        switch reward {
        case "certificate": "Ends with a certificate"
        case "bingo": "Ends with bingo"
        case "boss": "Ends with a boss question"
        default: "No reward page"
        }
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
