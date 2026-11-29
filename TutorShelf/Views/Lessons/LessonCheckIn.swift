import SwiftUI
import SwiftData

// The home screen's check-in: today's lessons with a big Done button, and past lessons
// nobody ticked, tucked into one grey line ("2 past lessons to confirm").
// Done asks for quick feedback; with a note the lesson is finished, without one it waits
// in Needs a note.
struct LessonCheckInCard: View {
    let today: [Lesson]
    let toConfirm: [Lesson]
    @Environment(\.modelContext) private var context
    @State private var doneLesson: Lesson?
    @State private var movingLesson: Lesson?
    @State private var cancelling: Lesson?
    @State private var showingPast = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !today.isEmpty {
                Text("Today")
                    .font(.rounded(.headline, .heavy))
                ForEach(today) { lesson in
                    row(lesson, showsDate: false)
                }
            }
            if !toConfirm.isEmpty {
                if !today.isEmpty { Divider().padding(.vertical, 4) }
                DisclosureGroup(isExpanded: $showingPast) {
                    ForEach(toConfirm) { lesson in
                        row(lesson, showsDate: true)
                    }
                } label: {
                    Label(toConfirm.count == 1 ? "1 past lesson to confirm" : "\(toConfirm.count) past lessons to confirm",
                          systemImage: "clock.arrow.circlepath")
                        .font(.rounded(.subheadline, .bold))
                        .foregroundStyle(Theme.secondaryText)
                }
                .tint(Theme.secondaryText)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .sheet(item: $doneLesson) { lesson in
            LessonDoneSheet(lesson: lesson)
        }
        .sheet(item: $movingLesson) { lesson in
            MoveLessonSheet(lesson: lesson)
        }
        .alert("Cancel this lesson?", isPresented: Binding(get: { cancelling != nil }, set: { if !$0 { cancelling = nil } })) {
            Button("Cancel lesson", role: .destructive) {
                if let lesson = cancelling { context.delete(lesson) }
                cancelling = nil
            }
            Button("Keep it", role: .cancel) { cancelling = nil }
        } message: {
            Text("The lesson is removed. Its worksheet stays in the library.")
        }
    }

    func row(_ lesson: Lesson, showsDate: Bool) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lesson.student?.name ?? "Student")
                    .font(.rounded(.body, .bold))
                Text(lesson.topic)
                    .font(.rounded(.subheadline, .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
            }
            Spacer()
            Text(showsDate ? lesson.date.formatted(.dateTime.month(.abbreviated).day())
                           : lesson.date.formatted(date: .omitted, time: .shortened))
                .font(.rounded(.caption, .bold))
                .foregroundStyle(Theme.secondaryText)
            Menu {
                Button("Moved to another day", systemImage: "calendar") { movingLesson = lesson }
                Button("Cancelled", systemImage: "xmark.circle", role: .destructive) { cancelling = lesson }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("More options for \(lesson.student?.name ?? "this") lesson")
            Button {
                doneLesson = lesson
            } label: {
                Label("Done", systemImage: "checkmark")
                    .font(.rounded(.subheadline, .bold))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .foregroundStyle(.white)
                    .background(Theme.ink, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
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
