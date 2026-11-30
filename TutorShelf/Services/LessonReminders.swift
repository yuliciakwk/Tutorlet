import SwiftUI
import SwiftData
import UserNotifications

// Reminders on the tutor's device, with Apple's UserNotifications:
// - 15 minutes before each lesson (in person, with a worksheet not marked printed: "Is it printed?")
// - a lesson with no worksheet yet (made or attached): the evening before at 6 PM, and 2 hours before
// - "the pack is ready" when a pack finishes while Tutorlet is in the background
// Lesson reminders are rebuilt from scratch whenever lessons or their worksheets change
// (ReminderSync), so a lesson that gets a worksheet stops nagging.
@MainActor
enum LessonReminders {
    static let center = UNUserNotificationCenter.current()
    private static let banners = ForegroundBanners()

    // Once, at launch: reminders also show as banners while the app is open.
    static func setUp() {
        center.delegate = banners
    }

    // Asks the first time; after that iOS remembers the tutor's answer.
    static func allowed() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    struct Upcoming: Equatable {
        let student: String     // first name
        let topic: String
        let date: Date
        let hasSheet: Bool
        var needsPrinting = false   // in person, has a worksheet, none marked printed
    }

    static func refresh(_ lessons: [Upcoming]) async {
        guard await allowed() else { return }
        center.removeAllPendingNotificationRequests()
        let now = Date()
        // iOS keeps at most 64 waiting notifications; the next 20 lessons is plenty.
        let next = lessons.filter { $0.date > now }.sorted { $0.date < $1.date }.prefix(20)
        for (index, lesson) in next.enumerated() {
            let time = lesson.date.formatted(date: .omitted, time: .shortened)
            let topic = lesson.topic.isEmpty ? "The lesson" : lesson.topic
            schedule("soon-\(index)", at: lesson.date.addingTimeInterval(-15 * 60),
                     title: "\(lesson.student)'s lesson at \(time)",
                     body: !lesson.hasSheet ? "\(topic) starts in 15 minutes. There's no worksheet yet."
                         : lesson.needsPrinting ? "\(topic) starts in 15 minutes. Is the worksheet printed?"
                         : "\(topic) starts in 15 minutes.")
            guard !lesson.hasSheet else { continue }
            let calendar = Calendar.current
            if let dayBefore = calendar.date(byAdding: .day, value: -1, to: lesson.date),
               let evening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: dayBefore) {
                schedule("sheet-evening-\(index)", at: evening,
                         title: "No worksheet yet for \(lesson.student)",
                         body: "Tomorrow at \(time): \(topic). Open Tutorlet to make one or attach your own.")
            }
            schedule("sheet-\(index)", at: lesson.date.addingTimeInterval(-2 * 60 * 60),
                     title: "\(lesson.student)'s lesson is in 2 hours",
                     body: "\(topic) still has no worksheet. Open Tutorlet to make one or attach your own.")
        }
    }

    private static func schedule(_ id: String, at date: Date, title: String, body: String) {
        guard date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        center.add(UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
    }

    // A pack finished while the tutor was in another app.
    static func packReady(for student: String) {
        guard UIApplication.shared.applicationState != .active else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(student)'s pack is ready"
        content.body = "Open Tutorlet to look it over and save it."
        content.sound = .default
        center.add(UNNotificationRequest(identifier: "pack-\(UUID().uuidString)", content: content, trigger: nil))
    }
}

// Shows reminders as banners even while Tutorlet is open.
nonisolated final class ForegroundBanners: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

// Invisible: keeps the reminders in step with the planned lessons and their worksheets,
// and refreshes them whenever the app comes back to the front.
struct ReminderSync: View {
    @Query(filter: #Predicate<Lesson> { $0.isPlanned }, sort: \Lesson.date)
    private var planned: [Lesson]
    @Environment(\.scenePhase) private var phase

    var upcoming: [LessonReminders.Upcoming] {
        planned.filter(\.isUpcoming).map { lesson in
            let name = lesson.student?.name.split(separator: " ").first.map(String.init) ?? "Your student"
            let hasSheet = !lesson.worksheets.isEmpty
            let inPerson = lesson.student?.format != "Online"
            return LessonReminders.Upcoming(student: name, topic: lesson.topic, date: lesson.date, hasSheet: hasSheet,
                                            needsPrinting: inPerson && hasSheet && lesson.worksheets.allSatisfy { $0.printedOn == nil })
        }
    }

    var body: some View {
        Color.clear
            .task(id: upcoming) { await LessonReminders.refresh(upcoming) }
            .onChange(of: phase) { _, now in
                if now == .active { Task { await LessonReminders.refresh(upcoming) } }
            }
    }
}
