import SwiftUI

// Lets the tutor change the worksheet style by hand. Saving marks it as the tutor's,
// so new feedback won't overwrite it automatically.
struct EditBriefView: View {
    let student: Student
    @Environment(\.dismiss) private var dismiss
    @State private var brief: DesignBrief
    @State private var themeText: String
    @State private var favoriteColors: String
    private let original: DesignBrief?

    init(student: Student) {
        self.student = student
        original = student.designBrief
        _favoriteColors = State(initialValue: student.favoriteColors)
        let start = student.designBrief ?? DesignBrief(playfulness: 3, skin: "classic", theme: nil,
                                                       reward: "none", visuals: "balanced",
                                                       tone: "", rationale: "")
        _brief = State(initialValue: start)
        _themeText = State(initialValue: start.theme ?? "")
    }

    var body: some View {
        Form {
            Section {
                Stepper(value: $brief.playfulness, in: 1...5) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Playfulness")
                        Text("\(brief.playfulness)/5 · \(BriefWords.playfulness(brief.playfulness))")
                            .font(.rounded(.footnote))
                            .foregroundStyle(.secondary)
                    }
                }
                Picker("Look", selection: $brief.skin) {
                    ForEach(DesignBrief.skins, id: \.self) { skin in
                        Text(BriefWords.firstCapital(skin)).tag(skin)
                    }
                }
                Picker("Colour tone", selection: Binding(
                    get: { brief.colorTone ?? "automatic" },
                    set: { brief.colorTone = $0 == "automatic" ? nil : $0 })) {
                    Text("Automatic (\(BriefWords.firstCapital(DesignBrief.defaultTone(skin: brief.skin, level: student.level))))")
                        .tag("automatic")
                    ForEach(DesignBrief.toneOptions, id: \.self) { tone in
                        Text(BriefWords.firstCapital(tone)).tag(tone)
                    }
                }
                Picker("Rating icons", selection: Binding(
                    get: { brief.iconStyle },
                    set: { brief.icons = $0 })) {
                    ForEach(DesignBrief.iconOptions, id: \.self) { icons in
                        Text(BriefWords.icons(icons)).tag(icons)
                    }
                }
                TextField("Theme (leave empty for none)", text: $themeText)
            } header: {
                Text("Look and feel")
            } footer: {
                Text("Plain and Classic both print in the Classic style for now. Colour tone changes Cozy and Game pages.")
            }

            Section {
                ChipPicker(options: ProfileOptions.colors, text: $favoriteColors, limit: 4)
                    .padding(.vertical, 6)
            } header: {
                Text("Favourite colours")
            } footer: {
                Text("Up to 4. One colour comes in shades, two are mixed together, three or four give each part its own colour. Leave empty for the look's own colours.")
            }

            Section("Pages") {
                // One row, like the other choices; the menu lets you tick any combination
                // and stays open while you do.
                LabeledContent("Ending") {
                    Menu {
                        ForEach(DesignBrief.endingOptions, id: \.self) { ending in
                            Toggle(BriefWords.ending(ending), isOn: Binding(
                                get: { brief.endings.contains(ending) },
                                set: { brief.setEnding(ending, on: $0) }
                            ))
                        }
                    } label: {
                        Text(BriefWords.endingsSummary(brief.endings))
                    }
                    .menuActionDismissBehavior(.disabled)
                }
                Picker("Text and pictures", selection: $brief.visuals) {
                    ForEach(DesignBrief.visualOptions, id: \.self) { option in
                        Text(BriefWords.firstCapital(option)).tag(option)
                    }
                }
                TextField("Tone, e.g. calm and encouraging", text: $brief.tone)
            }

            Section("Why it fits") {
                TextField("Why this fits the student", text: $brief.rationale, axis: .vertical)
            }
        }
        .font(.rounded(.body))
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Worksheet style")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    save()
                    dismiss()
                }
            }
        }
    }

    func save() {
        student.favoriteColors = favoriteColors
        // Only colours changed: keep the style as it was (it can still update itself).
        let theme = themeText.trimmingCharacters(in: .whitespaces)
        var check = brief
        check.theme = theme.isEmpty ? nil : theme
        if let original, let a = try? JSONEncoder().encode(original), let b = try? JSONEncoder().encode(check),
           a == b { return }
        brief.theme = theme.isEmpty ? nil : theme
        brief.editedByTutor = true
        let cleaned = brief.cleaned()
        student.designBrief = cleaned
        student.worksheetStyle = DesignBriefMaker.style(for: cleaned)
    }
}
