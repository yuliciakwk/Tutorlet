import SwiftUI
import SwiftData
import QuickLook
import UniformTypeIdentifiers

// Lessons tab: the next lesson, the ones planned after it, and past lessons.
struct LessonsTab: View {
    let student: Student
    @State private var showingPlanLesson = false
    @State private var showingAddLesson = false
    @State private var showingImporter = false
    @State private var previewURL: URL?
    @State private var generatingFor: Lesson?

    // From today on. Planned lessons from before today wait under "past lessons to confirm".
    var plannedLessons: [Lesson] {
        let today = Calendar.current.startOfDay(for: Date())
        return student.lessons
            .filter { $0.isUpcoming && $0.date >= today }
            .sorted { $0.date < $1.date }
    }

    var nextLesson: Lesson? { plannedLessons.first }

    // Planned lessons after the next one, so worksheets can be made ahead.
    var laterLessons: [Lesson] { Array(plannedLessons.dropFirst()) }

    var pastLessons: [Lesson] {
        student.lessons
            .filter(\.isTaught)
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            nextLessonCard
            if !laterLessons.isEmpty {
                upcomingSection
            }
            pastLessonsSection
        }
        .sheet(isPresented: $showingPlanLesson) {
            PlanLessonView(student: student)
        }
        .sheet(isPresented: $showingAddLesson) {
            AddLessonView(student: student)
        }
        .sheet(item: $generatingFor) { lesson in
            GenerateWorksheetView(lesson: lesson)
        }
        .fileImporter(isPresented: $showingImporter,
                      allowedContentTypes: [.pdf, .image]) { result in
            if case .success(let url) = result, let worksheet = Worksheet.load(from: url) {
                student.worksheets.append(worksheet)
                worksheet.lesson = nextLesson
            }
        }
        .quickLookPreview($previewURL)
    }

    var nextLessonCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let lesson = nextLesson {
                HStack {
                    Text("Next lesson")
                    Spacer()
                    Text(lesson.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute()))
                }
                .font(.rounded(.caption, .bold))
                .foregroundStyle(Theme.secondaryText)

                Text(lesson.topic)
                    .font(.rounded(.title2, .heavy))

                if let worksheet = lesson.worksheets.first {
                    Button {
                        previewURL = worksheet.temporaryURL()
                    } label: {
                        Text(student.format == "Online" ? "Open slides" : "Open worksheet")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    HStack(spacing: 10) {
                        if worksheet.tutorFileData != nil {
                            Button {
                                previewURL = worksheet.temporaryURL(tutorCopy: true)
                            } label: {
                                Label("Answer key", systemImage: "key").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                        // In-person lessons need paper: the reminders ask until it's marked printed.
                        if student.format != "Online" {
                            Button {
                                worksheet.printedOn = worksheet.printedOn == nil ? Date() : nil
                            } label: {
                                Label(worksheet.printedOn == nil ? "Mark printed" : "Printed",
                                      systemImage: worksheet.printedOn == nil ? "printer" : "checkmark.circle.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                    }

                    NavigationLink {
                        EditLessonView(lesson: lesson)
                    } label: {
                        Text("Edit lesson").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                } else {
                    Button {
                        generatingFor = lesson
                    } label: {
                        Label("Generate worksheet", systemImage: "sparkles").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    // Side by side, like the design.
                    HStack(spacing: 10) {
                        Button {
                            showingImporter = true
                        } label: {
                            Text("Attach my own").frame(maxWidth: .infinity)
                        }
                        NavigationLink {
                            EditLessonView(lesson: lesson)
                        } label: {
                            Text("Edit lesson").frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            } else {
                Text("No lesson planned")
                    .font(.rounded(.title3, .bold))
                Button {
                    showingPlanLesson = true
                } label: {
                    Text("Plan next lesson").frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    var upcomingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Coming up")
                .font(.rounded(.headline, .heavy))

            VStack(spacing: 0) {
                ForEach(laterLessons) { lesson in
                    HStack(spacing: 12) {
                        dateLabel(lesson.date)

                        NavigationLink {
                            EditLessonView(lesson: lesson)
                        } label: {
                            Text(lesson.topic)
                                .font(.rounded(.body, .bold))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }

                        if let worksheet = lesson.worksheets.first {
                            Button {
                                previewURL = worksheet.temporaryURL()
                            } label: {
                                Label("Ready", systemImage: "checkmark.circle.fill")
                            }
                            .foregroundStyle(Theme.secondaryText)
                        } else {
                            Button {
                                generatingFor = lesson
                            } label: {
                                Label("Generate", systemImage: "sparkles")
                            }
                        }
                    }
                    .font(.rounded(.subheadline, .bold))
                    .buttonStyle(.plain)
                    .padding(.vertical, 14)

                    if lesson.id != laterLessons.last?.id {
                        Divider()
                    }
                }
            }
            .padding(.horizontal, 18)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    var pastLessonsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Past lessons")
                    .font(.rounded(.headline, .heavy))
                Spacer()
                Button("Add a past lesson") {
                    showingAddLesson = true
                }
                .font(.rounded(.subheadline, .bold))
                .frame(minHeight: 44)
                .buttonStyle(.plain)
            }

            if pastLessons.isEmpty {
                Text("Notes you write after lessons will appear here.")
                    .font(.rounded(.subheadline, .medium))
                    .foregroundStyle(Theme.secondaryText)
            } else {
                VStack(spacing: 0) {
                    ForEach(pastLessons) { lesson in
                        NavigationLink {
                            EditLessonView(lesson: lesson)
                        } label: {
                            pastRow(lesson)
                        }
                        .buttonStyle(.plain)

                        if lesson.id != pastLessons.last?.id {
                            Divider()
                        }
                    }
                }
                .padding(.horizontal, 18)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
        }
    }

    func pastRow(_ lesson: Lesson) -> some View {
        HStack(spacing: 12) {
            dateLabel(lesson.date)
            Text(lesson.topic)
                .font(.rounded(.body, .bold))
            if !lesson.shareWithParents {
                Image(systemName: "lock")
                    .font(.caption)
                    .accessibilityLabel("Private note")
            }
            Spacer()
            if !lesson.worksheets.isEmpty {
                Label("\(lesson.worksheets.count)", systemImage: "paperclip")
                    .font(.caption)
            }
            Text(lesson.ratingLabel)
                .font(.rounded(.caption, .medium))
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    func dateLabel(_ date: Date) -> some View {
        Text(date.formatted(.dateTime.month(.abbreviated).day()))
            .font(.rounded(.caption, .bold))
            .foregroundStyle(Theme.secondaryText)
            .frame(width: 52, alignment: .leading)
    }
}

#Preview {
    let container = PreviewData.container()
    NavigationStack {
        ScrollView {
            LessonsTab(student: PreviewData.jackson(in: container.mainContext))
                .padding(20)
        }
        .background(Theme.background)
    }
    .modelContainer(container)
}
