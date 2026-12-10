import SwiftUI

struct TodayView: View {
    @EnvironmentObject var model: AppModel
    @State private var showSettings = false
    @State private var showGrammar = false
    @State private var showInfo = false

    private var firstUnfinished: Session.Block? { model.session.blocks.first { !model.blockDone($0) } }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        greeting
                        WaveDivider()
                        if let c = model.latestCorrections { correctionsCard(c) }
                        streak
                        dayTiles
                        startButton
                        grammar.id("grammar")
                        reminder
                        classAndMore
                        Color.clear.frame(height: 140).id("bottom")
                    }
                    .padding(.horizontal, 16).padding(.top, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollOnLaunch(proxy, anchor: .top)
            }
            .nightScreen()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if model.session.isUnchecked {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button { showInfo = true } label: { Image(systemName: "info.circle") }
                            .accessibilityLabel("About the language here")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showInfo) { InfoSheet() }
            .sheet(isPresented: $showGrammar) {
                NavigationStack {
                    ScrollView { TL(model.session.grammarDetail ?? "", font: .body).foregroundColor(Theme.ink).padding(18) }
                        .nightScreen()
                        .navigationTitle("More grammar")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showGrammar = false } } }
                }
                .tint(Theme.pink).preferredColorScheme(.dark)
            }
        }
        .tint(Theme.pink)
    }

    // MARK: Pieces

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(DayClock.displayTarget(model.today)).font(.system(.caption, design: .rounded, weight: .bold))
                .textCase(.uppercase).tracking(1.2).foregroundColor(Theme.sun)
            Text(DayClock.greeting(model.now(), words: model.course.ui)).font(.display(.largeTitle)).foregroundColor(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(model.course.title).font(.display(.subheadline, .bold)).foregroundColor(Theme.soft)
            if model.isSample { TrackTag(text: "Sample course, day \(model.sampleDayNumber) of \(model.sampleDayCount)", color: Theme.sun) }
            else if model.isReviewOnly { TrackTag(text: "Review-only: today's session has not arrived", color: Theme.sun) }
        }
    }

    private func correctionsCard(_ c: CorrectionsFile) -> some View {
        NavigationLink { JournalView(embedded: true) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label("Corrections from \(DayClock.display(c.sessionDate))", systemImage: "pencil.and.list.clipboard")
                    .font(.display(.headline, .bold)).foregroundColor(Theme.cyan)
                let n = c.journal.flatMap(\.fixes).count
                Text(n == 0 ? "No fixes were needed in the journal entry." : "\(n) fixes in the journal entry, each with a reason. Agent corrections.")
                    .font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .tile(edge: Theme.cyan)
        }
        .buttonStyle(.plain)
    }

    private var streak: some View {
        let p = model.progress()
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(p.daysInARow)").font(.system(size: 44, weight: .heavy, design: .rounded)).foregroundColor(Theme.sun)
                .shadow(color: Theme.sun.opacity(0.7), radius: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text("days in a row").font(.display(.subheadline, .bold)).foregroundColor(Theme.ink)
                Text("\(p.minutesThisWeek) of \(p.weeklyMinutes) minutes this week").font(.footnote).foregroundColor(Theme.soft)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(p.daysLine + " " + p.minutesLine)
    }

    private func partInfo(_ p: SessionPart) -> (title: String, color: Color) {
        switch p.type {
        case "flashcards": return (model.course.ui.cards, Theme.pink)
        case "activity": return (model.course.ui.activities, Theme.cyan)
        default: return (model.course.ui.journal, Theme.coco)
        }
    }

    private var dayTiles: some View {
        VStack(spacing: 10) {
            ForEach(Array(model.parts.enumerated()), id: \.offset) { _, part in
                let info = partInfo(part)
                let done = model.partDone(part)
                NavigationLink { PartDestination(part: part) } label: {
                    HStack(spacing: 14) {
                        Ring(fraction: model.partFraction(part), color: info.color, done: done)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(info.title).font(.display(.title3, .bold)).foregroundColor(Theme.ink)
                            Text("\(part.minutes) min, \(done ? "finished" : "not finished")").font(.subheadline).foregroundColor(Theme.soft)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundColor(Theme.dim)
                    }
                    .tile(edge: nil)
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var startButton: some View {
        if let b = firstUnfinished {
            NavigationLink { BlockDestination(block: b) } label: {
                Label(model.donePartCount == 0 && model.doneBlockCount == 0 ? "Start the session" : "Resume the session", systemImage: "play.fill")
            }
            .buttonStyle(.neon)
        } else if !model.session.blocks.isEmpty {
            Label("The session is finished for today.", systemImage: "checkmark.circle.fill")
                .font(.display(.headline, .bold)).foregroundColor(Theme.coco)
        }
    }

    @ViewBuilder private var grammar: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.module?.title ?? "Today's grammar").font(.display(.title3, .bold)).foregroundColor(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            FlowLayout(spacing: 6, lineSpacing: 6) {
                ForEach(model.module?.grammarFocus ?? [], id: \.self) { Chip(text: $0, color: Theme.violet, uppercase: false) }
            }
            if let pts = model.session.grammarPoints, !pts.isEmpty {
                ForEach(Array(pts.enumerated()), id: \.offset) { _, pt in grammarRow(label: pt.label, example: pt.example) }
            } else if let note = model.session.grammarNote, !note.isEmpty {
                ForEach(Array(GrammarHighlight.sentences(note).enumerated()), id: \.offset) { _, line in
                    grammarRow(label: nil, example: nil, plain: line)
                }
            }
        }
    }

    private func grammarRow(label: String?, example: String?, plain: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let label { Text(label).font(.display(.subheadline, .bold)).foregroundColor(Theme.cyan).fixedSize(horizontal: false, vertical: true) }
            if let example { Text(GrammarHighlight.attributed(example)).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
                .environment(\.locale, Lang.locale) }
            if let plain { TL(plain, font: .subheadline).foregroundColor(Theme.soft) }
        }
        .padding(.vertical, 8).padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .leading) { Rectangle().fill(Theme.cyan).frame(width: 4).clipShape(RoundedRectangle(cornerRadius: 2)) }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var reminder: some View {
        if !model.settings.reminderSet && !model.settings.seenReminderPrompt {
            VStack(alignment: .leading, spacing: 8) {
                Label("Daily reminder", systemImage: "bell").font(.display(.headline, .bold)).foregroundColor(Theme.ink)
                Text("A daily reminder keeps the \(model.course.dailyMinutes) minutes in place. No time is set yet.").font(.subheadline).foregroundColor(Theme.soft)
                Button("Choose a time") { showSettings = true }.buttonStyle(.neon)
                Button("Not now") { model.settings.seenReminderPrompt = true; model.saveSettings() }.buttonStyle(.neonQuiet)
            }
            .tile()
        }
    }

    private var classAndMore: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("I had a class today", isOn: Binding(get: { model.classToday }, set: { model.setClass($0) }))
                .tint(Theme.pink).foregroundColor(Theme.ink).frame(minHeight: 44)
            Text(model.classToday ? "The journal now shows the after-class prompt." : "Switch on after a class or tutor session to swap in the after-class journal prompt.")
                .font(.footnote).foregroundColor(Theme.dim)
            if model.moreGrammarAvailable {
                Button { showGrammar = true } label: { Label("More grammar", systemImage: "text.book.closed") }.buttonStyle(.neonQuiet)
            }
        }
        .tile()
    }
}

/// A progress ring in the colour of its part.
struct Ring: View {
    let fraction: Double
    let color: Color
    var done = false
    var body: some View {
        ZStack {
            Circle().stroke(Theme.line, lineWidth: 5)
            Circle().trim(from: 0, to: max(0.001, fraction)).stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: done ? "checkmark" : "circle.dotted").font(.caption.weight(.bold)).foregroundColor(done ? color : Theme.dim)
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}

struct InfoSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("About the \(Speaker.languageName(model.course.targetLanguage)) here").font(.display(.title)).foregroundColor(Theme.ink).accessibilityAddTraits(.isHeader)
                    Text("Each day's practice is written by an AI agent and checked by a script before it reaches this app. A fluent speaker has not read it yet, so a sentence can be correct and still not be how people say it.")
                        .foregroundColor(Theme.soft)
                    Text("If something sounds off, tap 'sounds off?' on it. It goes back with the day's answers and the nightly agent fixes or removes it.")
                        .foregroundColor(Theme.soft)
                }
                .font(.body)
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }
            .nightScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(Theme.pink).preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }
}

struct PartDestination: View {
    @EnvironmentObject var model: AppModel
    let part: SessionPart

    var body: some View {
        if part.type == "activity" && part.blocks.count > 1 {
            ActivitiesListView().navigationTitle(model.course.ui.activities).navigationBarTitleDisplayMode(.inline)
        } else if let b = part.blocks.first {
            BlockDestination(block: b)
        }
    }
}

struct BlockDestination: View {
    @EnvironmentObject var model: AppModel
    let block: Session.Block

    var body: some View {
        switch block.type {
        case "flashcards": StudyView(source: .today)
        case "activity":
            if let a = block.refs.compactMap({ id in model.session.activities.first { $0.id == id } }).first {
                ActivityRunnerView(activity: a)
            } else {
                Text("This part has nothing to show today.").foregroundColor(Theme.soft).padding()
            }
        default: JournalView(embedded: true)
        }
    }
}
