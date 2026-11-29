import SwiftUI

// After a pack is written: pick the parts that need changing and say what's wrong.
// Only those parts are rewritten (all at the same time), then the pack is laid out again.
struct FixPackSheet: View {
    let partTitles: [String]
    let studentName: String
    let onFix: (_ parts: Set<Int>, _ note: String, _ remember: Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var chosen: Set<Int> = []
    @State private var quick = ""
    @State private var note = ""
    @State private var remember = true

    static let quickFixes = ["Harder", "Easier", "More grammar", "More phonics", "More reading", "More writing",
                             "More pictures", "Less writing", "Shorter questions"]

    var request: String {
        [quick, note.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: ". ")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(partTitles.indices, id: \.self) { index in
                        Toggle(isOn: Binding(
                            get: { chosen.contains(index) },
                            set: { on in
                                if on { chosen.insert(index) } else { chosen.remove(index) }
                            }
                        )) {
                            Text("\(index + 1). \(partTitles[index])")
                        }
                    }
                } header: {
                    Text("Which parts?")
                } footer: {
                    Text("Only these are rewritten, so it's quicker than redoing the whole pack.")
                }

                Section("What should change?") {
                    ChipPicker(options: Self.quickFixes, text: $quick)
                        .padding(.vertical, 6)
                    TextField("Anything else, like \"focus on past tense verbs\"", text: $note, axis: .vertical)
                }

                Section {
                    Toggle("Remember this for \(studentName)'s next packs", isOn: $remember)
                } footer: {
                    Text("Adds it to the profile notes, which every pack reads.")
                }
            }
            .navigationTitle("Fix this pack")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Rewrite") {
                        onFix(chosen, request, remember)
                        dismiss()
                    }
                    .disabled(chosen.isEmpty || request.isEmpty)
                }
            }
            .onAppear {
                if chosen.isEmpty { chosen = Set(partTitles.indices) }
            }
        }
    }
}

#Preview {
    FixPackSheet(partTitles: ["Stomp-Up Warm-Up", "Nest Habit Camp", "Raptor Solo Read", "Dino Bingo", "BOSS: T-Rex Test"],
                 studentName: "Bosco") { _, _, _ in }
}
