import SwiftUI
import QuickLook

struct ReportView: View {
    let student: Student
    @State private var month = Date()
    @State private var previewURL: URL?
    @State private var showingDetails = false
    @State private var drafting = false
    @State private var draftFailed = false
    @State private var confirmingRedraft = false

    @AppStorage("tutorName") private var tutorName = ""
    @AppStorage("tutorEmail") private var tutorEmail = ""
    @AppStorage("tutorPhone") private var tutorPhone = ""

    var monthTitle: String {
        month.formatted(.dateTime.month(.wide).year())
    }
    
    var monthKey: String {
        month.formatted(.iso8601.year().month())
    }

    var overview: Binding<String> {
        Binding(
            get: { student.reportOverviews[monthKey] ?? "" },
            set: { student.reportOverviews[monthKey] = $0 }
        )
    }

    var lessons: [Lesson] {
        student.lessons
            .filter { lesson in
                lesson.shareWithParents && !lesson.isPlanned &&
                Calendar.current.isDate(lesson.date, equalTo: month, toGranularity: .month)
            }
            .sorted { $0.date < $1.date }
    }

    var lookingAhead: [String] {
        student.tracks.flatMap { track in
            track.topics
                .filter { $0.status != "Mastered" }
                .sorted { $0.order < $1.order }
                .prefix(2)
                .map { "\(track.name): \($0.title)" }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button {
                        changeMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Previous month")
                    Spacer()
                    Text(monthTitle)
                        .font(.rounded(.headline, .heavy))
                    Spacer()
                    Button {
                        changeMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Next month")
                }
                .padding(.horizontal, 8)
                .background(Theme.color(for: student), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                Text("Overview for parents")
                    .font(.rounded(.headline, .heavy))
                TextEditor(text: overview)
                    .font(.rounded(.body))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 140)
                    .padding(10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if drafting {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Writing a draft…").font(.rounded(.subheadline, .medium))
                    }
                } else if !lessons.isEmpty {
                    Button {
                        if overview.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Task { await draftOverview() }
                        } else {
                            confirmingRedraft = true
                        }
                    } label: {
                        Label("Draft from this month's notes", systemImage: "sparkles").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .confirmationDialog("Replace your overview with a new draft?", isPresented: $confirmingRedraft,
                                        titleVisibility: .visible) {
                        Button("Replace with a draft", role: .destructive) { Task { await draftOverview() } }
                    }
                }
                if draftFailed {
                    Text("Couldn't write a draft just now. Try again in a moment.")
                        .font(.rounded(.footnote, .medium))
                        .foregroundStyle(.red)
                }

                // The notes the PDF will show, so the tutor can see them here. Tap one to edit it.
                Text("Lesson notes in this report")
                    .font(.rounded(.headline, .heavy))
                    .padding(.top, 4)
                if lessons.isEmpty {
                    Text("No shared lesson notes this month. Notes you write when you tick a lesson done show up here.")
                        .font(.rounded(.footnote, .medium))
                        .foregroundStyle(Theme.secondaryText)
                } else {
                    VStack(spacing: 8) {
                        ForEach(lessons) { lesson in
                            NavigationLink {
                                EditLessonView(lesson: lesson)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(lesson.date.formatted(.dateTime.month(.abbreviated).day())) · \(lesson.topic)")
                                        .font(.rounded(.subheadline, .bold))
                                    Text(lesson.note.isEmpty ? "No note" : lesson.note)
                                        .font(.rounded(.subheadline))
                                        .foregroundStyle(Theme.secondaryText)
                                        .multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(14)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Tap a note to change it, or to keep it out of the report.")
                        .font(.rounded(.footnote, .medium))
                        .foregroundStyle(Theme.secondaryText)
                }

                if tutorName.isEmpty {
                    Button {
                        showingDetails = true
                    } label: {
                        Text("Add your name and contact details").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                Button {
                    previewURL = renderPDF()
                } label: {
                    Text("Preview and share PDF").frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(20)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.ink)
        .navigationTitle("Monthly report")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Your details", systemImage: "person.crop.circle") {
                showingDetails = true
            }
        }
        .sheet(isPresented: $showingDetails) {
            TutorDetailsView()
        }
        .quickLookPreview($previewURL)
    }

    // A short, warm overview from this month's shared notes, for the tutor to edit. The student's
    // name never leaves the device: Claude writes NAME and the app puts the first name back.
    func draftOverview() async {
        drafting = true
        draftFailed = false
        defer { drafting = false }
        let system = """
        You write the overview at the top of a private tutor's monthly report to a student's parents.
        3 to 4 short sentences, warm and specific, in plain words and Canadian spelling, written as the tutor ("we", "I").
        Say what the student worked on this month, one real strength or improvement the notes show, and what comes next.
        Use only what the notes say; never invent progress, scores or events. Frame any struggle as something we're working on.
        Call the student NAME. Reply with the overview text only.
        """
        let notes = lessons.map {
            "- \($0.date.formatted(.dateTime.month(.abbreviated).day())) · \($0.topic) · \($0.rating == "Easy" ? "went well" : $0.rating == "Struggled" ? "struggled" : "went okay") · \($0.note)"
        }.joined(separator: "\n")
        let prompt = """
        Month: \(monthTitle)
        Grade: \(student.grade)    Subjects: \(student.subjects)
        Lesson notes shared with parents:
        \(notes)
        Next on the roadmap: \(lookingAhead.isEmpty ? "not set" : lookingAhead.joined(separator: "; "))
        """
        do {
            let reply = try await ClaudeClient.ask(system: system,
                                                   prompt: WorksheetGenerator.scrub(prompt, name: student.name),
                                                   maxTokens: 500, timeout: 60, model: ClaudeClient.fastModel,
                                                   effort: "low", label: "report overview")
            let first = student.name.split(separator: " ").first.map(String.init) ?? student.name
            overview.wrappedValue = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "NAME", with: first)
        } catch {
            draftFailed = true
        }
    }

    func changeMonth(by amount: Int) {
        month = Calendar.current.date(byAdding: .month, value: amount, to: month) ?? month
    }

    func renderPDF() -> URL {
        let page = ReportPage(student: student, monthTitle: monthTitle, overview: overview.wrappedValue,
                              lessons: lessons, lookingAhead: lookingAhead,
                              tutorName: tutorName, tutorEmail: tutorEmail, tutorPhone: tutorPhone)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(student.name) \(monthTitle) report.pdf")

        let renderer = ImageRenderer(content: page)
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            pdf.beginPDFPage(nil)
            draw(pdf)
            pdf.endPDFPage()
            pdf.closePDF()
        }
        return url
    }
}
