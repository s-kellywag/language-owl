import SwiftUI
import AVFoundation
import UIKit

/// Text in the course's target language, tagged with that language so VoiceOver reads it with a matching voice.
struct TL: View {
    let text: String
    var font: Font = .body
    var highlight: String?
    init(_ text: String, font: Font = .body, highlight: String? = nil) {
        self.text = text; self.font = font; self.highlight = highlight
    }

    var body: some View {
        Text(TL.attributed(text, highlight: highlight))
            .font(font)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.locale, Lang.locale)
    }

    /// The text with its language set to the course's, which is what VoiceOver uses to pick a voice.
    /// `highlight` picks out the first whole match (accent- and case-insensitive) in the form-being-learned colour.
    static func attributed(_ text: String, highlight: String? = nil) -> AttributedString {
        var a = AttributedString(text)
        a.languageIdentifier = Lang.target
        if let h = highlight, !h.isEmpty,
           let r = text.range(of: h, options: [.caseInsensitive, .diacriticInsensitive]),
           let ar = AttributedString.Index(r.lowerBound, within: a), let br = AttributedString.Index(r.upperBound, within: a) {
            a[ar..<br].foregroundColor = Theme.sun
        }
        return a
    }
}

extension View {
    /// Debug-only: scroll to a marked section on launch (for screenshots). Does nothing in release builds.
    func scrollOnLaunch(_ proxy: ScrollViewProxy, anchor: UnitPoint = .center) -> some View {
        onAppear {
            #if DEBUG
            if let t = LaunchOptions.current.scrollTo {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { proxy.scrollTo(t, anchor: t == "bottom" ? .bottom : anchor) }
            }
            #endif
        }
    }
}

/// Right and wrong are always an icon plus a word, never a color alone.
struct ResultBadge: View {
    let result: ResultKind

    private var spec: (icon: String, word: String, color: Color) {
        switch result {
        case .right: return ("checkmark.circle.fill", "Right", Theme.coco)
        case .rightAccentMissing: return ("exclamationmark.circle.fill", "Right, accent missing", Theme.sun)
        case .wrong: return ("xmark.octagon.fill", "Wrong", Theme.orange)
        case .notMatched: return ("moon.zzz.fill", "Checked tonight", Theme.cyan)
        }
    }

    var body: some View {
        Label {
            Text(spec.word).font(.system(.headline, design: .rounded, weight: .heavy)).foregroundColor(spec.color)
        } icon: {
            Image(systemName: spec.icon).foregroundColor(spec.color)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The steps to a form, drawn with arrows and the last step picked out in `sun`.
struct ChainView: View {
    let steps: [String]
    var body: some View {
        FlowLayout(spacing: 6, lineSpacing: 6) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 6) {
                    TL(s, font: .system(.subheadline, design: .rounded, weight: i == steps.count - 1 ? .heavy : .semibold))
                        .foregroundColor(i == steps.count - 1 ? Theme.sun : Theme.soft)
                    if i < steps.count - 1 { Image(systemName: "arrow.right").font(.caption.weight(.bold)).foregroundColor(Theme.dim) }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Steps: " + steps.joined(separator: ", then "))
    }
}

/// "sounds off?" and "revisit" on a card back or an answered item.
struct ItemActions: View {
    @EnvironmentObject var model: AppModel
    let itemId: String
    let revisitText: String
    let track: String?
    @State private var flagging = false
    @State private var comment = ""
    @State private var flagged = false
    @State private var revisited = false

    private var flagButton: some View {
        Button { flagging = true } label: {
            Label("sounds off?", systemImage: "flag").font(.footnote.weight(.semibold)).lineLimit(1).fixedSize()
        }
        .buttonStyle(.neon(.outline(Theme.soft), compact: true))
        .disabled(flagged || model.isFlagged(itemId))
    }

    private var revisitButton: some View {
        Button {
            model.addCapture(kind: .revisit, text: revisitText, track: track, itemId: itemId)
            revisited = true
        } label: {
            Label("revisit", systemImage: "arrow.counterclockwise").font(.footnote.weight(.semibold)).lineLimit(1).fixedSize()
        }
        .buttonStyle(.neon(.outline(Theme.soft), compact: true))
        .disabled(revisited)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { flagButton; revisitButton }
                VStack(spacing: 8) { flagButton; revisitButton }
            }
            if flagged || model.isFlagged(itemId) {
                Text("Flagged. It will be looked at tonight.").font(.footnote).foregroundColor(Theme.coco)
            }
            if revisited { Text("Saved to notes for tonight.").font(.footnote).foregroundColor(Theme.coco) }
        }
        .alert("Sounds off?", isPresented: $flagging) {
            TextField("One line, optional", text: $comment)
            Button("Flag") { model.flag(itemId: itemId, comment: comment); flagged = true; comment = "" }
            Button("Cancel", role: .cancel) { comment = "" }
        } message: { Text("It goes back with the day's answers and the nightly agent fixes or removes it.") }
    }
}

/// At the largest text sizes the question can scroll out of sight while the keyboard is up. This compact copy, in
/// a fixed size, stays above the field so the question and the field are on screen together.
struct PinnedQuestion: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundColor(Theme.ink)
            .lineLimit(4)
            .fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Theme.raised)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
            .accessibilityHidden(true)
    }
}

// MARK: Speaker

/// Reads the target language aloud with the course's voice (course.ttsVoice). The audio session is set to playback
/// first, so the ring/silent switch does not mute it; if no voice for the language is installed, or speech does not
/// start, the screen says so instead of failing silently.
///
/// No public API reads the voice picked in iOS Settings, Accessibility, Spoken Content, so the app has its own picker
/// (Settings, Voice) and stores the pick per language. With VoiceOver on, `prefersAssistiveTechnologySettings` lets
/// the learner's own voice and rate win.
@MainActor
final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    static let rate: Float = 0.45

    /// The identifier of the voice picked in Settings; nil means the system's voice for `Lang.voice`.
    var chosenVoiceId: String?

    @Published var notice: String?
    private let synth = AVSpeechSynthesizer()
    private var started = false

    override init() {
        super.init()
        synth.delegate = self
    }

    static var noVoiceNotice: String {
        "No \(languageName(Lang.voice)) voice on this phone. Settings, Accessibility, Spoken Content, Voices."
    }
    static var notStartedNotice: String {
        "The phone did not start speaking. Check the volume and that a \(languageName(Lang.voice)) voice is installed."
    }

    /// "Spanish" for es-MX, in English.
    nonisolated static func languageName(_ tag: String) -> String {
        let code = String(tag.split(separator: "-").first ?? "")
        return Locale(identifier: "en_US").localizedString(forLanguageCode: code) ?? tag
    }

    nonisolated static func makeUtterance(_ text: String, voice: AVSpeechSynthesisVoice?) -> AVSpeechUtterance {
        let u = AVSpeechUtterance(string: text)
        u.voice = voice
        u.rate = rate
        u.prefersAssistiveTechnologySettings = true
        return u
    }

    /// A voice on offer in Settings.
    nonisolated struct VoiceOption: Equatable, Identifiable {
        var id: String
        var name: String
        var language: String
        var quality: Int
        var qualityLabel: String { quality >= 3 ? "Premium" : (quality == 2 ? "Enhanced" : "Default") }
        func matchesRegion(of tag: String) -> Bool { norm(language) == norm(tag) }
    }

    nonisolated static func norm(_ tag: String) -> String { tag.replacingOccurrences(of: "_", with: "-").lowercased() }

    /// Installed voices for the language of `tag`: the exact region first, then other regions; best quality first
    /// within each, then by name.
    nonisolated static func options(from voices: [VoiceOption], for tag: String) -> [VoiceOption] {
        let code = norm(tag).split(separator: "-").first.map(String.init) ?? ""
        let same = voices.filter { norm($0.language).split(separator: "-").first.map(String.init) == code }
        return same.sorted { a, b in
            if a.matchesRegion(of: tag) != b.matchesRegion(of: tag) { return a.matchesRegion(of: tag) }
            if a.quality != b.quality { return a.quality > b.quality }
            return a.name < b.name
        }
    }

    static func installedOptions(for tag: String) -> [VoiceOption] {
        options(from: AVSpeechSynthesisVoice.speechVoices().map {
            VoiceOption(id: $0.identifier, name: $0.name, language: $0.language, quality: $0.quality.rawValue)
        }, for: tag)
    }

    /// The stored pick if that voice is still installed; otherwise nil, and the caller falls back to the system's voice.
    nonisolated static func usableVoiceId(stored: String?, installed: [String]) -> String? {
        guard let stored, installed.contains(stored) else { return nil }
        return stored
    }

    /// The picked voice when still installed, else the system voice for the course's tag, else any voice of that language.
    static func voice(chosen: String?, tag: String = Lang.voice) -> AVSpeechSynthesisVoice? {
        if let id = usableVoiceId(stored: chosen, installed: AVSpeechSynthesisVoice.speechVoices().map(\.identifier)),
           let v = AVSpeechSynthesisVoice(identifier: id) { return v }
        let code = norm(tag).split(separator: "-").first.map(String.init) ?? ""
        return AVSpeechSynthesisVoice(language: tag)
            ?? AVSpeechSynthesisVoice.speechVoices().first { norm($0.language).hasPrefix(code) }
    }

    /// `voiceId` overrides the stored pick, for the sample buttons in Settings.
    func say(_ text: String, voiceId: String? = nil) {
        notice = nil
        guard let voice = Self.voice(chosen: voiceId ?? chosenVoiceId) else { notice = Self.noVoiceNotice; return }
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try s.setActive(true)
        } catch {
            // Carry on: speech may still work, and the not-started check below reports it if not.
        }
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        started = false
        synth.speak(Self.makeUtterance(text, voice: voice))
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self, !self.started, self.notice == nil else { return }
            self.notice = Self.notStartedNotice
        }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
        Task { @MainActor in self.started = true }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in
            if !self.synth.isSpeaking { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        }
    }
}

// MARK: Grammar example highlighting

enum GrammarHighlight {
    /// In an example such as "hablar: hablo, hablé", the changed ending of each form that follows another form of the
    /// same word is picked out in `sun`. Examples that are plain sentences get no highlight.
    static func attributed(_ text: String) -> AttributedString {
        var out = AttributedString(text)
        out.languageIdentifier = Lang.target
        let chars = Array(text)
        var words: [(range: Range<Int>, text: String, afterSeparator: Bool)] = []
        var i = 0
        while i < chars.count {
            if chars[i].isLetter {
                var j = i
                while j < chars.count, chars[j].isLetter { j += 1 }
                var sep = false
                if i >= 2 { let prev = String(chars[(i - 2)..<i]); sep = prev == ", " || prev == ": " }
                words.append((i..<j, String(chars[i..<j]), sep))
                i = j
            } else { i += 1 }
        }
        for k in 1..<max(1, words.count) where words[k].afterSeparator {
            let a = Array(words[k - 1].text.lowercased()), b = Array(words[k].text.lowercased())
            var common = 0
            while common < min(a.count, b.count), a[common] == b[common] { common += 1 }
            guard common >= 2, common < b.count else { continue }
            let start = words[k].range.lowerBound + common
            let end = words[k].range.upperBound
            let lo = out.index(out.startIndex, offsetByCharacters: start), hi = out.index(out.startIndex, offsetByCharacters: end)
            out[lo..<hi].foregroundColor = Theme.sun
            out[lo..<hi].font = .system(.footnote, design: .rounded, weight: .heavy)
        }
        return out
    }

    /// Older session files have only a paragraph: one sentence per row.
    static func sentences(_ note: String) -> [String] {
        note.replacingOccurrences(of: "(?<=[.!?])\\s+(?=\\p{Lu})", with: "\n", options: .regularExpression)
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

enum AppHint {
    /// A hint's text for VoiceOver. The schema gives hints no language marker, so the text stays in the learner's
    /// language, and only words that are the card's own target-language words (its target, or words of its
    /// target-language side) are tagged with the course language. Words under three letters are left alone.
    static func spoken(_ hint: String, card: Card) -> AttributedString {
        var out = AttributedString(hint)
        var tl = Set<String>()
        func add(_ text: String) {
            for w in text.split(whereSeparator: { !$0.isLetter }) where w.count >= 3 { tl.insert(SessionValidator.norm(String(w))) }
        }
        add(card.target)
        if card.backIsTarget { add(card.back) }
        if card.frontIsTarget { add(card.front) }
        var i = hint.startIndex
        while i < hint.endIndex {
            guard hint[i].isLetter else { i = hint.index(after: i); continue }
            var j = i
            while j < hint.endIndex, hint[j].isLetter { j = hint.index(after: j) }
            if tl.contains(SessionValidator.norm(String(hint[i..<j]))),
               let a = AttributedString.Index(i, within: out), let b = AttributedString.Index(j, within: out) {
                out[a..<b].languageIdentifier = Lang.target
            }
            i = j
        }
        return out
    }

    /// The app's own last hint: the first letter of each word of the back, the rest as dots.
    /// "Llamé al cliente ayer." becomes "L•••• a• c•••••• a•••.".
    static func firstLetters(of back: String) -> String {
        back.split(separator: " ", omittingEmptySubsequences: true).map { word -> String in
            var seenFirst = false
            return String(word.map { ch -> Character in
                guard ch.isLetter || ch.isNumber else { return ch }
                if !seenFirst { seenFirst = true; return ch }
                return "•"
            })
        }.joined(separator: " ")
    }
}
