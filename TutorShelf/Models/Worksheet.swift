import Foundation
import SwiftData

@Model
class Worksheet {
    var title: String = ""
    var addedOn: Date = Date()
    @Attribute(.externalStorage) var fileData: Data = Data()
    var student: Student?
    var lesson: Lesson?
    var content: Data?
    var printedOn: Date? = nil          // the tutor tapped "Mark printed" (in-person lessons)
    // Engine v2: fileData is the student copy; this is the same pages plus the answer key.
    @Attribute(.externalStorage) var tutorFileData: Data?

    init(title: String, fileData: Data) {
        self.title = title
        self.fileData = fileData
    }
}
