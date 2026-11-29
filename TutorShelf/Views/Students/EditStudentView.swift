import SwiftUI

struct EditStudentView: View {
    @Bindable var student: Student

    var body: some View {
        Form {
            Section("Basics") {
                TextField("Name", text: $student.name)
                TextField("Grade", text: $student.grade)
                TextField("Subjects", text: $student.subjects)
            }

            Section("Card colour") {
                HStack(spacing: 14) {
                    ForEach(Theme.colorOrder, id: \.self) { name in
                        Button {
                            student.colorName = name
                        } label: {
                            Circle()
                                .fill(Theme.studentColors[name] ?? Theme.card)
                                .frame(width: 44, height: 44)
                                .overlay(
                                    Circle().stroke(Theme.ink,
                                                    lineWidth: Theme.colorName(for: student) == name ? 3 : 0)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(name.capitalized)
                    }
                }
                .padding(.vertical, 6)
            }

            Section("Lessons") {
                Picker("Format", selection: $student.format) {
                    Text("In person").tag("In person")
                    Text("Online").tag("Online")
                }
                .pickerStyle(.segmented)

                Stepper("Length: \(student.lessonMinutes) min",
                        value: $student.lessonMinutes, in: 30...120, step: 15)
                Picker("Regular day", selection: $student.lessonWeekday) {
                    Text("None").tag(0)
                    ForEach(1...7, id: \.self) { day in
                        Text(Calendar.current.weekdaySymbols[day - 1]).tag(day)
                    }
                }
                if student.lessonWeekday > 0 {
                    DatePicker("Time", selection: $student.lessonTime, displayedComponents: .hourAndMinute)
                }
            }
            
            Section("Worksheets") {
                Picker("Level", selection: $student.level) {
                    Text("Primary (K–3)").tag("Primary")
                    Text("Intermediate (4–7)").tag("Intermediate")
                    Text("Secondary (8–12)").tag("Secondary")
                }
                Picker("Challenge", selection: $student.challenge) {
                    Text("Building up").tag("Building up")
                    Text("On level").tag("On level")
                    Text("Stretch").tag("Stretch")
                }
                Picker("Style", selection: $student.worksheetStyle) {
                    Text("Classic").tag("Classic")
                    Text("Cozy").tag("Cozy")
                    Text("Game").tag("Game")
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Main focus").font(.rounded(.subheadline, .bold))
                    ChipPicker(options: ProfileOptions.focusSkills, text: $student.mainFocus)
                    TextField("Or type it, like \"past tense verbs\"", text: $student.mainFocus, axis: .vertical)
                }
                .padding(.vertical, 6)
                TextField("Working levels, like \"Reading: Grade 3 · Writing: Grade 2 · Phonics: secure\"",
                          text: $student.workingLevels, axis: .vertical)
            } header: {
                Text("Where they are")
            } footer: {
                Text("Worksheets put most questions on the main focus and pitch each skill at its working level, not just the grade.")
            }

            Section("About them") {
                TextField("Strengths", text: $student.strengths, axis: .vertical)
                TextField("Focus areas", text: $student.focusAreas, axis: .vertical)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Interests").font(.rounded(.subheadline, .bold))
                    ChipPicker(options: ProfileOptions.interests, text: $student.interests)
                    TextField("Anything else they love", text: $student.interests, axis: .vertical)
                }
                .padding(.vertical, 6)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Favourite colours").font(.rounded(.subheadline, .bold))
                    ChipPicker(options: ProfileOptions.colors, text: $student.favoriteColors)
                    Text("Worksheets use these colours. Leave empty to use the style's own.")
                        .font(.rounded(.caption)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Learning style").font(.rounded(.subheadline, .bold))
                    ChipPicker(options: ProfileOptions.learningStyles, text: $student.learningStyle)
                    TextField("Anything else about how they learn", text: $student.learningStyle, axis: .vertical)
                }
                .padding(.vertical, 6)
            }

            Section("Notes") {
                TextField("Anything else", text: $student.notes, axis: .vertical)
            }
        }
        .font(.rounded(.body))
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Edit profile")
        .navigationBarTitleDisplayMode(.inline)
    }
}
