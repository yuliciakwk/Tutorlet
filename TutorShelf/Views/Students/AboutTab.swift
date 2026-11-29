import SwiftUI
import SwiftData

// About tab: the profile at a glance, the worksheet style, and the monthly report.
struct AboutTab: View {
    let student: Student

    // Only rows the tutor has filled in, so a new student doesn't show a wall of blanks.
    var profileRows: [(label: String, value: String)] {
        [
            ("Strengths", student.strengths),
            ("Focus areas", student.focusAreas),
            ("Interests", student.interests),
            ("Learning style", student.learningStyle),
            ("Favourite colours", student.favoriteColors),
            ("Challenge", student.challenge),
            ("Lessons", lessonSchedule),
            ("Notes", student.notes)
        ]
        .filter { !$0.value.isEmpty }
    }

    // "Mondays 3:45 PM · 60 min", or just the length when no regular day is set.
    var lessonSchedule: String {
        let length = "\(student.lessonMinutes) min"
        guard (1...7).contains(student.lessonWeekday) else { return length }
        let day = Calendar.current.weekdaySymbols[student.lessonWeekday - 1]
        let time = student.lessonTime.formatted(date: .omitted, time: .shortened)
        return "\(day)s \(time) · \(length)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            WorksheetRecipeCard(student: student)
            profileCard
            DesignBriefCard(student: student)
            reportLink
        }
    }

    var profileCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Profile")
                    .font(.rounded(.caption, .bold))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                NavigationLink("Edit") {
                    EditStudentView(student: student)
                }
                .font(.rounded(.subheadline, .bold))
                .frame(minHeight: 44)
                .buttonStyle(.plain)
            }

            // Grid lines the values up in one column, however long each label is.
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 10) {
                ForEach(profileRows, id: \.label) { row in
                    Divider()
                    GridRow {
                        Text(row.label)
                            .font(.rounded(.subheadline, .bold))
                            .foregroundStyle(Theme.secondaryText)
                        Text(row.value)
                            .font(.rounded(.body, .semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var reportLink: some View {
        NavigationLink {
            ReportView(student: student)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "envelope")
                    .font(.title3)
                Text("Monthly report")
                    .font(.rounded(.headline, .heavy))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.secondaryText)
            }
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    let container = PreviewData.container()
    NavigationStack {
        ScrollView {
            AboutTab(student: PreviewData.jackson(in: container.mainContext))
                .padding(20)
        }
        .background(Theme.background)
    }
    .modelContainer(container)
}

// "Maya's packs look like": the style, colours, character, visuals and focus her worksheets
// will use, so the tutor can see the tailoring at a glance.
struct WorksheetRecipeCard: View {
    let student: Student

    var firstName: String { student.name.split(separator: " ").first.map(String.init) ?? student.name }

    var skin: String {
        student.designBrief?.skin == "plain" ? "plain" : student.worksheetStyle.lowercased()
    }

    var character: String? {
        let brief = student.designBrief
        let likes = [student.interests, brief?.theme ?? "", student.notes].joined(separator: ". ")
        guard let name = Mascots.preview(theme: brief?.theme, interests: student.interests, likes: likes, skin: skin,
                                         level: student.level, playfulness: brief?.playfulness) else { return nil }
        if skin == "cozy" && Mascots.animals.contains(name) { return "Animal friends, starting with the \(name)" }
        return "The \(name) character"
    }

    var rows: [(symbol: String, text: String)] {
        let brief = student.designBrief
        let colours = student.favoriteColors.isEmpty ? "the style's own colours" : student.favoriteColors.lowercased()
        var rows: [(symbol: String, text: String)] = [("paintpalette", "\(skin.capitalized) style · \(skin == "plain" ? "black and white" : colours)")]
        if let character { rows.append(("pawprint", character)) }
        if let visuals = brief?.visuals { rows.append(("photo", visuals.prefix(1).uppercased() + String(visuals.dropFirst()))) }
        if let theme = brief?.theme, !theme.isEmpty, (brief?.playfulness ?? 4) > 2 { rows.append(("sparkles", "Theme: \(theme)")) }
        let focus = student.mainFocus.isEmpty ? "Follows each lesson" : student.mainFocus
        let level = student.workingLevels.isEmpty ? "" : " · \(student.workingLevels)"
        rows.append(("target", focus + level))
        return rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(firstName)'s packs look like")
                .font(.rounded(.headline, .heavy))
            ForEach(rows, id: \.text) { row in
                Label(row.text, systemImage: row.symbol)
                    .font(.rounded(.subheadline, .semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(Theme.color(for: student))
    }
}
