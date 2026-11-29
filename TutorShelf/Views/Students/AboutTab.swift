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
