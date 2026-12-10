import Foundation

enum AnswerChecker {
    /// Trim, collapse spaces, ignore case and opening or closing punctuation (including ¿ and ¡). Accents are kept.
    static func normalize(_ text: String) -> String {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        t = t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        t = t.lowercased()
        while let last = t.last, ".?!,;:…".contains(last) { t.removeLast() }
        while let first = t.first, "¿¡".contains(first) { t.removeFirst() }
        return t.trimmingCharacters(in: .whitespaces)
    }

    /// Lowercase with accents removed.
    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Lang.locale)
    }

    /// right; right, accent missing; or not matched (the nightly agent corrects those).
    static func check(_ response: String, accept: [String]) -> ResultKind {
        let r = normalize(response)
        guard !r.isEmpty else { return .notMatched }
        let accepted = accept.map(normalize)
        if accepted.contains(r) { return .right }
        let rf = fold(r)
        if accepted.contains(where: { fold($0) == rf }) { return .rightAccentMissing }
        return .notMatched
    }
}
