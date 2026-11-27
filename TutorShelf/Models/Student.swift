import SwiftData
import Foundation

@Model
class Student {
    var name: String
    var grade: String
    var subjects: String
    var strengths: String
    var focusAreas: String
    var interests: String
    var learningStyle: String
    var notes: String
    var format: String = "In person"
    var lessonMinutes: Int = 60
    var colorName: String = ""
    var lessonWeekday: Int = 0
    var lessonTime: Date = Date()
    var reportOverviews: [String: String] = [:]
    var level: String = "Intermediate"
    var challenge: String = "On level"      // "Building up", "On level" or "Stretch"
    var worksheetStyle: String = "Classic"
    var designBriefData: Data? = nil         // a DesignBrief saved as JSON
    var briefUpdatedOn: Date? = nil
    
    @Relationship(deleteRule: .cascade, inverse: \Lesson.student)
    var lessons: [Lesson] = []
    @Relationship(deleteRule: .cascade, inverse: \Worksheet.student)
    var worksheets: [Worksheet] = []
    @Relationship(deleteRule: .cascade, inverse: \Track.student)
    var tracks: [Track] = []

    init(name: String, grade: String = "", subjects: String = "",
         strengths: String = "", focusAreas: String = "",
         interests: String = "", learningStyle: String = "", notes: String = ""){
        self.name = name
        self.grade = grade
        self.subjects = subjects
        self.strengths = strengths
        self.focusAreas = focusAreas
        self.interests = interests
        self.learningStyle = learningStyle
        self.notes = notes
    }
}

extension Student {
    // The saved design brief, read and written as a struct.
    var designBrief: DesignBrief? {
        get { designBriefData.flatMap { try? JSONDecoder().decode(DesignBrief.self, from: $0) } }
        set {
            if let newValue {
                designBriefData = try? JSONEncoder().encode(newValue)
            } else {
                designBriefData = nil
            }
            briefUpdatedOn = Date()
        }
    }

    // Lessons the tutor gave worksheet feedback on, newest first.
    var lessonsWithFeedback: [Lesson] {
        lessons
            .filter { !$0.isPlanned && (!$0.packDifficulty.isEmpty || !$0.styleReaction.isEmpty || !$0.nextTimeNote.isEmpty) }
            .sorted { $0.date > $1.date }
    }

    // True when there's feedback newer than the brief, so the brief should be redone.
    var briefIsStale: Bool {
        guard let updated = briefUpdatedOn else { return true }
        return lessonsWithFeedback.contains { $0.date > updated }
    }

    // The last five pieces of feedback, written for the AI prompts.
    var feedbackSummary: String {
        let lines = lessonsWithFeedback.prefix(5).map { lesson in
            let date = lesson.date.formatted(date: .abbreviated, time: .omitted)
            let pages = lesson.packDifficulty.isEmpty ? "no rating" : lesson.packDifficulty.lowercased()
            let style = lesson.styleReaction.isEmpty ? "no rating" : lesson.styleReaction.lowercased()
            let change = lesson.nextTimeNote.isEmpty ? "" : " · tutor says: \(lesson.nextTimeNote)"
            return "\(date) · \(lesson.topic) · pages: \(pages) · style: \(style)\(change)"
        }
        return lines.isEmpty ? "No worksheet feedback yet." : lines.joined(separator: "\n")
    }

    var nextRegularLesson: Date? {
        guard lessonWeekday > 0 else { return nil }

        let time = Calendar.(current).dateComponents([.hour, .minute], from: lessonTime)
        var match = DateComponents()
        match.weekday = lessonWeekday
        match.hour = time.hour
        match.minute = time.minute

        let lastPlanned = lessons.filter { $0.isPlanned }.map { $0.date }.max()
        let start = max(Date(), lastPlanned ?? Date())

        return Calendar.current.nextDate(after: start, matching: match, matchingPolicy: .nextTime)
    }
    // What the challenge level means, written for the AI prompts.
    var challengeMeaning: String {
        switch challenge {
        case "Building up": return "extra review and scaffolding, smaller steps"
        case "Stretch": return "above grade level, exam-style multi-step problems, minimal review"
        default: return "grade-level work, review only in the warm-up"
        }
    }

    static func level(forGrade grade: String) -> String {
        let digits = grade.filter { $0.isNumber }
        guard let number = Int(digits) else { return "Primary" }   // "K" or blank
        switch number {
        case ...3: return "Primary"
        case 4...7: return "Intermediate"
        default: return "Secondary"
        }
    }
}
