import SwiftUI
import UIKit

enum DeckSource: Hashable {
    case today
    case topic(String)
}

struct FlashcardsView: View {
    @EnvironmentObject var model: AppModel
    @State private var path: [DeckSource] = {
        #if DEBUG
        if LaunchOptions.current.demoStudy { return [.today] }
        #endif
        return []
    }()

    var body: some View {
        NavigationStack(path: $path) {
            TopicPickerView()
                .navigationTitle(model.course.ui.cards)
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: DeckSource.self) { StudyView(source: $0) }
        }
        .tint(Theme.pink)
    }
}

// MARK: Topic picker

struct TopicPickerView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Pick a deck").font(.display(.largeTitle)).foregroundColor(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                NavigationLink(value: DeckSource.today) { todayTile }.buttonStyle(.plain)
                ForEach(model.course.tracks, id: \.id) { t in
                    let n = model.libraryCards(for: t.id).count
                    if n > 0 {
                        NavigationLink(value: DeckSource.topic(t.id)) { topicTile(t, count: n) }.buttonStyle(.plain)
                    } else {
                        topicTile(t, count: 0)
                    }
                }
                Color.clear.frame(height: 140)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .nightScreen()
    }

    private var todayTile: some View {
        let unfinished = !model.queue.isEmpty
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.course.ui.today).font(.display(.title2)).foregroundColor(Theme.ink)
                Text(model.deckSize == 0 ? "No cards due today."
                     : (unfinished ? "\(model.queue.count) of \(model.deckSize) cards to go, in order" : "All \(model.deckSize) cards finished"))
                    .font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Image(systemName: unfinished ? "play.fill" : "checkmark.circle.fill")
                .font(.title2).foregroundColor(Theme.pink)
        }
        .tile(edge: Theme.pink, glow: unfinished)
        .accessibilityElement(children: .combine)
    }

    /// An empty topic is dimmed by colour choice, not opacity, so its text stays at 4.5:1 or better (soft 9.9, dim 5.3).
    private func topicTile(_ s: Course.Track, count: Int) -> some View {
        let empty = count == 0
        let tint = model.course.tint(s.id)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s.label).font(.display(.title3, .bold)).foregroundColor(empty ? Theme.soft : Theme.ink)
                Text(empty ? "Nothing here yet. Cards arrive as the days go." : "\(count) \(count == 1 ? "card" : "cards") already met")
                    .font(.subheadline).foregroundColor(empty ? Theme.dim : Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text("\(count)").font(.display(.title2)).foregroundColor(empty ? Theme.dim : tint)
        }
        .tile(edge: empty ? Theme.line : tint)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Study

struct StudyView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let source: DeckSource
    @State private var topic: [Card] = []
    @State private var topicTotal = 0
    @State private var againUsed: [String: Int] = [:]
    @State private var loaded = false
    @State private var pinned: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var current: Card? {
        switch source {
        case .today: return model.queue.first
        case .topic: return topic.first
        }
    }
    private var total: Int { source == .today ? model.deckSize : topicTotal }
    private var remaining: Int { source == .today ? model.queue.count : topic.count }
    private var title: String {
        switch source {
        case .today: return model.course.ui.today
        case .topic(let s): return model.course.trackLabel(s)
        }
    }
    private var tint: Color {
        if case .topic(let s) = source { return model.course.tint(s) }
        return Theme.pink
    }
    private var deckName: String {
        if case .topic(let s) = source { return s }
        return "today"
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let card = current {
                        HStack {
                            Text("\(title)").font(.display(.subheadline, .bold)).foregroundColor(tint)
                            Spacer()
                            Text("Card \(min(total, total - remaining + 1)) of \(total)")
                                .font(.subheadline).foregroundColor(Theme.soft)
                        }
                        CardView(card: card, tint: source == .today ? model.course.tint(card.track) : tint, onPin: { pinned = $0 }) { g, typed, hints in
                            grade(card, g, typed: typed, hints: hints)
                        }
                        .id(card.id)
                        .transition(.opacity)
                    } else if total == 0 {
                        finished(headline: "No cards are due today.", detail: "Cards come back on the day the schedule sets for them.")
                    } else {
                        finished(headline: "\(model.course.ui.finished) All \(total) cards are finished.", detail: "That deck is done for now.")
                    }
                    Color.clear.frame(height: 140).id("bottom")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollOnLaunch(proxy, anchor: .bottom)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if typeSize.isAccessibilitySize, let pinned { PinnedQuestion(text: pinned) }
        }
        .nightScreen()
        .keyboardDone()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if case .topic(let s) = source {
                topic = model.libraryCards(for: s)
                topicTotal = topic.count
            }
        }
    }

    private func grade(_ card: Card, _ g: Grade, typed: String?, hints: Int) {
        model.grade(card, g, typed: typed, hintsUsed: hints, deck: deckName)
        if case .topic = source {
            topic.removeAll { $0.id == card.id }
            if g == .again, againUsed[card.id, default: 0] < 2 { againUsed[card.id, default: 0] += 1; topic.append(card) }
        }
    }

    private func finished(headline: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(headline, systemImage: "checkmark.circle.fill")
                .font(.display(.title2)).foregroundColor(Theme.coco)
            Text(detail).font(.subheadline).foregroundColor(Theme.soft)
            Button("More from a topic") { dismiss(); model.tab = "flashcards" }.buttonStyle(.neon)
            Button("Back to today") { dismiss(); model.tab = "today" }.buttonStyle(.neonQuiet)
        }
        .tile(edge: Theme.coco)
    }
}

// MARK: The card

struct CardView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var speaker = Speaker.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("typeItDefault") private var typeDefault = false
    @FocusState private var typingFocused: Bool
    let card: Card
    let tint: Color
    var onPin: (String?) -> Void = { _ in }
    let onGrade: (Grade, String?, Int) -> Void

    @State private var flipped = LaunchOptions.current.demoFlip
    @State private var hintsOpen = LaunchOptions.current.demoHints
    @State private var typing = false
    @State private var typed = ""
    @State private var rot: Double = 0
    @State private var dragX: CGFloat = 0
    @State private var exitX: CGFloat = 0
    @State private var exitOpacity = 1.0
    @State private var committing = false
    @State private var appeared = false

    private var allHints: [String] { (card.hints ?? []) + [AppHint.firstLetters(of: card.back)] }

    private var typedResult: ResultKind? {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard flipped, !t.isEmpty else { return nil }
        return AnswerChecker.check(t, accept: card.acceptedAnswers)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            deck
                .offset(x: reduceMotion ? 0 : exitX + dragX)
                .rotationEffect(.degrees(reduceMotion ? 0 : Double((exitX + dragX) / 24)))
                .opacity(exitOpacity)
                .scaleEffect(reduceMotion || appeared ? 1 : 0.94)
                .offset(y: reduceMotion || appeared ? 0 : 14)
                .opacity(appeared ? 1 : 0)
                .overlay(swipeLabel)
                .simultaneousGesture(swipe)
            if flipped { gradeRow } else { frontActions }
        }
        .onChange(of: typingFocused) { f in onPin(f ? card.front : nil) }
        .onAppear {
            if typing == false { typing = typeDefault }
            #if DEBUG
            #endif
            withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.8)) { appeared = true }
        }
    }

    // MARK: Stack and faces

    private var deck: some View {
        Group { if flipped { back } else { front } }
            .id("card")
            .scrollsIntoViewWithKeyboard(id: typeSize.isAccessibilitySize ? "typeField" : "card", isFocused: typingFocused,
                                         anchor: typeSize.isAccessibilitySize ? .center : .top)
            .rotation3DEffect(.degrees(reduceMotion ? 0 : rot), axis: (0, 1, 0), perspective: 0.5)
            .background { backsOfTheStack }
    }

    /// Two tilted backs behind the top card, with the wave pattern on them.
    private var backsOfTheStack: some View {
        ZStack {
            stackBack.rotationEffect(.degrees(-4)).offset(y: 6).opacity(0.55)
            stackBack.rotationEffect(.degrees(3)).offset(y: 3).opacity(0.8)
        }
        .accessibilityHidden(true)
    }

    private var stackBack: some View {
        RoundedRectangle(cornerRadius: Theme.radiusCard).fill(Theme.raised)
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).stroke(Theme.line, lineWidth: 1))
            .overlay(WaveShape(amplitude: 8, wavelength: 56).stroke(Theme.pink.opacity(0.35), lineWidth: 2).padding(.horizontal, 6))
    }

    private func face<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 340, alignment: .topLeading)
            .background(LinearGradient(colors: [Color(hex: 0x2B1A63), Color(hex: 0x1B1040)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: Theme.radiusCard))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).stroke(tint, lineWidth: 2))
            .shadow(color: tint.opacity(0.55), radius: 12)
            .contentShape(RoundedRectangle(cornerRadius: Theme.radiusCard))
    }

    private var chips: some View {
        FlowLayout(spacing: 6, lineSpacing: 6) {
            Chip(text: model.isNew(card) ? "New" : (card.purpose == "error-return" ? "From a correction" : "Review"), color: Theme.soft)
            Chip(text: model.course.trackLabel(card.track), color: model.course.tint(card.track), filled: true, onFill: model.course.onTint(card.track))
            Chip(text: directionLabel, color: tint == Theme.pink ? Theme.pinkText : tint)
        }
    }

    /// "EN → ES" from the course's two languages.
    private var directionLabel: String {
        let target = model.course.languageCode.uppercased()
        let learner = String(model.course.learnerLanguage.split(separator: "-").first ?? "").uppercased()
        switch card.direction {
        case "from-target": return "\(target) → \(learner)"
        case "form": return "Form"
        default: return "\(learner) → \(target)"
        }
    }

    private var front: some View {
        face {
            VStack(alignment: .leading, spacing: 14) {
                chips
                Group {
                    if card.frontIsTarget { TL(card.front, font: .display(.title, .bold)) }
                    else { Text(card.front).font(.display(.title, .bold)).fixedSize(horizontal: false, vertical: true) }
                }
                .foregroundColor(Theme.ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 90)
                .padding(.vertical, 8)
                .onTapGesture { flip() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Flips the card")
                ForEach(0..<min(hintsOpen, allHints.count), id: \.self) { i in hintRow(i) }
                if typing {
                    TextField("Answer", text: $typed, axis: .vertical)
                        .textFieldStyle(NeonFieldStyle())
                        .textInputAutocapitalization(.sentences)
                        .autocorrectionDisabled()
                        .focused($typingFocused)
                        .id("typeField")
                        .tint(Theme.pink)
                        .accessibilityLabel("Type the answer")
                }
            }
        }
    }

    private func hintRow(_ i: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Hint \(i + 1)").font(.system(.caption2, design: .rounded, weight: .heavy)).textCase(.uppercase)
                .foregroundColor(Theme.sun)
            Text(allHints[i]).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.dim, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Hint \(i + 1): ") + Text(i < (card.hints?.count ?? 0) ? AppHint.spoken(allHints[i], card: card) : AttributedString(allHints[i])))
    }

    private var back: some View {
        face {
            VStack(alignment: .leading, spacing: 12) {
                chips
                if typeSize.isAccessibilitySize, card.speak == true { listenButton }
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let r = typedResult { ResultBadge(result: r == .notMatched ? .wrong : r) }
                        Group {
                            if card.backIsTarget { TL(card.back, font: .display(.title2, .bold), highlight: card.target) }
                            else { Text(card.back).font(.display(.title2, .bold)).fixedSize(horizontal: false, vertical: true) }
                        }
                        .foregroundColor(Theme.ink)
                    }
                    Spacer(minLength: 0)
                    if !typeSize.isAccessibilitySize, card.speak == true { listenButton }
                }
                if let n = speaker.notice {
                    Label(n, systemImage: "speaker.slash.fill").font(.footnote).foregroundColor(Theme.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let c = card.chain, c.count >= 2 { ChainView(steps: c) }
                if let n = card.note { Text(n).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true) }
                Spacer(minLength: 0)
                ItemActions(itemId: card.id, revisitText: card.front, track: card.track)
            }
        }
    }

    private var listenButton: some View {
        Button { Speaker.shared.say(card.spokenText) } label: {
            VStack(spacing: 2) {
                Image(systemName: "speaker.wave.2.fill").font(.title3)
                Text("listen").font(.system(.caption2, design: .rounded, weight: .bold))
            }
            .foregroundColor(Theme.cyan)
            .frame(minWidth: 44, minHeight: 44)
            .padding(4)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cyan, lineWidth: 1.5))
        }
        .accessibilityLabel("Listen")
    }

    // MARK: Controls

    private var frontActions: some View {
        VStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { hintButton; typeButton; flipButton }
                VStack(spacing: 8) { hintButton; typeButton; flipButton }
            }
            Text("Tap the card to flip it. Hints do not lower the grade.").font(.footnote).foregroundColor(Theme.dim)
        }
    }

    private var hintButton: some View {
        Button { if hintsOpen < allHints.count { hintsOpen += 1 } } label: {
            Label(hintsOpen == 0 ? "Hint" : "Hint \(min(hintsOpen + 1, allHints.count))", systemImage: "lightbulb").lineLimit(1).fixedSize()
        }
        .buttonStyle(.neon(.outline(Theme.sun), compact: true))
        .disabled(hintsOpen >= allHints.count)
        .opacity(hintsOpen >= allHints.count ? 0.5 : 1)
        .accessibilityHint("Shows the next hint. \(allHints.count - hintsOpen) left")
    }

    private var typeButton: some View {
        Button { typing.toggle(); if typing { typingFocused = true } else { typed = "" } } label: {
            Label("Type it", systemImage: "keyboard").lineLimit(1).fixedSize()
        }
        .buttonStyle(.neon(.outline(Theme.cyan), compact: true))
    }

    private var flipButton: some View {
        Button { flip() } label: { Label("Flip", systemImage: "arrow.triangle.2.circlepath").lineLimit(1).fixedSize() }
            .buttonStyle(.neon(.primary, compact: true))
            .accessibilityLabel("Flip the card")
    }

    private var gradeRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How did that go?").font(.subheadline).foregroundColor(Theme.soft)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { ForEach(Grade.allCases, id: \.self) { gradeButton($0, oneLine: true) } }
                VStack(spacing: 8) {
                    HStack(spacing: 8) { gradeButton(.again, oneLine: false); gradeButton(.hard, oneLine: false) }
                    HStack(spacing: 8) { gradeButton(.good, oneLine: false); gradeButton(.easy, oneLine: false) }
                }
            }
        }
    }

    private func gradeButton(_ g: Grade, oneLine: Bool) -> some View {
        Button { commit(g) } label: {
            Group { if oneLine { Text(label(g)).lineLimit(1).fixedSize() } else { Text(label(g)) } }
        }
        .buttonStyle(.neon(kind(g), compact: true))
        .accessibilityLabel(Text(label(g)))
        .accessibilityHint(hint(g))
    }

    private func label(_ g: Grade) -> String {
        switch g {
        case .again: return "Again"
        case .hard: return "Hard"
        case .good: return "Good"
        case .easy: return "Easy"
        }
    }

    private func kind(_ g: Grade) -> NeonButtonStyle.Kind {
        switch g {
        case .again: return .outline(Theme.orange)
        case .hard: return .outline(Theme.sun)
        case .good: return .fill(Theme.coco, Theme.onCoco)
        case .easy: return .outline(Theme.cyan)
        }
    }

    private func hint(_ g: Grade) -> String {
        switch g {
        case .again: return "Back to the first box, shown again this session"
        case .hard: return "Stays in the same box"
        case .good: return "Moves up one box"
        case .easy: return "Moves up two boxes"
        }
    }

    // MARK: Actions

    /// A 3D turn about the vertical axis (about 0.35s): edge-on at the half-way point, where the face changes.
    /// With Reduce Motion on it is a cross-fade instead.
    private func flip() {
        guard !flipped else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Keyboard.hide()
        if reduceMotion {
            withAnimation(.easeInOut(duration: 0.2)) { flipped = true }
            return
        }
        withAnimation(.easeIn(duration: 0.17)) { rot = 90 }
        Task {
            try? await Task.sleep(nanoseconds: 170_000_000)
            flipped = true
            rot = -90
            withAnimation(.easeOut(duration: 0.18)) { rot = 0 }
        }
    }

    private func commit(_ g: Grade) {
        guard !committing else { return }
        committing = true
        if g == .good || g == .easy { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        typeDefault = !t.isEmpty
        let dir: CGFloat = (g == .again || g == .hard) ? -1 : 1
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .easeIn(duration: 0.22)) {
            exitX = reduceMotion ? 0 : dir * 520
            exitOpacity = 0
        }
        let hints = hintsOpen
        let typedOut = t.isEmpty ? nil : t
        Task {
            try? await Task.sleep(nanoseconds: reduceMotion ? 160_000_000 : 230_000_000)
            onGrade(g, typedOut, hints)
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { v in
                guard flipped, !committing, abs(v.translation.width) > abs(v.translation.height) * 1.2 else { return }
                dragX = v.translation.width
            }
            .onEnded { v in
                guard flipped, !committing else { dragX = 0; return }
                let w = v.translation.width
                if w < -90 { exitX = dragX; dragX = 0; commit(.again) }
                else if w > 90 { exitX = dragX; dragX = 0; commit(.good) }
                else { withAnimation(.spring()) { dragX = 0 } }
            }
    }

    @ViewBuilder private var swipeLabel: some View {
        if flipped, abs(dragX) > 30 {
            Text(dragX < 0 ? "Again" : "Good")
                .font(.display(.title3))
                .foregroundColor(dragX < 0 ? Theme.orange : Theme.coco)
                .padding(10).background(Theme.night.opacity(0.85), in: Capsule())
                .accessibilityHidden(true)
        }
    }
}
