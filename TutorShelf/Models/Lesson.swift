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
