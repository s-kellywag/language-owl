import Foundation

enum Grade: String, Codable, CaseIterable {
    case again, hard, good, easy
    var label: String { rawValue.capitalized }
}

enum ResultKind: String, Codable {
    case right
    case rightAccentMissing = "right-accent-missing"
    case wrong
    case notMatched = "not-matched"

    var countsAsRight: Bool { self == .right || self == .rightAccentMissing }
}

struct ReviewEntry: Codable, Equatable {
    var itemId: String
    var at: String
    var grade: Grade
    var typed: String?
    var hintsUsed: Int?
    var deck: String?
}

struct ResponseEntry: Codable, Equatable {
    var itemId: String
    var at: String
    var response: String
    var result: ResultKind
    var attempt: Int?
}

struct FlagEntry: Codable, Equatable {
    var itemId: String
    var at: String
    var comment: String?
}

enum CaptureKind: String, Codable, CaseIterable {
    case forgotWord = "forgot-word"
    case wantToSay = "want-to-say"
    case needTopic = "need-topic"
    case struggleWith = "struggle-with"
    case revisit
    case drillThis = "drill-this"

    var label: String {
        switch self {
        case .forgotWord: return "Word I forgot"
        case .wantToSay: return "I want to say"
        case .needTopic: return "Topic I need"
        case .struggleWith: return "I struggle with"
        case .revisit: return "Revisit"
        case .drillThis: return "Drill this"
        }
    }
}

/// An image attached to a note: a JPEG in the data repository at `path` (answers/images/<day>/<note id>-<n>.jpg).
struct CaptureImage: Codable, Equatable {
    var path: String
    var caption: String?
}

struct CaptureEntry: Codable, Equatable, Identifiable {
    var id: String
    var at: String
    var kind: CaptureKind
    var text: String
    var track: String?
    var itemId: String?
    var images: [CaptureImage]?
}

struct JournalEntry: Codable, Equatable {
    var promptId: String
    var at: String
    var text: String
}

/// One file per session day: answers/YYYY-MM-DD.json (schema/answers.schema.json). The app is the only writer.
struct AnswersFile: Codable, Equatable {
    var schemaVersion: Int = 2
    var kind: String = "answers"
    var courseId: String
    var sessionDate: String
    var device: String = "iphone"
    var appVersion: String?
    var updated: String
    var minutes: Int = 0
    var classToday: Bool?
    var reviews: [ReviewEntry] = []
    var responses: [ResponseEntry] = []
    var journal: [JournalEntry] = []
    var flags: [FlagEntry]?
    var captures: [CaptureEntry]?

    static func empty(courseId: String, date: String, now: Date = Date()) -> AnswersFile {
        AnswersFile(courseId: courseId, sessionDate: date, appVersion: "1.0 (1)", updated: DayClock.timestamp(now))
    }
}

/// schema/corrections.schema.json, written by the nightly agent.
struct CorrectionsFile: Codable, Equatable {
    var schemaVersion: Int = 2
    var kind: String = "corrections"
    var courseId: String
    var sessionDate: String
    var generated: String?
    var journal: [JournalCorrection] = []
    var responses: [ResponseVerdict] = []
    var newErrors: [String] = []
    var captureReplies: [CaptureReply]?

    struct CaptureReply: Codable, Equatable {
        var captureId: String
        var status: String        // built, queued, question
        var note: String
        var sessionDate: String?
        var fromImages: [String]?    // what the agent read in the note's images
    }

    struct JournalCorrection: Codable, Equatable {
        var promptId: String
        var corrected: String
        var fixes: [Fix]
        var praise: String?
    }
    struct Fix: Codable, Equatable {
        var wrong: String
        var right: String
        var reason: String
        var errorType: String
    }
    struct ResponseVerdict: Codable, Equatable {
        var itemId: String
        var result: String
        var right: String?
        var reason: String
        var errorType: String?
    }
}
