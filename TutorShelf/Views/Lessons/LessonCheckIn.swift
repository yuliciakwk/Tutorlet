import SwiftUI
import SwiftData

// Today's lesson on a student's card: a circle to tick it done (which asks for quick feedback),
// and a long press for Moved or Cancelled.
struct TodayLessonRow: View {
    let lesson: Lesson
    @State private var showingDone = false
    @State private var moving = false
    @State private var cancelling = false

    var done: Bool { lesson.isTaught }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if !done { showingDone = true }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(done ? Theme.ink : Theme.secondaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Lesson done" : "Mark lesson done")
            VStack(alignment: .leading, spacing: 2) {
                Text("Today · \(lesson.date.formatted(date: .omitted, time: .shortened))")
                    .font(.rounded(.caption, .bold))
                    .foregroundStyle(Theme.secondaryText)
                    .textCase(.uppercase)
                Text(lesson.topic)
                    .font(.rounded(.subheadline, .bold))
                    .strikethrough(done)
                    .foregroundStyle(done ? Theme.secondaryText : Theme.ink)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 2)
        .padding(.trailing, 12)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contextMenu {
            if !done {
                Button("Moved to another day", systemImage: "calendar") { moving = true }
                Button("Cancelled", systemImage: "xmark.circle", role: .destructive) { cancelling = true }
            }
        }
        .sheet(isPresented: $showingDone) { LessonDoneSheet(lesson: lesson) }
        .sheet(isPresented: $moving) { MoveLessonSheet(lesson: lesson) }
        .cancelAlert(for: lesson, isPresented: $cancelling)
    }
}

// Past lessons nobody ticked, from the line under a student's name: Done, Moved or Cancelled.
struct PastLessonsSheet: View {
    let student: Student
    @Environment(\.dismiss) private var dismiss
    @State private var doneLesson: Lesson?
    @State private var movingLesson: Lesson?
    @State private var cancelling: Lesson?

    var lessons: [Lesson] { student.lessonsToConfirm }

    var body: some View {
        NavigationStack {
            List {
                if lessons.isEmpty {
                    Text("All caught up.")
                        .foregroundStyle(Theme.secondaryText)
                }
                ForEach(lessons) { lesson in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lesson.topic)
                                .font(.rounded(.body, .bold))
                                .lineLimit(1)
                            Text(lesson.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                                .font(.rounded(.caption, .medium))
                                .foregroundStyle(Theme.secondaryText)
                        }
                        Spacer()
                        Menu {
                            Button("Done", systemImage: "checkmark") { doneLesson = lesson }
                            Button("Moved to another day", systemImage: "calendar") { movingLesson = lesson }
                            Button("Cancelled", systemImage: "xmark.circle", role: .destructive) { cancelling = lesson }
                        } label: {
                            Text("Confirm")
                                .font(.rounded(.subheadline, .bold))
                                .frame(minHeight: 44)
                        }
                    }
                }
            }
            .font(.rounded(.body))
            .navigationTitle("Past lessons to confirm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(item: $doneLesson) { LessonDoneSheet(lesson: $0) }
            .sheet(item: $movingLesson) { MoveLessonSheet(lesson: $0) }
            .cancelAlert(for: cancelling, isPresented: Binding(get: { cancelling != nil },
                                                               set: { if !$0 { cancelling = nil } }))
        }
    }
}

extension View {
    // "Cancel this lesson?" Removes the lesson; its worksheet stays in the library.
    func cancelAlert(for lesson: Lesson?, isPresented: Binding<Bool>) -> some View {
        modifier(CancelLessonAlert(lesson: lesson, isPresented: isPresented))
    }
}

struct CancelLessonAlert: ViewModifier {
    let lesson: Lesson?
    @Binding var isPresented: Bool
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.alert("Cancel this lesson?", isPresented: $isPresented) {
            Button("Cancel lesson", role: .destructive) {
                if let lesson { context.delete(lesson) }
            }
            Button("Keep it", role: .cancel) { }
        } message: {
            Text("The lesson is removed. Its worksheet stays in the library.")
        }
    }
}

// Quick feedback when a lesson is ticked done. Save with a note finishes the lesson;
// without one it waits in Needs a note. The rating and pack feedback tune the next pack.
struct LessonDoneSheet: View {
    @Bindable var lesson: Lesson
    @Environment(\.dismiss) private var dismiss
    @State private var rating = "Okay"
    @State private var pack = ""
    @State private var note = ""

    var trimmedNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("How did it go?") {
                    Picker("It was", selection: $rating) {
                        Text("Easy").tag("Easy")
                        Text("Okay").tag("Okay")
                        Text("Struggled").tag("Struggled")
                    }
                    .pickerStyle(.segmented)
                }
                if !lesson.worksheets.isEmpty {
                    Section("The worksheet was") {
                        Picker("Worksheet", selection: $pack) {
                            Text("Too easy").tag("Too easy")
                            Text("Just right").tag("Just right")
                            Text("Too hard").tag("Too hard")
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section {
                    TextField("A line for the lesson note (optional)", text: $note, axis: .vertical)
                } footer: {
                    Text(trimmedNote.isEmpty ? "Without a note, this lesson waits in Needs a note. Notes are shared in the monthly report."
                                             : "Shared in the monthly report. For private notes, edit the lesson later.")
                }
                Section {
                    Button("Mark done, add feedback later") {
                        lesson.completedOn = Date()
                        dismiss()
                    }
                }
            }
            .font(.rounded(.body))
            .navigationTitle("\(lesson.student?.name ?? "Lesson")'s lesson")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    func save() {
        lesson.completedOn = Date()
        lesson.rating = rating
        if !pack.isEmpty { lesson.packDifficulty = pack }
        if !trimmedNote.isEmpty {
            lesson.note = trimmedNote
            lesson.markTaught()
        }
        dismiss()
    }
}

// A lesson that moved: pick the new day and time. It stays planned, worksheet and all.
struct MoveLessonSheet: View {
    @Bindable var lesson: Lesson
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("New date", selection: $date, displayedComponents: [.date, .hourAndMinute])
            }
            .font(.rounded(.body))
            .navigationTitle("Move lesson")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Move") {
                        lesson.date = date
                        dismiss()
                    }
                }
            }
            .onAppear { date = max(lesson.date, Date()) }
        }
        .presentationDetents([.medium])
    }
}
