import SwiftUI

struct ActivitiesView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            Group {
                if LaunchOptions.current.demoAnswer != nil,
                   let a = model.session.activities.first(where: { $0.type == (LaunchOptions.current.demoActivity ?? "choose") }) {
                    ActivityRunnerView(activity: a)
                } else {
                    ActivitiesListView()
                }
            }
            .navigationTitle(model.course.ui.activities)
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(Theme.pink)
    }
}

struct ActivitiesListView: View {
    @EnvironmentObject var model: AppModel

    private func tint(_ a: Activity) -> Color {
        switch a.type {
        case "choose": return Theme.cyan
        case "rewrite": return Theme.violet
        default: return Theme.coco
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(model.course.ui.activities).font(.display(.largeTitle)).foregroundColor(Theme.ink).accessibilityAddTraits(.isHeader)
                if model.session.activities.isEmpty {
                    Text("No activities in today's session.").foregroundColor(Theme.soft)
                }
                ForEach(model.session.activities) { a in
                    NavigationLink { ActivityRunnerView(activity: a) } label: {
                        let graded = a.items.filter(\.isGraded)
                        let answered = graded.filter { model.response(for: $0.id) != nil }.count
                        let finished = answered == graded.count
                        VStack(alignment: .leading, spacing: 6) {
                            Text(a.title).font(.display(.title3, .bold)).foregroundColor(Theme.ink)
                            Text(a.instructions).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
                            Label(finished ? "Finished" : "\(answered) of \(graded.count) answered",
                                  systemImage: finished ? "checkmark.circle.fill" : "circle")
                                .font(.subheadline.weight(.semibold)).foregroundColor(finished ? Theme.coco : tint(a))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .tile(edge: tint(a))
                        .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.plain)
                }
                Color.clear.frame(height: 140).id("bottom")
            }
            .padding(16)
        }
        .nightScreen()
    }
}

/// A stem with its blank drawn as a pink underline.
func stemText(_ stem: String, fill: String? = nil) -> AttributedString {
    var out = AttributedString()
    let parts = stem.components(separatedBy: "___")
    for (i, part) in parts.enumerated() {
        var a = AttributedString(part)
        a.languageIdentifier = Lang.target
        out += a
        if i < parts.count - 1 {
            // The blank is drawn as a run of low bars in pink: a pink underline that survives any font.
            var blank = AttributedString(fill ?? "\u{2581}\u{2581}\u{2581}\u{2581}\u{2581}")
            blank.foregroundColor = Theme.pink
            out += blank
        }
    }
    return out
}

struct ActivityRunnerView: View {
    @EnvironmentObject var model: AppModel
    let activity: Activity
    @State private var index: Int?
    @State private var pinned: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var items: [ActivityItem] { activity.items }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let graded = items.filter(\.isGraded)
                    let answered = graded.filter { model.response(for: $0.id) != nil }.count
                    ProgressLine(fraction: graded.isEmpty ? 1 : Double(answered) / Double(graded.count))
                    Text(activity.title).font(.display(.title2)).foregroundColor(Theme.ink)
                    Text(activity.instructions).font(.subheadline).foregroundColor(Theme.soft)
                    if let ctx = activity.context { TL(ctx, font: .footnote).foregroundColor(Theme.dim) }
                    let i = index ?? 0
                    if i < items.count {
                        if items[i].isGraded {
                            let k = items[..<i].filter(\.isGraded).count + 1
                            Text("Item \(k) of \(graded.count)").font(.display(.subheadline, .bold)).foregroundColor(Theme.cyan)
                        } else {
                            Text("Message for context, not counted").font(.display(.subheadline, .bold)).foregroundColor(Theme.cyan)
                        }
                        if activity.type == "dialogue" { earlier(upTo: i) }
                        ItemView(activity: activity, item: items[i], isLast: i == items.count - 1, onPin: { pinned = $0 }) { index = i + 1 }
                            .id(items[i].id)
                    } else {
                        Label("All items in this activity are finished.", systemImage: "checkmark.circle.fill")
                            .font(.display(.headline, .bold)).foregroundColor(Theme.coco)
                    }
                    Color.clear.frame(height: 140).id("bottom")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollOnLaunch(proxy, anchor: .bottom)
            .scrollDismissesKeyboard(.interactively)
            .navigationBarTitleDisplayMode(.inline)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if typeSize.isAccessibilitySize, let pinned { PinnedQuestion(text: pinned) }
        }
        .nightScreen()
        .keyboardDone()
        .onAppear { if index == nil { index = min(firstOpen, items.count) } }
    }

    /// The lines already said in a dialogue, as chat bubbles above the current one.
    private func earlier(upTo i: Int) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(items[..<i].enumerated()), id: \.offset) { _, it in
                ChatBubble(speaker: it.speaker, text: stemText(it.stem ?? "", fill: it.isGraded ? model.response(for: it.id)?.response : nil),
                           mine: it.isGraded)
            }
        }
    }

    private var firstOpen: Int {
        items.firstIndex { $0.isGraded && model.response(for: $0.id) == nil } ?? items.count
    }
}

struct ProgressLine: View {
    let fraction: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.line)
                Capsule().fill(Theme.pink).frame(width: g.size.width * max(0, min(1, fraction)))
            }
        }
        .frame(height: 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(fraction * 100)) percent")
    }
}

/// The other speaker sits left on `surface`; her own line sits right with a pink edge.
struct ChatBubble: View {
    let speaker: String?
    let text: AttributedString
    let mine: Bool
    var body: some View {
        HStack {
            if mine { Spacer(minLength: 32) }
            VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
                if let s = speaker { Text(s).font(.caption.weight(.semibold)).foregroundColor(Theme.dim) }
                Text(text).font(.display(.body, .semibold)).foregroundColor(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(\.locale, Lang.locale)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(mine ? Theme.pink : Theme.line, lineWidth: mine ? 2 : 1))
            }
            if !mine { Spacer(minLength: 32) }
        }
    }
}

struct ItemView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dynamicTypeSize) private var typeSize
    let activity: Activity
    let item: ActivityItem
    let isLast: Bool
    var onPin: (String?) -> Void = { _ in }
    let next: () -> Void

    @State private var typed = ""
    @State private var picked: String?
    @State private var result: ResultKind?
    @State private var demoDone = false
    @State private var fieldFocused = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { TrackTag(text: model.course.trackLabel(item.track), color: model.course.tint(item.track)) }
            switch activity.type {
            case "choose": chooseBody
            case "rewrite": rewriteBody
            default: dialogueBody
            }
            if let r = result { resultBody(r) }
        }
        .id("itemblock")
        .scrollsIntoViewWithKeyboard(id: typeSize.isAccessibilitySize ? "fieldInput" : "itemblock", isFocused: fieldFocused,
                                     anchor: typeSize.isAccessibilitySize ? .center : .top)
        .onAppear { demo() }
    }

    /// The question as one short text, for the pinned copy above the keyboard.
    private var pinText: String {
        switch activity.type {
        case "rewrite": return "\(item.source ?? "")  (start with: \(item.trigger ?? ""))"
        default: return (item.stem ?? "").replacingOccurrences(of: "___", with: "____") + (item.lemma.map { "  (\($0))" } ?? "")
        }
    }

    // MARK: Question bodies (never show the answer)

    private func stem(_ s: String) -> some View {
        Text(stemText(s)).font(.display(.title2, .bold)).foregroundColor(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.locale, Lang.locale)
    }

    private var chooseBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            stem(item.stem ?? "")
            VStack(spacing: 10) { ForEach(item.options ?? [], id: \.self) { o in optionRow(o) } }.id("options")
            if result == nil {
                Button("Check") { if let p = picked { result = model.submit(item: item, response: p) } }
                    .buttonStyle(.neon).disabled(picked == nil).opacity(picked == nil ? 0.5 : 1)
            }
        }
    }

    private func optionRow(_ o: String) -> some View {
        let isRight = result != nil && o == item.answer
        let isWrongPick = result != nil && picked == o && o != item.answer
        let edge: Color = isRight ? Theme.coco : (isWrongPick ? Theme.orange : (picked == o ? Theme.pink : Theme.line))
        return Button {
            if result == nil { picked = o }
        } label: {
            optionContent(o, isRight: isRight, isWrongPick: isWrongPick)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 12)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(edge, lineWidth: (isRight || isWrongPick || picked == o) ? 2 : 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked == o ? .isSelected : [])
    }

    /// At accessibility sizes the Right / Wrong word moves under the option, so neither breaks mid-word.
    @ViewBuilder private func optionContent(_ o: String, isRight: Bool, isWrongPick: Bool) -> some View {
        let radio = Image(systemName: picked == o && result == nil ? "largecircle.fill.circle" : "circle")
            .foregroundColor(picked == o ? Theme.pink : Theme.dim)
        let verdict = Group {
            if isRight { Label("Right", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.bold)).foregroundColor(Theme.coco) }
            if isWrongPick { Label("Wrong", systemImage: "xmark.octagon.fill").font(.subheadline.weight(.bold)).foregroundColor(Theme.orange) }
        }
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) { radio; TL(o, font: .display(.body, .semibold)).foregroundColor(Theme.ink) }
                verdict
            }
            .padding(.vertical, 8)
        } else {
            HStack(spacing: 10) {
                radio
                TL(o, font: .display(.body, .semibold)).foregroundColor(Theme.ink)
                Spacer(minLength: 0)
                verdict
            }
        }
    }

    private var rewriteBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rewrite this sentence:").font(.subheadline).foregroundColor(Theme.soft)
            TL(item.source ?? "", font: .display(.title2, .bold)).foregroundColor(Theme.ink)
            HStack(alignment: .top, spacing: 6) {
                Text("Start with:").font(.subheadline).foregroundColor(Theme.soft)
                TL(item.trigger ?? "", font: .display(.subheadline, .bold)).foregroundColor(Theme.pink)
            }
            answerField(prompt: "Type the whole new sentence")
        }
    }

    private var dialogueBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            ChatBubble(speaker: item.speaker, text: stemText(item.stem ?? ""), mine: item.isGraded)
            if let l = item.lemma { Text("(\(l))").font(.subheadline).foregroundColor(Theme.soft) }
            if item.isGraded { answerField(prompt: "Type the missing word") }
            else { Button(isLast ? "Finish" : "Next", action: next).buttonStyle(.neon) }
        }
    }

    private func answerField(prompt: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if result == nil {
                LabeledField(label: prompt, text: $typed, onFocus: { fieldFocused = $0; onPin($0 ? pinText : nil) })
                Button("Check") { result = model.submit(item: item, response: typed) }
                    .buttonStyle(.neon)
                    .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(typed.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
            } else {
                Text("Answer given: \(typed)").font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: After answering: the "Why" panel

    private func resultBody(_ r: ResultKind) -> some View {
        let edge: Color = r.countsAsRight ? Theme.coco : (r == .notMatched ? Theme.cyan : Theme.orange)
        return VStack(alignment: .leading, spacing: 10) {
            ResultBadge(result: r)
            if !r.countsAsRight, let a = item.answer ?? item.accept?.first, r != .notMatched || item.accept != nil {
                HStack(alignment: .top, spacing: 4) {
                    Text(item.answer != nil ? "Answer:" : "One accepted answer:").font(.subheadline).foregroundColor(Theme.soft)
                    TL(a, font: .display(.subheadline, .bold)).foregroundColor(Theme.ink)
                }
            }
            if r == .notMatched {
                Text("Not matched. The nightly agent checks this one and the verdict arrives tomorrow.")
                    .font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            if item.explanation != nil || item.chain != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Why").font(.system(.caption, design: .rounded, weight: .heavy)).textCase(.uppercase).tracking(1).foregroundColor(Theme.sun)
                    if let e = item.explanation { Text(e).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true) }
                    if let c = item.chain, c.count >= 2 { ChainView(steps: c) }
                }
            }
            ItemActions(itemId: item.id, revisitText: item.stem ?? item.source ?? activity.title, track: item.track)
            Button(isLast ? "Finish" : "Next item", action: next).buttonStyle(.neon)
        }
        .tile(edge: edge)
        .id("result")
    }

    private func demo() {
        guard !demoDone, let mode = LaunchOptions.current.demoAnswer, mode != "none", result == nil else { return }
        demoDone = true
        guard item.isGraded else { return }
        if activity.type == "choose" {
            let wrong = (item.options ?? []).first { $0 != item.answer } ?? ""
            picked = mode == "wrong" ? wrong : item.answer
            result = model.submit(item: item, response: picked ?? "")
        } else {
            let first = item.accept?.first ?? ""
            switch mode {
            case "wrong": typed = "xyz"
            case "accent": typed = AnswerChecker.fold(first)
            default: typed = first
            }
            result = model.submit(item: item, response: typed)
        }
    }
}
