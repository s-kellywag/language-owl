import Foundation

/// The sample courses bundled with the app (the repository's sample-course/ folder, copied in as a folder
/// reference). Sample mode runs on these with no sign-in and nothing synced.
struct SampleLibrary {
    let root: URL

    static func bundled() -> SampleLibrary {
        SampleLibrary(root: Bundle.main.resourceURL!.appendingPathComponent("sample-course", isDirectory: true))
    }

    private struct Index: Decodable { var courses: [String] }

    var courseIds: [String] {
        guard let d = try? Data(contentsOf: root.appendingPathComponent("courses.json")),
              let i = try? JSONDecoder().decode(Index.self, from: d) else { return [] }
        return i.courses
    }

    func course(_ id: String) -> Course? {
        guard let d = try? Data(contentsOf: root.appendingPathComponent("\(id)/course.json")) else { return nil }
        return try? JSONDecoder().decode(Course.self, from: d)
    }

    private func files(_ id: String, _ folder: String) -> [URL] {
        let dir = root.appendingPathComponent("\(id)/\(folder)", isDirectory: true)
        return ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// The days that have a session, in order.
    func sessionDates(_ id: String) -> [String] {
        files(id, "sessions").map { $0.deletingPathExtension().lastPathComponent }
    }

    /// Copies the course, its sessions up to and including `day`, and the answers and corrections from before
    /// `day`, so the learner arrives on that day with the history that led to it.
    func seed(_ id: String, upToDay day: String, into store: LocalStore) {
        if let d = try? Data(contentsOf: root.appendingPathComponent("\(id)/course.json")) { store.writeData(d, "course.json") }
        for (folder, keep) in [("sessions", { (d: String) in d <= day }), ("answers", { $0 < day }), ("corrections", { $0 < day })] {
            for u in files(id, folder) where keep(u.deletingPathExtension().lastPathComponent) {
                if let d = try? Data(contentsOf: u) { store.writeData(d, "\(folder)/\(u.lastPathComponent)") }
            }
        }
        // Images attached to notes live in answers/images/<day>/ and arrive with the answers of their day.
        let images = root.appendingPathComponent("\(id)/answers/images", isDirectory: true)
        for dayDir in ((try? FileManager.default.contentsOfDirectory(at: images, includingPropertiesForKeys: nil)) ?? [])
        where dayDir.lastPathComponent < day {
            for u in ((try? FileManager.default.contentsOfDirectory(at: dayDir, includingPropertiesForKeys: nil)) ?? [])
            where u.pathExtension == "jpg" {
                if let d = try? Data(contentsOf: u) { store.writeData(d, "answers/images/\(dayDir.lastPathComponent)/\(u.lastPathComponent)") }
            }
        }
    }
}
