import SwiftUI
import QuickLook
import UniformTypeIdentifiers

// The full-screen version, kept for anywhere that pushes it on its own.
struct WorksheetsView: View {
    let student: Student

    var body: some View {
        ScrollView {
            WorksheetList(student: student)
                .padding(20)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.ink)
        .navigationTitle("Worksheets")
    }
}

// The list itself, with no scroll view or title, so the student page can show it in a tab.
struct WorksheetList: View {
    let student: Student
    @State private var showingImporter = false
    @State private var previewURL: URL?

    var body: some View {
        VStack(spacing: 12) {
            ForEach(student.worksheets.sorted { $0.addedOn > $1.addedOn }) { worksheet in
                Button {
                    previewURL = worksheet.temporaryURL()
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "doc").font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(worksheet.title)
                                .font(.rounded(.body, .bold))
                                .lineLimit(1)
                            Text(worksheet.lesson?.topic ?? "Not used in a lesson yet")
                                .font(.rounded(.caption, .medium))
                                .foregroundStyle(Theme.secondaryText)
                        }
                        Spacer()
                    }
                    .card()
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if worksheet.tutorFileData != nil {
                        Button {
                            previewURL = worksheet.temporaryURL(tutorCopy: true)
                        } label: {
                            Label("Open tutor copy (answer key)", systemImage: "key")
                        }
                    }
                }
            }

            Button {
                showingImporter = true
            } label: {
                Text("Add worksheet").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle())

            #if DEBUG
            // Test tools while building the app. Debug builds only, folded away; never in the App Store.
            DisclosureGroup("Developer tools") {
            VStack(spacing: 10) {
            Button {
                previewURL = WorksheetPDF.make(pack: .sample, style: student.worksheetStyle, grade: student.grade)
            } label: {
                Text("Preview old sample worksheet").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            // Engine v2 check: lays out and draws the sample in the chosen skin, at this student's
            // level, then shows the PDF. No Claude calls.
            Menu {
                ForEach(PageStyle.skins, id: \.self) { skin in
                    Button(skin.capitalized) {
                        Task {
                            do {
                                previewURL = try await EngineV2Debug.samplePDF(skin: skin, level: student.level)
                            } catch {
                                print("❌ v2 sample: \(error.localizedDescription)")
                            }
                        }
                    }
                }
            } label: {
                Text("Engine v2 sample PDF…").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            // The M1 and M6 checks (decoding, math answers, word-problem flags), printed in the
            // Xcode console. The same checks as the preview in PackContentSample.swift.
            Button {
                let checks = EngineV2Check.run()
                for check in checks {
                    let mark = check.passed ? "✅" : "❌"
                    let detail = check.detail.isEmpty ? "" : " — " + check.detail
                    print(mark + " " + check.name + detail)
                }
                let failed = checks.filter { !$0.passed }.count
                if failed == 0 {
                    print("✅ All \(checks.count) engine checks pass")
                } else {
                    print("❌ \(failed) of \(checks.count) engine checks failed")
                }
            } label: {
                Text("Run engine v2 checks").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            // Lays out the last v2 pack again with the current code. No Claude calls, so it's free.
            Button {
                Task {
                    do {
                        previewURL = try await EngineV2Debug.lastPackPDF(for: student)
                    } catch {
                        print("❌ v2 last pack: \(error.localizedDescription)")
                    }
                }
            } label: {
                Text("Re-lay out last v2 pack (free)").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            }
            .padding(.top, 8)
            }
            .font(.rounded(.footnote, .bold))
            .foregroundStyle(Theme.secondaryText)
            #endif
        }
        .fileImporter(isPresented: $showingImporter,
                      allowedContentTypes: [.pdf, .image]) { result in
            if case .success(let url) = result, let worksheet = Worksheet.load(from: url) {
                student.worksheets.append(worksheet)
            }
        }
        .quickLookPreview($previewURL)
    }
}
