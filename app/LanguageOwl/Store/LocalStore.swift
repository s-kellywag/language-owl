import Foundation

/// Plain Codable JSON files in Application Support, mirroring the data-repository layout one to one:
/// course.json, sessions/, corrections/, answers/ plus outbox.json, library.json and activity.json.
final class LocalStore {
    let root: URL
    private let fm = FileManager.default

    init(root: URL) {
        self.root = root
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
    }

    static var appSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LanguageOwl", isDirectory: true)
    }

    /// Settings that outlive a course switch.
    static func appDefault() -> LocalStore { LocalStore(root: appSupport.appendingPathComponent("app", isDirectory: true)) }

    /// The learner's own data, synced with their data repository.
    static func live() -> LocalStore { LocalStore(root: appSupport.appendingPathComponent("live", isDirectory: true)) }

    /// A bundled sample course; never synced.
    static func sample(_ courseId: String) -> LocalStore {
        LocalStore(root: appSupport.appendingPathComponent("sample-" + courseId, isDirectory: true))
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return e
    }()

    func url(_ path: String) -> URL { root.appendingPathComponent(path) }

    func readData(_ path: String) -> Data? { try? Data(contentsOf: url(path)) }

    func read<T: Decodable>(_ type: T.Type, _ path: String) -> T? {
        guard let d = readData(path) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }

    @discardableResult
    func writeData(_ data: Data, _ path: String) -> Bool {
        let u = url(path)
        try? fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? data.write(to: u, options: .atomic)) != nil
    }

    @discardableResult
    func write<T: Encodable>(_ value: T, _ path: String) -> Bool {
        guard let d = try? Self.encoder.encode(value) else { return false }
        return writeData(d, path)
    }

    /// File names in a folder such as "answers", sorted.
    func list(_ folder: String) -> [String] {
        ((try? fm.contentsOfDirectory(atPath: url(folder).path)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
    }

    func remove(_ path: String) { try? fm.removeItem(at: url(path)) }

    func wipe() {
        try? fm.removeItem(at: root)
        try? fm.createDirectory(at: root, withIntermediateDirectories: true)
    }
}

/// Cards and item tracks the learner has met, so cards that come due later can be shown without the old session file.
struct Library: Codable, Equatable {
    var cards: [String: Card] = [:]
    var itemTrack: [String: String] = [:]

    mutating func absorb(_ s: Session) {
        for c in s.flashcards { cards[c.id] = c; itemTrack[c.id] = c.track }
        for a in s.activities { for i in a.items { itemTrack[i.id] = i.track } }
    }
}

enum AppMode: String, Codable { case sample, live }

struct Settings: Codable, Equatable {
    var mode: AppMode = .sample
    var sampleCourseId: String?
    var sampleDay: Int?              // 1-based; nil means the last day of the sample course
    var reminderHour: Int?
    var reminderMinute: Int?
    var repo: String = ""            // owner/name of the learner's private data repository
    var syncPaused = false
    var lastSyncAt: String?
    var seenReminderPrompt = false
    var voiceIds: [String: String] = [:]   // course language code -> the voice picked in Settings

    var reminderSet: Bool { reminderHour != nil && reminderMinute != nil }
}

/// Seconds of active use per day, for the minutes line in Progress.
struct ActivityLog: Codable, Equatable {
    var seconds: [String: Double] = [:]
    var lastTouch: Date?

    /// Counts the gap since the last touch, capped at 90 seconds, so idle time is not counted.
    mutating func touch(day: String, now: Date) {
        if let last = lastTouch {
            let gap = now.timeIntervalSince(last)
            if gap > 0 && gap < 600 { seconds[day, default: 0] += min(gap, 90) }
        } else {
            seconds[day, default: 0] += 20
        }
        lastTouch = now
    }
}
