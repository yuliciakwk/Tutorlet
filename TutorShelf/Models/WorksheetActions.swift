import Foundation

extension Worksheet {
    static func load(from url: URL) -> Worksheet? {
        guard url.startAccessingSecurityScopedResource() else { return nil }
        defer { url.stopAccessingSecurityScopedResource() }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return Worksheet(title: url.lastPathComponent, fileData: data)
    }

    // The tutor copy (with the answer key) when asked for and saved; otherwise the student copy.
    func temporaryURL(tutorCopy: Bool = false) -> URL {
        let useTutor = tutorCopy && tutorFileData != nil
        var url = FileManager.default.temporaryDirectory
            .appendingPathComponent(useTutor ? "\(title) (tutor copy)" : title)
        if url.pathExtension.isEmpty || useTutor {
            url = url.appendingPathExtension("pdf")
        }
        try? (useTutor ? tutorFileData ?? fileData : fileData).write(to: url)
        return url
    }
}
