import SwiftUI

// After a pack is written: pick the parts that need changing and say what's wrong.
// Only those parts are rewritten (all at the same time), then the pack is laid out again.
struct FixPackSheet: View {
    let partTitles: [String]
    let studentName: String
    var planCheck: String? = nil          // "Grammar 60% · Reading 40% · Grade 3": its skills become chips
    let onFix: (_ parts: Set<Int>, _ note: String, _ remember: Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var chosen: Set<Int> = []
    @State private var quick = ""
    @State private var note = ""
    @State private var remember = true

    // Changes that make sense for any pack.
    static let universalFixes = ["Harder", "Easier", "Shorter questions", "More pictures", "Less writing"]

    // The pack's own skills, from the plan's check line: "Grammar 60% · Reading 40%" → More grammar, More reading.
    static func skillFixes(from check: String?) -> [String] {
        guard let check else { return [] }
        return check.split(separator: "·")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.contains("%") }
            .map { $0.replacingOccurrences(of: #"\s*\d+\s*%"#, with: "", options: .regularExpression)
                     .trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { "More " + $0.lowercased() }
    }

    var quickFixes: [String] { Self.universalFixes + Self.skillFixes(from: planCheck) }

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
                    ChipPicker(options: quickFixes, text: $quick)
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
                 studentName: "Bosco", planCheck: "Grammar 60% · Reading 40% · Grade 3, one step harder") { _, _, _ in }
}
