import Foundation

/// Pure helpers about how far through a session the learner is.
enum SessionProgress {
    static func gradedItems(_ s: Session) -> [ActivityItem] { s.activities.flatMap(\.items).filter(\.isGraded) }

    /// True when every graded activity item has an answer (or there are none to answer).
    static func activitiesFinished(_ s: Session, responses: [ResponseEntry]) -> Bool {
        let answered = Set(responses.map(\.itemId))
        return gradedItems(s).allSatisfy { answered.contains($0.id) }
    }

    /// "More grammar" lists forms the day tests, so it appears only after the activities are finished.
    static func moreGrammarAvailable(_ s: Session, responses: [ResponseEntry]) -> Bool {
        guard let d = s.grammarDetail, !d.isEmpty, !gradedItems(s).isEmpty else { return false }
        return activitiesFinished(s, responses: responses)
    }
}

/// Debug-only launch arguments used to shoot the simulator screenshots. Ignored in release builds.
struct LaunchOptions {
    var startTab: String?
    var resetData = false
    var sampleCourse: String?      // a bundled course id: start in Sample mode on it
    var sampleDay: Int?            // 1-based day of that course
    var demoFlip = false
    var demoAnswer: String?        // "right" or "wrong"
    var demoActivity: String?      // choose, rewrite or dialogue
    var demoEnglish = false
    var scrollTo: String?
    var demoStudy = false          // open today's deck on the Cards tab
    var demoHints = 0
    var demoJournalText: String?   // type this into today's journal
    var demoNoteImages = false     // open the note sheet with the sample course's image attached

    static let current: LaunchOptions = {
        var o = LaunchOptions()
        #if DEBUG
        let a = ProcessInfo.processInfo.arguments
        func value(_ k: String) -> String? { a.firstIndex(of: k).flatMap { $0 + 1 < a.count ? a[$0 + 1] : nil } }
        o.startTab = value("-startTab")
        o.resetData = a.contains("-resetData")
        o.sampleCourse = value("-sampleCourse")
        o.sampleDay = value("-sampleDay").flatMap(Int.init)
        o.demoFlip = a.contains("-demoFlip")
        o.demoAnswer = value("-demoAnswer")
        o.demoActivity = value("-demoActivity")
        o.demoEnglish = a.contains("-demoEnglish")
        o.scrollTo = value("-scrollTo")
        o.demoStudy = a.contains("-demoStudy")
        o.demoHints = value("-demoHints").flatMap(Int.init) ?? 0
        o.demoJournalText = value("-demoJournalText")
        o.demoNoteImages = a.contains("-demoNoteImages")
        #endif
        return o
    }()
}
