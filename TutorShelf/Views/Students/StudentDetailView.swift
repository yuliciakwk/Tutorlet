import SwiftUI
import SwiftData

// The four sections of a student's page, in tab order.
enum StudentTab: String, CaseIterable, Identifiable {
    case lessons = "Lessons"
    case roadmap = "Roadmap"
    case worksheets = "Worksheets"
    case about = "About"

    var id: Self { self }
}

struct StudentDetailView: View {
    let student: Student
    @State private var tab: StudentTab = .lessons
    @State private var showingPlanLesson = false
    @State private var showingPastLessons = false

    var body: some View {
        ScrollView {
            // pinnedViews keeps the tab bar stuck to the top while the tab's content scrolls under it.
            LazyVStack(alignment: .leading, spacing: 18, pinnedViews: [.sectionHeaders]) {
                header
                    .padding(.horizontal, 20)

                Section {
                    tabContent
                        .padding(.horizontal, 20)
                } header: {
                    StudentTabBar(selection: $tab)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(Theme.background)
                }
            }
            .padding(.vertical, 20)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.ink)
        .navigationTitle(student.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Plan lesson", systemImage: "calendar.badge.plus") {
                showingPlanLesson = true
            }
        }
        .sheet(isPresented: $showingPlanLesson) {
            PlanLessonView(student: student)
        }
        .sheet(isPresented: $showingPastLessons) {
            PastLessonsSheet(student: student)
        }
    }

    // Only the chosen tab is built, so each tab can keep its own sheets and file pickers.
    @ViewBuilder
    var tabContent: some View {
        switch tab {
        case .lessons: LessonsTab(student: student)
        case .roadmap: RoadmapList(student: student)
        case .worksheets: WorksheetList(student: student)
        case .about: AboutTab(student: student)
        }
    }

    var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(student.name)
                .font(.rounded(.largeTitle, .heavy))
            Text("Grade \(student.grade) · \(student.subjects) · \(student.format)")
                .font(.rounded(.subheadline, .medium))
                .foregroundStyle(Theme.secondaryText)
            if !student.lessonsToConfirm.isEmpty {
                Button {
                    showingPastLessons = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "clock.arrow.circlepath")
                        Text(student.lessonsToConfirm.count == 1 ? "1 past lesson to confirm"
                                                                 : "\(student.lessonsToConfirm.count) past lessons to confirm")
                        Image(systemName: "chevron.right").font(.caption.bold())
                    }
                    .font(.rounded(.footnote, .bold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                StatTile(value: "\(student.pastLessons.count)", label: "lessons")
                StatTile(value: "\(student.worksheets.count)", label: "packs")
                StatTile(value: student.nextLessonDate?.formatted(.dateTime.weekday(.abbreviated)) ?? "–",
                         label: student.nextLessonDate?.formatted(date: .omitted, time: .shortened) ?? "next lesson")
            }
            .padding(.top, 8)
            if let mood = student.lastLessonMood {
                Label("Last lesson: \(mood.text)", systemImage: mood.symbol)
                    .font(.rounded(.footnote, .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.top, 4)
            }
            if student.interests.isEmpty || student.learningStyle.isEmpty {
                NavigationLink {
                    EditStudentView(student: student)
                } label: {
                    Label("Add interests and learning style to personalise worksheets", systemImage: "sparkles")
                        .font(.rounded(.footnote, .bold))
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(Theme.color(for: student))
        // Tapping the name card opens their About tab (the link inside still works on its own).
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { tab = .about } }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Shows their About tab")
    }
}

// One number on the name card: "12 lessons", "8 packs", "Tue 4:00 PM".
struct StatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.rounded(.title3, .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.rounded(.caption, .medium))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// The pill-shaped tab switcher from the design: white track, dark pill on the chosen tab.
struct StudentTabBar: View {
    @Binding var selection: StudentTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(StudentTab.allCases) { tab in
                let isSelected = tab == selection
                Button {
                    withAnimation(.snappy) { selection = tab }
                } label: {
                    // Each tab is at least as wide as its word (so "Worksheets" never squashes on a
                    // phone); the rest of the width is shared, so on iPad they stay equal.
                    Text(tab.rawValue)
                        .font(.rounded(.subheadline, .bold))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .fixedSize()
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(isSelected ? Color.white : Theme.secondaryText)
                        .background(isSelected ? Theme.ink : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

#Preview {
    let container = PreviewData.container()
    NavigationStack {
        StudentDetailView(student: PreviewData.jackson(in: container.mainContext))
    }
    .modelContainer(container)
}
