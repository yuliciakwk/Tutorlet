import Foundation
import SwiftData

// Sample data for Xcode previews only. Matches the student in the design canvas.
@MainActor
enum PreviewData {
    static func container() -> ModelContainer {
        try! ModelContainer(for: Student.self,
                            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    static func jackson(in context: ModelContext) -> Student {
        let student = Student(name: "Jackson", grade: "6", subjects: "Math",
                              strengths: "Quick with mental math",
                              focusAreas: "Negative numbers, showing work",
                              interests: "Video games, soccer",
                              learningStyle: "Competitive, likes timers")
        student.lessonWeekday = 2   // Monday
        student.lessonTime = Calendar.current.date(bySettingHour: 15, minute: 45, second: 0, of: .now) ?? .now
        context.insert(student)     // insert before adding relationships

        let day: TimeInterval = 86_400
        let planned = ["Adding and subtracting integers", "Multiplying integers", "Order of operations with integers"]
        for (index, topic) in planned.enumerated() {
            let lesson = Lesson(date: .now.addingTimeInterval(Double(index * 7 + 3) * day), topic: topic)
            lesson.isPlanned = true
            student.lessons.append(lesson)
        }
        let past = [("Prime factors, GCF and LCM", "Okay"), ("Comparing integers", "Easy"), ("Integers on a number line", "Struggled")]
        for (index, item) in past.enumerated() {
            let lesson = Lesson(date: .now.addingTimeInterval(-Double(index * 7 + 4) * day), topic: item.0, rating: item.1)
            student.lessons.append(lesson)
        }

        let track = Track(name: "Math · Grade 6")
        student.tracks.append(track)
        let topics = [("Integers on a number line", "Needs review"), ("Comparing integers", "Mastered"),
                      ("Prime factors, GCF and LCM", "In progress"), ("Adding and subtracting integers", "In progress"),
                      ("Multiplying integers", "Not started")]
        for (index, item) in topics.enumerated() {
            let topic = Topic(title: item.0, order: index)
            topic.status = item.1
            track.topics.append(topic)
        }
        return student
    }
}
