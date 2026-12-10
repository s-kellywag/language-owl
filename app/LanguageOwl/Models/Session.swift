import Foundation

/// Mirrors schema/session.schema.json. Unknown keys, including those that start with an underscore, are ignored
/// because Codable skips keys it does not declare.
struct Session: Codable, Equatable {
    var schemaVersion: Int
    var kind: String
    var courseId: String
    var date: String
    var generated: String?
    var generatedBy: String?
    var reviewStatus: String
    var moduleId: String
    var grammarNote: String?
    var grammarDetail: String?
    var grammarPoints: [GrammarPoint]?
    var targetMinutes: Int
    var blocks: [Block]
    var flashcards: [Card]
    var activities: [Activity]
    var journal: [JournalPrompt]

    struct GrammarPoint: Codable, Equatable {
        var label: String
        var example: String?
    }

    struct Block: Codable, Equatable {
        var type: String          // flashcards, activity, journal
        var minutes: Int
        var refs: [String]
    }

    var isUnchecked: Bool { reviewStatus == "unchecked" }
}

struct Card: Codable, Equatable, Identifiable {
    var id: String
    var front: String
    var back: String
    var alsoAccepted: [String]?
    var direction: String     // to-target, from-target, form
    var purpose: String       // current-module, earlier-module-review, error-return, capture
    var moduleId: String?
    var note: String?
    var speak: Bool?
    var errorRef: String?
    var captureRef: String?
    var track: String
    var target: String
    var hints: [String]?
    var chain: [String]?

    /// The target language is on the front only when the card goes from the target language to the learner's.
    var frontIsTarget: Bool { direction == "from-target" }
    var backIsTarget: Bool { direction != "from-target" }
    /// The side the speaker reads aloud.
    var spokenText: String { frontIsTarget ? front : back }
    var acceptedAnswers: [String] { [back] + (alsoAccepted ?? []) }
}

struct Activity: Codable, Equatable, Identifiable {
    var id: String
    var type: String          // choose, rewrite, dialogue
    var title: String
    var instructions: String
    var context: String?
    var items: [ActivityItem]
}

struct ActivityItem: Codable, Equatable, Identifiable {
    var id: String
    var speaker: String?
    var stem: String?
    var source: String?
    var trigger: String?
    var lemma: String?
    var options: [String]?
    var answer: String?
    var accept: [String]?
    var explanation: String?
    var track: String
    var target: String?
    var chain: [String]?

    var isGraded: Bool { answer != nil || accept != nil }
}

struct JournalPrompt: Codable, Equatable, Identifiable {
    var id: String
    var when: String          // daily, after-class
    var prompt: String
    var promptGloss: String
    var suggestedLength: String?
    var targetStructures: [String]?
    var track: String?

    var isAfterClass: Bool { when == "after-class" }
}

extension Session {
    /// Shown only if nothing else can be loaded.
    static let placeholder = Session(schemaVersion: 2, kind: "session", courseId: "none", date: "2026-01-01", generated: nil,
                                     generatedBy: "hand", reviewStatus: "unchecked", moduleId: "none",
                                     grammarNote: nil, grammarDetail: nil, grammarPoints: nil, targetMinutes: 1,
                                     blocks: [], flashcards: [], activities: [], journal: [])

    /// When today's session never arrived: cards already due on the phone, and the last session's journal prompts.
    static func reviewOnly(from last: Session, today: String) -> Session {
        var s = last
        s.date = today
        s.flashcards = []
        s.activities = []
        s.grammarNote = nil
        s.grammarDetail = nil
        s.grammarPoints = nil
        s.blocks = [Block(type: "flashcards", minutes: 10, refs: []), Block(type: "journal", minutes: 10, refs: last.journal.map(\.id))]
        s.targetMinutes = 20
        return s
    }
}
