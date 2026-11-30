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
    var mainFocus: String = ""               // the skills most questions go to, e.g. "Grammar, Writing"
    var workingLevels: String = ""           // where they really are, e.g. "Reading: Grade 3 · Phonics: secure"
    var favoriteColors: String = ""          // e.g. "Pink, Purple": the pack's colours come from these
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
            .filter { $0.isTaught && (!$0.packDifficulty.isEmpty || !$0.styleReaction.isEmpty || !$0.nextTimeNote.isEmpty) }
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

        let time = Calendar.current.dateComponents([.hour, .minute], from: lessonTime)
        var match = DateComponents()
        match.weekday = lessonWeekday
        match.hour = time.hour
        match.minute = time.minute

        let lastPlanned = lessons.filter { $0.isPlanned }.map { $0.date }.max()
        let start = max(Date(), lastPlanned ?? Date())

        return Calendar.current.nextDate(after: start, matching: match, matchingPolicy: .nextTime)
    }
    // What the challenge level means, written for the AI prompts.
    // What the last few lessons say about difficulty, for the worksheet prompts: packs marked
    // Too easy push the next pack up a step (a lesson rated Good only marks its topic mastered);
    // Struggled / Too hard ease it.
    // The name card's stats and mood line.
    var pastLessons: [Lesson] { lessons.filter { $0.isTaught && $0.date <= Date() }.sorted { $0.date > $1.date } }

    // Planned lessons from before today that nobody ticked done, moved or cancelled.
    var lessonsToConfirm: [Lesson] {
        let today = Calendar.current.startOfDay(for: Date())
        return lessons.filter { $0.isUpcoming && $0.date < today }.sorted { $0.date > $1.date }
    }

    // The next planned lesson, or the next one from the regular weekday and time.
    var nextLessonDate: Date? {
        if let planned = lessons.filter({ $0.isUpcoming && $0.date > Date() }).map(\.date).min() { return planned }
        guard (1...7).contains(lessonWeekday) else { return nil }
        let time = Calendar.current.dateComponents([.hour, .minute], from: lessonTime)
        var match = DateComponents()
        match.weekday = lessonWeekday; match.hour = time.hour; match.minute = time.minute
        return Calendar.current.nextDate(after: Date(), matching: match, matchingPolicy: .nextTime)
    }

    // "Felt easy · pack just right", from the last lesson's rating and pack feedback.
    var lastLessonMood: (text: String, symbol: String)? {
        guard let last = pastLessons.first else { return nil }
        let feel: (String, String) = switch last.rating {
        case "Easy": ("Went well", "face.smiling")
        case "Struggled": ("Found it hard", "cloud.rain")
        default: ("Went okay", "hand.thumbsup")
        }
        let pack = last.packDifficulty.isEmpty ? "" : " · pack \(last.packDifficulty.lowercased())"
        return (feel.0 + pack, feel.1)
    }

    var difficultySignal: String {
        let recent = lessons.filter(\.isTaught).sorted { $0.date > $1.date }.prefix(3)
        guard !recent.isEmpty else { return "no lessons yet: use the grade, working levels and challenge setting" }
        let easy = recent.filter { $0.packDifficulty == "Too easy" }.count
        let hard = recent.filter { $0.rating == "Struggled" || $0.packDifficulty == "Too hard" }.count
        let total = recent.count
        if easy >= 2 && hard == 0 {
            return "the tutor marked \(easy) of the last \(total) packs TOO EASY: pitch this pack one clear step harder than the grade and challenge setting suggest, with less review"
        }
        if hard >= 2 && easy == 0 {
            return "the student STRUGGLED in \(hard) of the last \(total) lessons: pitch this pack one step easier, with smaller steps and more worked examples"
        }
        if easy == 1 && hard == 0 {
            return "the tutor marked a recent pack too easy: lean slightly harder"
        }
        return "recent lessons were about right: keep the level"
    }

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
