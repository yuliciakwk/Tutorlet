import SwiftUI
import PDFKit

// Plan → tutor checks it → pages are written → preview → save to the lesson.
struct GenerateWorksheetView: View {
    let lesson: Lesson
    @Environment(\.dismiss) private var dismiss

    enum Stage { case planning, plan, writing, preview, failed }

    @State private var stage: Stage = .planning
    @State private var plan: PackPlan?
    @State private var changes = ""
    @State private var status = ""
    @State private var errorMessage = ""
    @State private var retry: (() async -> Void)?
    @State private var pack: GeneratedPack?
    @State private var pdf: Data?
    @State private var packV2: GeneratedPackV2?
    @State private var tutorPDF: Data?             // engine v2: the pages plus the answer key
    @State private var showingTutorCopy = false
    @State private var showingFix = false
    @State private var confirmingExit = false
    // The waiting game: while it's being played, a finished pack waits behind a banner.
    @State private var playing = false
    @State private var readyStage: Stage?
    // Every pack uses the new engine with Claude-designed pages (the old engine stays in the code).
    private let useEngineV2 = true
    private let useDesignedPages = true

    let styles = ["Classic", "Cozy", "Game"]

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .planning: waiting(status.isEmpty ? "Planning the lesson…" : status, hint: "Usually 10–20 seconds")
                case .plan: planCard
                case .writing:
                    WaitingRoom(status: status,
                                hint: "Usually 2–3 minutes: each part is designed for this student, all at the same time.",
                                studentName: lesson.student?.name ?? "Your",
                                readyToOpen: readyStage != nil,
                                failed: readyStage == .failed,
                                onOpen: openReady,
                                playing: $playing)
                case .preview: previewScreen
                case .failed: failedScreen
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Theme.background)
            .foregroundStyle(Theme.ink)
            .navigationTitle(lesson.topic)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasUnsavedWork { confirmingExit = true } else { dismiss() }
                    }
                }
            }
            .confirmationDialog(exitQuestion, isPresented: $confirmingExit, titleVisibility: .visible) {
                Button("Leave without saving", role: .destructive) { dismiss() }
                Button("Keep working", role: .cancel) {}
            } message: {
                Text(exitWarning)
            }
        }
        // A stray tap outside the sheet (or a swipe down) can't throw the work away.
        .interactiveDismissDisabled(hasUnsavedWork)
        .task {
            if plan == nil { await makePlan() }
        }
    }

    // MARK: - Leaving

    // Anything that would be lost: a plan, pages being written, or a pack not yet saved.
    var hasUnsavedWork: Bool {
        switch stage {
        case .plan, .writing, .preview: return true
        case .planning, .failed: return false
        }
    }

    var exitQuestion: String {
        stage == .writing ? "Stop making this pack?" : "Leave without saving?"
    }

    var exitWarning: String {
        switch stage {
        case .writing: return "The pages being written will be lost, and you'd need to start again."
        case .preview: return "This pack isn't saved to the lesson yet. Tap \"Save to lesson\" to keep it."
        default: return "The plan will be lost."
        }
    }

    // MARK: - Screens

    func waiting(_ message: String, hint: String) -> some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text(message).font(.rounded(.headline, .bold))
            Text(hint)
                .font(.rounded(.subheadline, .medium))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 120)
        .padding(.horizontal, 30)
    }

    var planCard: some View {
        ScrollView {
            if let plan, let student = lesson.student {
                VStack(alignment: .leading, spacing: 18) {
                    // Title and style
                    VStack(alignment: .leading, spacing: 10) {
                        Text("The plan").font(.rounded(.caption, .bold)).foregroundStyle(Theme.secondaryText)
                        Text(plan.title).font(.rounded(.title, .heavy))
                        if let subtitle = plan.subtitle {
                            Text(subtitle).font(.rounded(.subheadline, .medium)).foregroundStyle(Theme.secondaryText)
                        }
                        // One line to check focus and level before anything is written.
                        if let check = plan.check, !check.isEmpty {
                            Label(check, systemImage: "scope")
                                .font(.rounded(.subheadline, .bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Theme.card, in: Capsule())
                        }
                        Picker("Style", selection: Binding(
                            get: { student.worksheetStyle },
                            set: { newStyle in
                                student.worksheetStyle = newStyle
                                // Picking a style by hand is a tutor edit, so the brief keeps it.
                                if var brief = student.designBrief {
                                    brief.skin = newStyle.lowercased()
                                    brief.editedByTutor = true
                                    student.designBrief = brief
                                }
                                Task { await makePlan() }      // a new style needs a new plan
                            })) {
                            ForEach(styles, id: \.self) { Text($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(.top, 4)

                        if plan.defaultTheme == true {
                            Label("Using a general theme. Add interests in Edit profile for a tailored one.",
                                  systemImage: "sparkles")
                                .font(.rounded(.footnote, .medium))
                                .foregroundStyle(Theme.secondaryText)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    // Parts
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(plan.parts.enumerated()), id: \.offset) { index, part in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.rounded(.caption, .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 26, height: 26)
                                    .background(Theme.ink, in: Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text("\(plan.partLabel ?? "Part") \(index + 1) · \(part.title)")
                                            .font(.rounded(.body, .bold))
                                        Spacer()
                                        if let minutes = part.minutes {
                                            Text("\(minutes) min")
                                                .font(.rounded(.caption, .bold))
                                                .foregroundStyle(Theme.secondaryText)
                                        }
                                    }
                                    if let summary = part.summary {
                                        Text(summary)
                                            .font(.rounded(.subheadline, .medium))
                                            .foregroundStyle(Theme.secondaryText)
                                    }
                                }
                            }
                            .padding(.vertical, 12)
                            if index < plan.parts.count - 1 { Divider().padding(.leading, 38) }
                        }
                        if let certificate = plan.certificate, !certificate.isEmpty {
                            Divider().padding(.leading, 38)
                            Label("Certificate: \(certificate)", systemImage: "rosette")
                                .font(.rounded(.subheadline, .bold))
                                .padding(.vertical, 12)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    // Changes
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Ask for changes, like \"no timer\" or \"make part 3 about making change\"",
                                  text: $changes, axis: .vertical)
                            .font(.rounded(.body))
                            .padding(14)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                        if !changes.trimmingCharacters(in: .whitespaces).isEmpty {
                            Button {
                                Task { await makePlan(changing: plan) }
                            } label: {
                                Text("Update plan").frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }

                        Button {
                            Task { await writePages(plan) }
                        } label: {
                            Text("Looks good, write it").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(20)
            }
        }
    }

    var previewScreen: some View {
        VStack(spacing: 12) {
            if tutorPDF != nil {
                Picker("Copy", selection: $showingTutorCopy) {
                    Text("Student copy").tag(false)
                    Text("Tutor copy").tag(true)
                }
                .pickerStyle(.segmented)
            }
            if let shown = showingTutorCopy ? (tutorPDF ?? pdf) : pdf {
                PDFPreview(data: shown)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            HStack(spacing: 12) {
                Button {
                    stage = .plan
                } label: {
                    Text("Change plan").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())

                if let plan {
                    Button {
                        Task { await writePages(plan) }
                    } label: {
                        Text("Rewrite pages").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
            if packV2 != nil {
                Button {
                    showingFix = true
                } label: {
                    Label("Fix something", systemImage: "wand.and.stars").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            Button(action: save) {
                Text("Save to lesson").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(20)
        .sheet(isPresented: $showingFix) {
            if let packV2 {
                FixPackSheet(partTitles: packV2.parts.map(\.title),
                             studentName: lesson.student?.name ?? "this student",
                             planCheck: packV2.plan.check) { parts, note, remember in
                    Task { await fixPages(parts, note: note, remember: remember) }
                }
            }
        }
    }

    // Rewrites the chosen parts with the tutor's note, and can save the note for next time.
    func fixPages(_ parts: Set<Int>, note: String, remember: Bool) async {
        guard let student = lesson.student, let current = packV2 else { return }
        if remember {
            let line = "Worksheets: \(note)"
            student.notes = student.notes.isEmpty ? line : student.notes + "\n" + line
        }
        stage = .writing
        status = "Rewriting…"
        do {
            let result = try await WorksheetGeneratorV2.fix(pack: current, parts: parts, note: note,
                                                            student: student, lesson: lesson) { message in
                status = message
            }
            packV2 = result.pack
            pdf = result.pdf
            tutorPDF = result.tutorPDF
            finish(.preview)
        } catch {
            fail(error) { await fixPages(parts, note: note, remember: false) }
        }
    }

    var failedScreen: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle").font(.largeTitle)
            Text("That didn't work").font(.rounded(.title3, .bold))
            Text(errorMessage)
                .font(.rounded(.subheadline, .medium))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
            Button {
                Task { await retry?() }
            } label: {
                Text("Try again").padding(.horizontal, 20)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.top, 100)
        .padding(.horizontal, 30)
    }

    // MARK: - Actions

    func makePlan(changing previous: PackPlan? = nil) async {
        guard let student = lesson.student else { return }
        stage = .planning
        status = ""
        do {
            plan = try await WorksheetGenerator.plan(student: student, lesson: lesson,
                                                     previous: previous, changes: changes) { message in
                status = message
            }
            changes = ""
            stage = .plan
        } catch {
            fail(error) { await makePlan(changing: previous) }
        }
    }

    func writePages(_ plan: PackPlan) async {
        guard let student = lesson.student else { return }
        stage = .writing
        status = "Writing the pages…"
        do {
            if useEngineV2 {
                let result = try await WorksheetGeneratorV2.write(plan: plan, student: student, lesson: lesson) { message in
                    status = message
                }
                pack = nil
                packV2 = result.pack
                pdf = result.pdf
                tutorPDF = result.tutorPDF
                showingTutorCopy = false
            } else {
                let result = try await WorksheetGenerator.write(plan: plan, student: student, lesson: lesson) { message in
                    status = message
                }
                packV2 = nil
                tutorPDF = nil
                pack = result.pack
                pdf = result.pdf
            }
            finish(.preview)
        } catch {
            fail(error) { await writePages(plan) }
        }
    }

    func fail(_ error: Error, retry action: @escaping () async -> Void) {
        errorMessage = error.localizedDescription
        retry = action
        finish(.failed)
    }

    // Moves on from the waiting screen, unless the tutor is playing: then the result waits
    // behind a banner until they tap it.
    func finish(_ next: Stage) {
        if next == .preview {
            let name = lesson.student?.name.split(separator: " ").first.map(String.init) ?? "Your student"
            LessonReminders.packReady(for: name)      // only shows when the tutor is in another app
        }
        if stage == .writing && playing {
            readyStage = next
        } else {
            stage = next
        }
    }

    func openReady() {
        guard let next = readyStage else { return }
        readyStage = nil
        playing = false
        stage = next
    }

    func save() {
        guard let student = lesson.student, let pdf, let plan = pack?.plan ?? packV2?.plan else { return }
        let worksheet = Worksheet(title: plan.title, fileData: pdf)
        if let pack {
            worksheet.content = try? JSONEncoder().encode(pack)
        } else if let packV2 {
            worksheet.content = try? JSONEncoder().encode(packV2)   // tagged "engine": 2
            worksheet.tutorFileData = tutorPDF
        }
        student.worksheets.append(worksheet)
        worksheet.lesson = lesson
        // The interests take turns: the next pack moves on to another one.
        if var brief = student.designBrief, let theme = brief.packTheme(interests: student.interests),
           brief.intoRightNow == nil {
            brief.remember(theme: theme)
            student.designBrief = brief
        }
        dismiss()
    }
}

// Shows a PDF inside SwiftUI using Apple's PDFKit viewer.
struct PDFPreview: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        view.document = PDFDocument(data: data)
    }
}
