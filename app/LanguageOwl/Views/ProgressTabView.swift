import SwiftUI

struct ProgressTabView: View {
    @EnvironmentObject var model: AppModel
    @State private var showSettings = false

    var body: some View {
        let p = model.progress()
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        Text(model.course.ui.progress).font(.display(.largeTitle)).foregroundColor(Theme.ink).accessibilityAddTraits(.isHeader)
                        week(p)
                        situations(p)
                        mistakes(p)
                        cards(p)
                        NotesList().id("notes")
                        Color.clear.frame(height: 140).id("bottom")
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollOnLaunch(proxy, anchor: .top)
                .scrollDismissesKeyboard(.interactively)
            }
            .nightScreen()
            .keyboardDone()
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
        .tint(Theme.pink)
    }

    private func header(_ s: String) -> some View {
        Text(s).font(.display(.title3, .bold)).foregroundColor(Theme.cyan).accessibilityAddTraits(.isHeader)
    }

    private func week(_ p: ProgressSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header("This week")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(p.minutesThisWeek)").font(.system(size: 56, weight: .heavy, design: .rounded)).foregroundColor(Theme.ink)
                Text("of \(p.weeklyMinutes) minutes").font(.subheadline).foregroundColor(Theme.soft)
            }
            WaveTrack(fraction: Double(p.minutesThisWeek) / Double(max(1, p.weeklyMinutes)))
            Text(p.daysLine).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
            if p.minutesThisWeek == 0 { Text(p.minutesLine).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true) }
        }
        .accessibilityElement(children: .combine)
    }

    private func situations(_ p: ProgressSummary) -> some View {
        let top = max(5, p.tracks.values.max() ?? 0)
        return VStack(alignment: .leading, spacing: 10) {
            header("Tracks, items practiced this week")
            ForEach(model.course.tracks, id: \.id) { s in
                let n = p.tracks[s.id] ?? 0
                VStack(alignment: .leading, spacing: 4) {
                    Text(p.trackLine(s)).font(.subheadline).foregroundColor(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.surface)
                            Capsule().fill(model.course.tint(s.id)).frame(width: n == 0 ? 0 : max(10, g.size.width * Double(n) / Double(top)))
                        }
                    }
                    .frame(height: 8)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func mistakes(_ p: ProgressSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Mistakes to watch")
            if p.errorTypes.isEmpty {
                Text("No error types yet. They appear after the first journal corrections arrive.").font(.subheadline).foregroundColor(Theme.soft)
            } else {
                ForEach(Array(p.errorTypes.enumerated()), id: \.offset) { i, e in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)").font(.display(.title3)).foregroundColor(Theme.orange).frame(width: 24)
                        Text("\(e.type.replacingOccurrences(of: "-", with: " ")): \(e.count) \(e.count == 1 ? "time" : "times"), \(e.falling ? "falling" : "not falling yet").")
                            .font(.subheadline).foregroundColor(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func cards(_ p: ProgressSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header(model.course.ui.cards)
            Text(p.cardsLine).font(.subheadline).foregroundColor(Theme.ink)
            Text(p.longTermLine).font(.subheadline).foregroundColor(Theme.soft).fixedSize(horizontal: false, vertical: true)
            Text(p.module.isEmpty ? "" : "Module now: \(p.module).").font(.subheadline).foregroundColor(Theme.soft).id("module")
        }
    }
}

/// "My notes": the notes saved with the + button, newest first, each with what it became.
struct NotesList: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("My notes").font(.display(.title3, .bold)).foregroundColor(Theme.cyan).accessibilityAddTraits(.isHeader)
            let notes = model.allCaptures
            if notes.isEmpty {
                Text("No notes yet. The + button saves a word, a topic or a doubt for the nightly agent.").font(.subheadline).foregroundColor(Theme.soft)
            }
            ForEach(notes) { n in NoteRow(note: n) }
        }
    }
}

struct NoteRow: View {
    @EnvironmentObject var model: AppModel
    let note: CaptureEntry
    @State private var answer = ""
    @State private var sent = false

    private func color(_ k: CaptureKind) -> Color { CaptureSheet.color(k) }

    var body: some View {
        let reply = model.reply(for: note.id)
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 8, lineSpacing: 6) {
                Chip(text: note.kind.label, color: color(note.kind))
                Text(DayClock.short(DayClock.day(ofTimestamp: note.at))).font(.caption).foregroundColor(Theme.dim).lineLimit(1).fixedSize()
            }
            Text(note.text).font(.body).foregroundColor(Theme.ink).fixedSize(horizontal: false, vertical: true)
            if let imgs = note.images, !imgs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(imgs, id: \.path) { img in
                            if let d = model.imageData(img.path), let ui = UIImage(data: d) {
                                Image(uiImage: ui).resizable().scaledToFill().frame(width: 72, height: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .accessibilityLabel(img.caption ?? "Attached image")
                            } else {
                                Label("Image", systemImage: "photo").font(.caption).foregroundColor(Theme.dim)
                                    .frame(width: 72, height: 72).overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
                            }
                        }
                    }
                }
            }
            if let r = reply {
                Label(r.note, systemImage: r.status == "built" ? "checkmark.circle.fill" : (r.status == "queued" ? "calendar" : "questionmark.circle.fill"))
                    .font(.subheadline).foregroundColor(r.status == "question" ? Theme.sun : Theme.coco)
                    .fixedSize(horizontal: false, vertical: true)
                if let read = r.fromImages, !read.isEmpty {
                    Text("Read from your images: " + read.joined(separator: " · ")).font(.footnote).foregroundColor(Theme.soft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if r.status == "question" {
                    if sent { Text("Answer saved for tonight.").font(.footnote).foregroundColor(Theme.coco) }
                    else {
                        TextField("Answer in a few words", text: $answer, axis: .vertical).textFieldStyle(NeonFieldStyle()).tint(Theme.pink)
                        Button("Send answer") {
                            if model.addCapture(kind: note.kind, text: answer, track: note.track, itemId: note.itemId) != nil { sent = true }
                        }
                        .buttonStyle(.neon(.primary, compact: true))
                        .disabled(answer.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            } else {
                Label("Waiting for tonight", systemImage: "moon.zzz").font(.subheadline).foregroundColor(Theme.dim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tile()
    }
}
