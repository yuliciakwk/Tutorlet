import Foundation
import SwiftData

@Model
class Track {
    var name: String = ""
    var kind: String = "Curriculum"
    var goal: String = ""
    var student: Student?

    @Relationship(deleteRule: .cascade, inverse: \Topic.track)
    var topics: [Topic] = []
    var nextTopic: Topic? {
        let sorted = topics.sorted { a, b in a.order < b.order }
        return sorted.first { $0.status == "Needs review" }
            ?? sorted.first { $0.status == "In progress" }
            ?? sorted.first { $0.status == "Not started" }
    }

    // For planning ahead: the next topic that doesn't already have a planned lesson,
    // so planning three lessons in a row suggests three different topics.
    var nextUnplannedTopic: Topic? {
        let sorted = topics.sorted { a, b in a.order < b.order }
        let isFree: (Topic) -> Bool = { topic in
            !topic.lessons.contains { $0.isUpcoming }
        }
        return sorted.first { $0.status == "Needs review" && isFree($0) }
            ?? sorted.first { $0.status == "In progress" && isFree($0) }
            ?? sorted.first { $0.status == "Not started" && isFree($0) }
            ?? nextTopic        // everything is already planned: fall back to the usual pick
    }

    init(name: String, kind: String = "Curriculum", goal: String = "") {
        self.name = name
        self.kind = kind
        self.goal = goal
    }
}
