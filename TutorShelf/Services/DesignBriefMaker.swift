import Foundation

// Works out how a student's worksheets should look and feel, from their profile and feedback.
@MainActor
enum DesignBriefMaker {

    // Asks Claude for a fresh brief. Never sends the student's name.
    static func make(for student: Student) async throws -> DesignBrief {
        let system = try WorksheetGenerator.resource("brief-prompt", "txt")
        let prompt = WorksheetGenerator.scrub(profile(of: student), name: student.name)
        let reply = try await ClaudeClient.ask(system: system, prompt: prompt, maxTokens: 800, timeout: 60,
                                               model: ClaudeClient.fastModel, effort: "low", label: "brief")
        var brief = try WorksheetGenerator.decode(DesignBrief.self, from: reply, step: "design brief").cleaned()
        brief.editedByTutor = false
        // Themes are the tutor's (Worksheet style → Theme): keep theirs, never the AI's guess.
        let old = student.designBrief
        brief.theme = old?.theme
        brief.skippedThemes = old?.skippedThemes
        brief.noTheme = old?.noTheme
        brief.themeHistory = old?.themeHistory
        return brief
    }

    // The brief to use right now:
    // - no brief yet → make one
    // - new feedback since the last one → remake it, unless the tutor edited it by hand
    // - otherwise → keep the saved one
    // If the AI call fails, the pack still gets made with the old brief (or none).
    static func current(for student: Student) async -> DesignBrief? {
        if let saved = student.designBrief {
            let tutorOwnsIt = saved.editedByTutor == true
            if !student.briefIsStale || tutorOwnsIt { return saved }
        }
        guard let fresh = try? await make(for: student) else { return student.designBrief }
        student.designBrief = fresh
        student.worksheetStyle = style(for: fresh)
        #if DEBUG
        print("Design brief: \(fresh.playfulness)/5, \(fresh.skin), theme \(fresh.theme ?? "none"), reward \(fresh.reward). \(fresh.rationale)")
        #endif
        return fresh
    }

    // Today's worksheets only have three styles, so the four skins map onto them.
    static func style(for brief: DesignBrief) -> String {
        switch brief.skin {
        case "cozy": return "Cozy"
        case "game": return "Game"
        default: return "Classic"        // plain and classic both use Classic for now
        }
    }

    // Everything the brief needs to know, as plain text.
    static func profile(of student: Student) -> String {
        let notes = student.lessons
            .filter(\.isTaught)
            .sorted { $0.date > $1.date }
            .prefix(4)
            .map { "\($0.date.formatted(date: .abbreviated, time: .omitted)) · \($0.topic) · \($0.ratingLabel) · \($0.note)" }

        var text = """
        STUDENT (no name is shared)
        Grade: \(student.grade)    Level: \(student.level)
        Subjects: \(student.subjects)
        Challenge: \(student.challenge) (\(student.challengeMeaning))
        Strengths: \(student.strengths)
        Focus areas: \(student.focusAreas)
        Interests: \(student.interests)
        Learning style: \(student.learningStyle)
        Notes: \(student.notes)
        Lesson length: \(student.lessonMinutes) minutes    Format: \(student.format)

        RECENT LESSON NOTES (newest first)
        \(notes.isEmpty ? "No lessons yet." : notes.joined(separator: "\n"))

        WORKSHEET FEEDBACK FROM THE TUTOR (newest first)
        \(student.feedbackSummary)
        """
        if let previous = student.designBrief {
            text += "\n\nPREVIOUS BRIEF:\n\(WorksheetGenerator.json(previous))"
        }
        return text
    }
}
