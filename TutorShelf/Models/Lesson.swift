import Foundation
import SwiftData

@Model
class Lesson {
    var date: Date = Date()
    var topic: String = ""
    var rating: String = "Okay"
    var note: String = ""
    var shareWithParents: Bool = true
    var student: Student?
    var roadmapTopic: Topic?
    var isPlanned: Bool = false
    var focus: String = ""
    var packDifficulty: String = ""     // worksheet feedback: "Too easy", "Just right" or "Too hard"
    var styleReaction: String = ""      // "Liked it", "It was fine" or "Didn't like it"
    var nextTimeNote: String = ""       // private, for the AI only: "ninjas are getting old"
    var completedOn: Date? = nil        // ticked "Lesson done"; until it has a note it waits in Needs a note
    
    @Relationship(deleteRule: .nullify, inverse: \Worksheet.lesson)
    var worksheets: [Worksheet] = []

    init(date: Date = Date(), topic: String = "", rating: String = "Okay",
         note: String = "", shareWithParents: Bool = true) {
        self.date = date
        self.topic = topic
        self.rating = rating
        self.note = note
        self.shareWithParents = shareWithParents
    }
}

extension Lesson {
    // What the tutor sees: the rating "Easy" is shown as "Good" (still saved as "Easy").
    var ratingLabel: String { rating == "Easy" ? "Good" : rating }

    // Still to teach: planned and not ticked done.
    var isUpcoming: Bool { isPlanned && completedOn == nil }
    // Taught: noted, or ticked done and waiting for its note.
    var isTaught: Bool { !isPlanned || completedOn != nil }

    // Moves the lesson to Past lessons and updates its roadmap topic from the rating.
    func markTaught() {
        isPlanned = false
        if completedOn == nil { completedOn = date }
        guard let item = roadmapTopic else { return }
        if rating == "Easy" {
            item.status = "Mastered"
        } else if rating == "Okay" {
            // Don't undo mastery: an "Okay" review of a mastered topic leaves it Mastered.
            if item.status != "Mastered" { item.status = "In progress" }
        } else {
            item.status = "Needs review"
        }
    }
}
