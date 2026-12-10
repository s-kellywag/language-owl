import Foundation

/// Re-checks the schema rules the app can judge on load (R1, R3, R4, R5, R10). A broken session is refused;
/// a broken item is hidden and logged for the nightly agent, so a bad item fails safe.
struct ValidationReport: Equatable {
    var sessionProblems: [String] = []
    var hiddenIds: Set<String> = []
    var hiddenGrammarNote = false
    var log: [String] = []

    var isRefused: Bool { !sessionProblems.isEmpty }
    var isClean: Bool { sessionProblems.isEmpty && hiddenIds.isEmpty && !hiddenGrammarNote }
}

enum SessionValidator {
    /// Lowercase, accents removed.
    static func norm(_ s: String) -> String { AnswerChecker.fold(s) }

    /// Whole-word match, case- and accent-insensitive.
    static func hasWord(_ needle: String, in hay: String) -> Bool {
        let n = norm(needle).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return false }
        let pattern = "(?<![\\p{L}\\p{N}_])" + NSRegularExpression.escapedPattern(for: n) + "(?![\\p{L}\\p{N}_])"
        return norm(hay).range(of: pattern, options: .regularExpression) != nil
    }

    private static func stripFinal(_ s: String) -> String {
        var t = s
        while let l = t.last, ".?!".contains(l) { t.removeLast() }
        return t
    }

    static func validate(_ s: Session) -> ValidationReport {
        var rep = ValidationReport()
        let items = s.activities.flatMap(\.items)

        if s.schemaVersion != 2 || s.kind != "session" { rep.sessionProblems.append("not a version 2 session file") }
        // R4
        if s.blocks.map(\.minutes).reduce(0, +) != s.targetMinutes {
            rep.sessionProblems.append("R4: block minutes do not add up to targetMinutes")
        }
        // R3
        let ids = s.flashcards.map(\.id) + s.activities.map(\.id) + s.journal.map(\.id)
        let refs = s.blocks.flatMap(\.refs)
        if ids.sorted() != refs.sorted() {
            rep.sessionProblems.append("R3: blocks and items differ")
        }
        guard !rep.isRefused else {
            rep.log = rep.sessionProblems
            return rep
        }

        func hide(_ id: String, _ why: String) {
            rep.hiddenIds.insert(id)
            rep.log.append("\(id): \(why)")
        }

        // R1 and R5
        for c in s.flashcards {
            let front = norm(c.front)
            for ans in c.acceptedAnswers where front.contains(norm(stripFinal(ans))) {
                hide(c.id, "R1 front contains its answer")
                break
            }
        }
        for i in items {
            if let a = i.answer {
                let opts = i.options ?? []
                if !opts.contains(a) { hide(i.id, "R5 answer is not an option") }
                if Set(opts).count != opts.count { hide(i.id, "R5 repeats an option") }
            }
            let body = (i.stem ?? "") + " " + (i.source ?? "")
            var shown = (i.accept ?? [])
            if let a = i.answer { shown.append(a) }
            for ans in shown where hasWord(stripFinal(ans), in: body) {
                // The base verb in brackets is the one allowed hint.
                if let l = i.lemma, norm(l) == norm(stripFinal(ans)) { continue }
                hide(i.id, "R1 stem shows an answer")
                break
            }
        }

        // R10
        var targets: [(owner: String, target: String)] = s.flashcards.compactMap { c in
            c.target.isEmpty ? nil : (c.id, c.target)
        }
        for i in items where i.isGraded {
            if let t = i.target, !t.isEmpty { targets.append((i.id, t)) } else { hide(i.id, "R10 graded item has no target") }
        }
        var seen = Set<String>()
        for t in targets {
            if !seen.insert(norm(t.target)).inserted { hide(t.owner, "R10 target tested more than once") }
        }
        var texts: [(String, String)] = [("grammarNote", s.grammarNote ?? "")]
        for c in s.flashcards {
            for t in [c.front, c.back, c.note ?? ""] + (c.alsoAccepted ?? []) + (c.hints ?? []) { texts.append((c.id, t)) }
        }
        for a in s.activities {
            texts.append((a.id, a.context ?? ""))
            for i in a.items {
                for t in [i.stem ?? "", i.source ?? "", i.explanation ?? "", i.trigger ?? ""] + (i.options ?? []) { texts.append((i.id, t)) }
            }
        }
        for j in s.journal { texts.append((j.id, j.prompt)) }
        for t in targets {
            for (other, text) in texts where other != t.owner && !text.isEmpty && hasWord(t.target, in: text) {
                if other == "grammarNote" {
                    rep.hiddenGrammarNote = true
                    rep.log.append("grammarNote shows target '\(t.target)'")
                } else {
                    hide(other, "R10 shows target '\(t.target)' of \(t.owner)")
                }
            }
        }
        return rep
    }

    /// R12: a hint never contains its own card's target, back or an accepted answer. An offending hint is dropped
    /// here, and the app's own first-letters hint is built from the back, so it never shows a word.
    static func safeHints(_ c: Card) -> [String]? {
        let bad = [c.target] + c.acceptedAnswers.map(stripFinal)
        let kept = (c.hints ?? []).filter { h in !bad.contains { hasWord($0, in: h) } }
        return kept.isEmpty ? nil : kept
    }

    /// The session with refused items removed. Blocks keep their ids; the views skip what is gone.
    static func filtered(_ s: Session, _ rep: ValidationReport) -> Session {
        var out = s
        out.flashcards = s.flashcards.filter { !rep.hiddenIds.contains($0.id) }.map { c in
            var c = c
            c.hints = safeHints(c)
            return c
        }
        out.activities = s.activities.compactMap { a in
            var a = a
            a.items = a.items.filter { !rep.hiddenIds.contains($0.id) }
            return a.items.isEmpty || rep.hiddenIds.contains(a.id) ? nil : a
        }
        out.journal = s.journal.filter { !rep.hiddenIds.contains($0.id) }
        if rep.hiddenGrammarNote { out.grammarNote = nil }
        return out
    }
}
