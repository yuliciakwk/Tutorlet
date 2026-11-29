import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query(sort: \Student.name) private var students: [Student]
    @State private var showingAdd = false
    @State private var selected: Student?
    @Query(filter: #Predicate<Lesson> { $0.isPlanned }, sort: \Lesson.date)
    private var planned: [Lesson]
    @State private var noteLesson: Lesson?

    var body: some View {
        if sizeClass == .compact {
            NavigationStack {
                studentList
            }
        } else {
            HStack(spacing: 0) {
                NavigationStack {
                    studentList
                }
                .frame(width: 340)

                NavigationStack {
                    if let selected {
                        StudentDetailView(student: selected)
                    } else {
                        ContentUnavailableView("Choose a student",
                            systemImage: "person.crop.circle",
                            description: Text("Pick a card to see their lessons and worksheets."))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)   // new
                            .background(Theme.background)
                    }
                }
                .id(selected.map { ObjectIdentifier($0) })
            }
        }
    }
    
    // Ticked done but no note yet.
    var catchUp: [Lesson] {
        planned.filter { $0.completedOn != nil }
    }


    var needsNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Needs a note")
                .font(.rounded(.headline, .heavy))
            ForEach(catchUp) { lesson in
                Button {
                    noteLesson = lesson
                } label: {
                    HStack {
                        Text(lesson.student?.name ?? "Student")
                            .font(.rounded(.body, .bold))
                        Text(lesson.topic)
                            .font(.rounded(.subheadline, .medium))
                            .foregroundStyle(Theme.secondaryText)
                            .lineLimit(1)
                        Spacer()
                        Text(lesson.date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.rounded(.caption, .bold))
                            .foregroundStyle(Theme.secondaryText)
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0xFBEBCF), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
    
    var studentList: some View {
        ScrollView {
            VStack(spacing: 14) {
                if !catchUp.isEmpty {
                    needsNote
                }
                if students.isEmpty {
                    Text("Add your first student with the + button.")
                        .font(.rounded(.subheadline, .medium))
                        .foregroundStyle(Theme.secondaryText)
                        .padding(.top, 40)
                }
                ForEach(students) { student in
                    card(for: student)
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                if selected === student { selected = nil }
                                context.delete(student)
                            }
                        }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(20)
        }
        .background(sizeClass == .compact ? Theme.background : Theme.sidebar)
        .navigationTitle("Your students")
        .toolbar {
            Button("Add", systemImage: "plus") {
                showingAdd = true
            }
            Button("Sample", systemImage: "wand.and.stars") {
                let student = Student(name: "Sample Student", grade: "2",
                                      subjects: "English",
                                      strengths: "Math, quick thinker",
                                      focusAreas: "Reading stamina",
                                      interests: "Games, ninjas",
                                      learningStyle: "Competitive, short focus")
                let track = Track(name: "English", kind: "Curriculum")
                context.insert(student)
                student.tracks.append(track)
                let titles = ["Capital letters", "Sentence building", "Describing words", "Short stories"]
                for (index, title) in titles.enumerated() {
                    track.topics.append(Topic(title: title, order: index))
                }
            }
        }
        .sheet(isPresented: $showingAdd) {
            AddStudentView()
        }
        .sheet(item: $noteLesson) { lesson in
            NavigationStack {
                EditLessonView(lesson: lesson)
            }
        }
    }

    // Tapping the name or the next lesson opens the student.
    @ViewBuilder
    func opener<Content: View>(for student: Student, @ViewBuilder label: () -> Content) -> some View {
        if sizeClass == .compact {
            NavigationLink { StudentDetailView(student: student) } label: { label() }
        } else {
            Button { selected = student } label: { label() }
        }
    }

    // A student's card: tapping it opens the student; today's lessons sit at the bottom with a
    // circle to tick them done (outside the card's button, so the circle gets its own tap).
    func card(for student: Student) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            opener(for: student) { StudentCard(student: student, part: .header) }
            ForEach(StudentCard.todayLessons(for: student)) { lesson in
                TodayLessonRow(lesson: lesson)
                    .transition(.asymmetric(insertion: .opacity,
                                            removal: .move(edge: .trailing).combined(with: .opacity)))
            }
            opener(for: student) { StudentCard(student: student, part: .next) }
        }
        .foregroundStyle(Theme.ink)
        .card(Theme.color(for: student))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Theme.ink, lineWidth: sizeClass != .compact && selected === student ? 3 : 0)
        )
    }
}

struct StudentCard: View {
    enum Part { case header, next }
    let student: Student
    var part: Part = .header

    // After today: today's lessons have their own rows with a circle.
    var nextLesson: Lesson? {
        let tomorrow = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)
        return student.lessons
            .filter { $0.isUpcoming && $0.date >= tomorrow }
            .sorted { $0.date < $1.date }
            .first
    }

    // Today's lessons still to tick (a ticked one slides away).
    static func todayLessons(for student: Student) -> [Lesson] {
        student.lessons
            .filter { $0.isUpcoming && Calendar.current.isDateInToday($0.date) }
            .sorted { $0.date < $1.date }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if part == .header {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(student.name)
                        .font(.rounded(.title2, .heavy))
                    Text("Grade \(student.grade) · \(student.challenge) · \(student.format)")
                        .font(.rounded(.subheadline, .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            }

            if part == .next {
            VStack(alignment: .leading, spacing: 6) {
                if let nextLesson {
                    Text("\(nextLesson.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(nextLesson.date.formatted(date: .omitted, time: .shortened))")
                        .font(.rounded(.caption, .bold))
                        .foregroundStyle(Theme.secondaryText)
                        .textCase(.uppercase)
                    Text(nextLesson.topic)
                        .font(.rounded(.subheadline, .bold))
                        .lineLimit(2)
                    Label(nextLesson.worksheets.isEmpty ? "No worksheet yet" : "Worksheet ready",
                          systemImage: nextLesson.worksheets.isEmpty ? "doc" : "checkmark.circle.fill")
                        .font(.rounded(.caption, .medium))
                        .foregroundStyle(Theme.secondaryText)
                } else {
                    Text(StudentCard.todayLessons(for: student).isEmpty ? "No lesson planned" : "Nothing planned after today")
                        .font(.rounded(.subheadline, .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

#Preview {
    ContentView()
        .modelContainer(for: Student.self, inMemory: true)
}
