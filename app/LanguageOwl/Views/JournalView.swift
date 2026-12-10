import SwiftUI

struct JournalView: View {
    @EnvironmentObject var model: AppModel
    var embedded = false
    @State private var barInfo: String?

    var body: some View {
        if embedded { content } else { NavigationStack { content.navigationTitle(model.course.ui.journal).navigationBarTitleDisplayMode(.inline) }.tint(Theme.pink) }
    }

    private var pastDays: [String] {
        let days = Set(model.answers.values.filter { a in a.sessionDate < model.today && a.journal.contains { !$0.text.isEmpty } }.map(\.sessionDate))
        return days.sorted(by: >)
    }

    private var content: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let p = model.activePrompt {
                        PromptEditor(prompt: p, barInfo: $barInfo).id(p.id)
                    } else {
                        Text("No journal prompt in today's session.").foregroundColor(Theme.soft)
                    }
                    Toggle("I had a class today", isOn: Binding(get: { model.classToday }, set: { model.setClass($0) }))
                        .tint(Theme.pink).foregroundColor(Theme.ink).frame(minHeight: 44)
                    Text("Past entries").font(.display(.title3, .bold)).foregroundColor(Theme.ink).accessibilityAddTraits(.isHeader).id("past")
                    if pastDays.isEmpty {
                        Text("No journal entries yet. Entries and their corrections appear here by date.")
                            .font(.subheadline).foregroundColor(Theme.soft)
                    }
                    ForEach(pastDays, id: \.self) { d in PastEntry(day: d) }
                    Color.clear.frame(height: 140).id("bottom")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollOnLaunch(proxy, anchor: .top)
            .scrollDismissesKeyboard(.interactively)
        }
        .nightScreen()
        .keyboardDone(barInfo)
    }
}

struct PromptEditor: View {
    @EnvironmentObject var model: AppModel
    let prompt: JournalPrompt
    @Binding var barInfo: String?
    @State private var text = ""
    @State private var showEnglish = LaunchOptions.current.demoEnglish
    @State private var saveTask: Task<Void, Never>?
    @FocusState private var focused: Bool

    private var info: String { "\(words) \(words == 1 ? "word" : "words") · Saved" }
    private var words: Int { text.split { $0.isWhitespace || $0.isNewline }.count }

    var body: some View {
        ScrollViewReader { proxy in editor(proxy) }
    }

    private func editor(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TrackTag(text: prompt.isAfterClass ? "After class" : (prompt.track.map { model.course.trackLabel($0) } ?? "Daily prompt"),
                     color: prompt.track.map { model.course.tint($0) } ?? Theme.cyan)
            TL(prompt.prompt, font: .display(.title3, .bold)).foregroundColor(Theme.ink)
                .tile(edge: prompt.track.map { model.course.tint($0) } ?? Theme.cyan)
            Button { showEnglish.toggle() } label: {
                Label(showEnglish ? "Hide the translation" : "Show the translation", systemImage: showEnglish ? "chevron.up" : "chevron.down")
                    .font(.display(.subheadline, .bold)).foregroundColor(Theme.cyan).frame(minHeight: 44)
            }
            if showEnglish { Text(prompt.promptGloss).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true) }
            if let l = prompt.suggestedLength { Text("Suggested length: \(l). No minimum.").font(.footnote).foregroundColor(Theme.dim) }
            TextEditor(text: $text)
                .focused($focused)
                .scrollContentBackground(.hidden)
                .foregroundColor(Theme.ink)
                .font(.system(.body, design: .rounded))
                .tint(Theme.pink)
                .frame(minHeight: 280)
                .padding(10)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(focused ? Theme.pink : Theme.line, lineWidth: 1.5))
                .id("editor")
                .accessibilityLabel("Journal text")
                .onChange(of: focused) { f in
                    if f { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { withAnimation { proxy.scrollTo("editor", anchor: .top) } } }
                }
                .onChange(of: text) { t in scheduleSave(t); barInfo = info }
            Text("\(words) \(words == 1 ? "word" : "words"). " + (text.isEmpty ? "Saved on this phone as it is written." : "Saved on this phone."))
                .font(.footnote).foregroundColor(Theme.dim)
        }
        .onAppear {
            barInfo = info
            text = model.journalText(for: prompt.id)
            #if DEBUG
            if let demo = LaunchOptions.current.demoJournalText, text.isEmpty { text = demo }
            #endif
        }
    }

    private func scheduleSave(_ t: String) {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            if !Task.isCancelled { model.saveJournal(promptId: prompt.id, text: t) }
        }
    }
}

struct PastEntry: View {
    @EnvironmentObject var model: AppModel
    let day: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(DayClock.display(day)).font(.display(.headline, .bold)).foregroundColor(Theme.ink)
            ForEach(model.answers[day]?.journal ?? [], id: \.promptId) { e in
                if !e.text.isEmpty {
                    Text("Text written").font(.caption.weight(.semibold)).foregroundColor(Theme.dim)
                    TL(e.text).foregroundColor(Theme.ink)
                    if let c = model.corrections[day]?.journal.first(where: { $0.promptId == e.promptId }) {
                        Label("Agent corrections", systemImage: "pencil.and.list.clipboard").font(.caption.weight(.semibold)).foregroundColor(Theme.cyan)
                        Text("Corrected text").font(.caption.weight(.semibold)).foregroundColor(Theme.dim)
                        TL(c.corrected).foregroundColor(Theme.ink)
                        ForEach(Array(c.fixes.enumerated()), id: \.offset) { _, f in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .top, spacing: 4) {
                                    TL(f.wrong, font: .subheadline).foregroundColor(Theme.orange)
                                    Text("becomes").font(.subheadline).foregroundColor(Theme.soft)
                                    TL(f.right, font: .subheadline.weight(.semibold)).foregroundColor(Theme.coco)
                                }
                                Text(f.reason).font(.footnote).foregroundColor(Theme.soft)
                            }
                        }
                        if let p = c.praise { Text(p).font(.footnote).foregroundColor(Theme.soft) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tile()
    }
}
