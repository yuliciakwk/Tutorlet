import SwiftUI
import SwiftData

@main
struct Tutorlet: App {
    init() {
        LessonReminders.setUp()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.light)
                .background(ReminderSync())     // lesson reminders stay in step with the lessons
        }
        .modelContainer(for: Student.self)
    }
}
