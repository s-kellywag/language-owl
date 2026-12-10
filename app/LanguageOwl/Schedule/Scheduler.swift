import Foundation

/// The spaced-repetition rule of the README, "Spaced repetition". All state is derived from the review log, so the app
/// (offline) and the nightly run compute the same schedule.
enum Scheduler {
    static let intervals = [1, 3, 7, 14, 30, 60, 120]
    static let maxBox = 7
    static let longTermBox = 5
    static let newCardCap = 8
    static let deckCap = 25

    struct CardState: Equatable {
        var box: Int
        var due: String        // learner's day
        var lastReviewDay: String
    }

    /// An unseen card counts as box 0, so the first grade puts it in box 1 (Again, Hard, Good) or box 2 (Easy).
    static func nextBox(current: Int, grade: Grade) -> Int {
        switch grade {
        case .again: return 1
        case .hard: return max(1, current)
        case .good: return min(maxBox, current + 1)
        case .easy: return min(maxBox, current + 2)
        }
    }

    static func interval(forBox box: Int) -> Int { intervals[max(1, min(maxBox, box)) - 1] }

    /// Replays one card's reviews in time order.
    static func state(for id: String, reviews: [ReviewEntry]) -> CardState? {
        states(from: reviews)[id]
    }

    static func states(from reviews: [ReviewEntry]) -> [String: CardState] {
        var out: [String: CardState] = [:]
        for r in reviews.enumerated().sorted(by: { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }).map({ $0.element }) {
            let box = nextBox(current: out[r.itemId]?.box ?? 0, grade: r.grade)
            let day = DayClock.day(ofTimestamp: r.at)
            out[r.itemId] = CardState(box: box, due: DayClock.add(days: interval(forBox: box), to: day), lastReviewDay: day)
        }
        return out
    }

    /// A card is New only when its id is absent from the history. The content never claims newness.
    static func isNew(id: String, history: Set<String>) -> Bool { !history.contains(id) }

    static func longTermCount(reviews: [ReviewEntry]) -> Int {
        states(from: reviews).values.filter { $0.box >= longTermBox }.count
    }

    /// Today's deck: due reviews first, then error-return cards, then cards new to the learner's history.
    /// At most 8 new cards and 25 in all.
    static func deck(today: String, sessionCards: [Card], library: [String: Card], reviews: [ReviewEntry]) -> [Card] {
        let states = states(from: reviews)
        var known = library
        for c in sessionCards { known[c.id] = c }
        let due = known.values
            .filter { c in states[c.id].map { $0.due <= today } ?? false }
            .sorted { (states[$0.id]!.due, $0.id) < (states[$1.id]!.due, $1.id) }
        var deck = due
        let used = Set(due.map(\.id))
        let fresh = sessionCards.filter { states[$0.id] == nil && !used.contains($0.id) }
        let ordered = fresh.filter { $0.purpose == "error-return" } + fresh.filter { $0.purpose != "error-return" }
        deck += ordered.prefix(newCardCap)
        return Array(deck.prefix(deckCap))
    }
}
