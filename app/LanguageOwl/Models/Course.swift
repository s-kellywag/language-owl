import Foundation

/// Mirrors schema/course.schema.json. The app takes the language, the speech voice, the time zone and the few
/// target-language words it shows from here, so switching course needs no code change.
struct Course: Codable, Equatable {
    var schemaVersion: Int
    var kind: String
    var id: String
    var title: String
    var level: String
    var targetLanguage: String
    var learnerLanguage: String
    var ttsVoice: String
    var timeZone: String?
    var dailyMinutes: Int
    var primaryTrack: String?
    var tracks: [Track]
    var modules: [Module]
    var ui: UIWords
    var license: String?

    struct Track: Codable, Equatable, Hashable {
        var id: String
        var label: String
    }

    struct Module: Codable, Equatable {
        var id: String
        var title: String
        var grammarFocus: [String]
        var vocabularyThemes: [String]
    }

    struct UIWords: Codable, Equatable {
        var today: String
        var cards: String
        var activities: String
        var journal: String
        var progress: String
        var greetingMorning: String
        var greetingAfternoon: String
        var greetingEvening: String
        var voiceSample: String
        var finished: String
    }

    func module(_ id: String) -> Module? { modules.first { $0.id == id } }
    func trackLabel(_ id: String?) -> String { tracks.first { $0.id == id }?.label ?? (id ?? "") }
    func trackIndex(_ id: String?) -> Int { tracks.firstIndex { $0.id == id } ?? 0 }
    var weeklyMinutes: Int { dailyMinutes * 7 }

    /// "es" from "es-MX": the language without its region.
    var languageCode: String { String(targetLanguage.split(separator: "-").first ?? "") }

    /// Shown only if no course can be loaded at all.
    static let placeholder = Course(
        schemaVersion: 2, kind: "course", id: "none", title: "No course loaded", level: "", targetLanguage: "en-US",
        learnerLanguage: "en-US", ttsVoice: "en-US", timeZone: nil, dailyMinutes: 30, primaryTrack: nil,
        tracks: [Track(id: "general", label: "General")],
        modules: [Module(id: "none", title: "No module", grammarFocus: ["No course loaded"], vocabularyThemes: ["none"])],
        ui: UIWords(today: "Today", cards: "Cards", activities: "Activities", journal: "Journal", progress: "Progress",
                    greetingMorning: "Good morning", greetingAfternoon: "Good afternoon", greetingEvening: "Good evening",
                    voiceSample: "Hello", finished: "Done"),
        license: nil)
}

/// The language of the course in use. Set by AppModel whenever a course loads; read by the text views (so
/// VoiceOver picks the right voice), the answer checker and the speaker. Nothing else hard-codes a language.
enum Lang {
    static var target = "en-US"
    static var voice = "en-US"
    static var locale: Locale { Locale(identifier: target.replacingOccurrences(of: "-", with: "_")) }
}
