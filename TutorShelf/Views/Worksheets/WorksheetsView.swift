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
