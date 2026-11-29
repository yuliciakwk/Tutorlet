#if DEBUG
import SwiftUI
import SwiftData
import QuickLook

// Test tools while building the app, from the wrench on the home screen. Debug builds only:
// none of this is in an App Store or TestFlight build.
struct DeveloperToolsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Student.name) private var students: [Student]
    @State private var studentIndex = 0
    @State private var showingChecks = false
    @State private var previewURL: URL?
    @State private var message = ""

    var student: Student? { students.indices.contains(studentIndex) ? students[studentIndex] : nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button("Run engine checks") { showingChecks = true }
                } footer: {
                    Text("Decoding, math answers, layout rules. No Claude calls.")
                }

                Section {
                    if !students.isEmpty {
                        Picker("Student", selection: $studentIndex) {
                            ForEach(students.indices, id: \.self) { Text(students[$0].name).tag($0) }
                        }
                    }
                    Button("Re-lay out last pack (free)") {
                        guard let student else { return }
                        Task {
                            do { previewURL = try await EngineV2Debug.lastPackPDF(for: student) }
                            catch { message = error.localizedDescription }
                        }
                    }
                    .disabled(student == nil)
                    Menu("Sample pack in a style…") {
                        ForEach(PageStyle.skins, id: \.self) { skin in
                            Button(skin.capitalized) {
                                Task {
                                    do { previewURL = try await EngineV2Debug.samplePDF(skin: skin, level: student?.level ?? "Intermediate") }
                                    catch { message = error.localizedDescription }
                                }
                            }
                        }
                    }
                } header: {
                    Text("Pages")
                } footer: {
                    Text(message.isEmpty ? "Draws pages with the current code at this student's level. No Claude calls." : message)
                }

                Section("Test data") {
                    Button("Add a sample student") { addSample() }
                }
            }
            .font(.rounded(.body))
            .navigationTitle("Developer tools")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { dismiss() }
            }
            .sheet(isPresented: $showingChecks) { EngineCheckList() }
            .quickLookPreview($previewURL)
        }
    }

    func addSample() {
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
#endif
