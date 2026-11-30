import SwiftUI
import SwiftData

// Today's lesson on a student's card: tap the circle, give quick feedback, and the row ticks
// and slides away. Long press for Moved or Cancelled.
struct TodayLessonRow: View {
    let lesson: Lesson
    @State private var showingDone = false
    @State private var moving = false
    @State private var cancelling = false
    @State private var ticked = false
    @State private var pending: LessonFeedback?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                if !ticked { showingDone = true }
            } label: {
                Image(systemName: ticked ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(ticked ? Theme.ink : Theme.secondaryText)
                    .contentTransition(.symbolEffect(.replace))
                    .scaleEffect(ticked ? 1.15 : 1)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Mark lesson done")
            VStack(alignment: .leading, spacing: 2) {
                Text(Calendar.current.isDateInToday(lesson.date)
                     ? "Today · \(lesson.date.formatted(date: .omitted, time: .shortened))"
                     : lesson.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) + " · not ticked yet")
                    .font(.rounded(.caption, .bold))
                    .foregroundStyle(Theme.secondaryText)
                    .textCase(.uppercase)
                Text(lesson.topic)
                    .font(.rounded(.subheadline, .bold))
                    .strikethrough(ticked)
                    .foregroundStyle(ticked ? Theme.secondaryText : Theme.ink)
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
            Button("Moved to another day", systemImage: "calendar") { moving = true }
            Button("Cancelled", systemImage: "xmark.circle", role: .destructive) { cancelling = true }
        }
        .sheet(isPresented: $showingDone, onDismiss: finish) {
            LessonDoneSheet(lesson: lesson) { pending = $0 }
        }
        .sheet(isPresented: $moving) { MoveLessonSheet(lesson: lesson) }
        .cancelAlert(for: lesson, isPresented: $cancelling)
    }

    // After Save: the circle fills, then the row slides off to the right as the lesson is ticked.
    func finish() {
        guard let feedback = pending else { return }
        pending = nil
        withAnimation(.spring(duration: 0.3, bounce: 0.4)) { ticked = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(.easeIn(duration: 0.35)) { feedback.apply(to: lesson) }
        }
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
// What the tutor picked in the Done sheet.
struct LessonFeedback {
    var rating = ""
    var pack = ""
    var note = ""
    var share = true        // the note goes in the parent report

    // Ticks the lesson done. With a note it's finished; without one it waits in Needs a note.
    func apply(to lesson: Lesson) {
        lesson.completedOn = Date()
        if !rating.isEmpty { lesson.rating = rating }
        if !pack.isEmpty { lesson.packDifficulty = pack }
        if !note.isEmpty {
            lesson.note = note
            lesson.shareWithParents = share
            lesson.markTaught()
        }
    }
}

struct LessonDoneSheet: View {
    @Bindable var lesson: Lesson
    // When set, the feedback is handed back instead of saved here (the card's row animates first).
    var onSave: ((LessonFeedback) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var rating = ""
    @State private var pack = ""
    @State private var note = ""
    @State private var share = true

    var trimmedNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("How did it go?") {
                    Picker("It was", selection: $rating) {
                        Text("Good").tag("Easy")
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
                    if !trimmedNote.isEmpty {
                        Toggle("Share with parents", isOn: $share)
                    }
                } footer: {
                    Text(trimmedNote.isEmpty ? "Everything here is optional. Without a note, this lesson waits in Needs a note."
                         : share ? "This note goes in the monthly parent report."
                         : "Private: this note stays out of parent reports.")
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
    }

    func save() {
        let feedback = LessonFeedback(rating: rating, pack: pack, note: trimmedNote, share: share)
        if let onSave { onSave(feedback) } else { feedback.apply(to: lesson) }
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
    }
}
