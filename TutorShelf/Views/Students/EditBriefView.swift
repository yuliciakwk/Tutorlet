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
            } header: {
                Text("Look and feel")
            } footer: {
                Text("Plain and Classic both print in the Classic style for now. Colour tone changes Cozy and Game pages.")
            }

            themeSection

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

    // MARK: Theme

    var typedTheme: String { themeText.trimmingCharacters(in: .whitespaces) }
    var paused: Bool { !typedTheme.isEmpty }
    var interests: [String] { DesignBrief.interestList(student.interests) }

    func isRotating(_ interest: String) -> Bool {
        brief.noTheme != true && !(brief.skippedThemes ?? []).contains(interest.lowercased())
    }

    func toggle(_ interest: String) {
        var skipped = brief.skippedThemes ?? []
        if brief.noTheme == true {
            // Coming back from "No theme": start with just this one.
            brief.noTheme = nil
            skipped = interests.map { $0.lowercased() }.filter { $0 != interest.lowercased() }
        } else if let index = skipped.firstIndex(of: interest.lowercased()) {
            skipped.remove(at: index)
        } else {
            skipped.append(interest.lowercased())
        }
        brief.skippedThemes = skipped.isEmpty ? nil : skipped
    }

    // The caption under the chips: what the next pack will use.
    var rotationNote: String {
        if brief.playfulness <= 2 { return "Playfulness 1–2 keeps packs plain, with no theme." }
        if brief.noTheme == true { return "Packs have no theme." }
        var preview = brief
        preview.theme = nil
        guard let next = preview.packTheme(interests: student.interests) else {
            return "Tap the interests to use as themes."
        }
        return "Each pack uses one, a different one from last time. Next pack: \(next)."
    }

    var themeSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("Take turns with")
                    .font(.rounded(.subheadline, .bold))
                if interests.isEmpty {
                    Text("Add interests to the student's profile and they'll show up here.")
                        .font(.rounded(.footnote))
                        .foregroundStyle(.secondary)
                } else {
                    FlowLayout(spacing: 8) {
                        ForEach(interests, id: \.self) { interest in
                            ThemeChip(title: interest, isOn: isRotating(interest)) { toggle(interest) }
                        }
                        ThemeChip(title: "No theme", isOn: brief.noTheme == true) {
                            brief.noTheme = brief.noTheme == true ? nil : true
                        }
                    }
                    .opacity(paused ? 0.4 : 1)
                    .disabled(paused)
                    Text(paused ? "Paused while \"Into right now\" is set." : rotationNote)
                        .font(.rounded(.footnote))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 6)

            VStack(alignment: .leading, spacing: 8) {
                Text("Or, what are they into right now?")
                    .font(.rounded(.subheadline, .bold))
                TextField("e.g. Pokémon, the World Cup", text: $themeText)
                if paused {
                    Text("Every pack uses \"\(typedTheme)\" until you clear this. The interests above are paused.")
                        .font(.rounded(.footnote, .semibold))
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.studentColors["peach"] ?? Theme.background,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text("Theme")
        } footer: {
            Text("One theme per pack. Typing what they're into right now overrides the interests until you clear it.")
        }
    }

    func save() {
        student.favoriteColors = favoriteColors
        brief.theme = typedTheme.isEmpty ? nil : typedTheme
        if let original, original == brief { return }      // nothing changed (or only colours)
        // Only the theme changed: save it, and the rest of the style can still update itself.
        var look = brief
        look.theme = original?.theme
        look.skippedThemes = original?.skippedThemes
        look.noTheme = original?.noTheme
        if let original, original == look {
            student.designBrief = brief.cleaned()
            return
        }
        brief.editedByTutor = true
        let cleaned = brief.cleaned()
        student.designBrief = cleaned
        student.worksheetStyle = DesignBriefMaker.style(for: cleaned)
    }
}

// One interest in the theme rotation: dark when it's in, light when it's left out.
private struct ThemeChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if isOn { Image(systemName: "checkmark").font(.caption.bold()) }
                Text(title)
            }
            .font(.rounded(.subheadline, .medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isOn ? Color.white : Theme.ink)
            .background(isOn ? Theme.ink : Theme.background, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
