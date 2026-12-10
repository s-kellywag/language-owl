import SwiftUI
import PhotosUI

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var keyboardUp = false
    @State private var showCapture = false

    var body: some View {
        let ui = model.course.ui
        TabView(selection: $model.tab) {
            TodayView().tabItem { Label(ui.today, systemImage: "sun.max") }.tag("today")
            FlashcardsView().tabItem { Label(ui.cards, systemImage: "rectangle.on.rectangle") }.tag("flashcards")
            ActivitiesView().tabItem { Label(ui.activities, systemImage: "list.bullet.clipboard") }.tag("activities")
            JournalView().tabItem { Label(ui.journal, systemImage: "square.and.pencil") }.tag("journal")
            ProgressTabView().tabItem { Label(ui.progress, systemImage: "chart.bar") }.tag("progress")
        }
        .id(model.course.id)
        .tint(Theme.pink)
        .preferredColorScheme(.dark)
        .overlay(alignment: .bottomTrailing) { noteButton }
        .overlay(alignment: .top) { toast }
        .sheet(isPresented: $showCapture) { CaptureSheet() }
        .onAppear {
            OutsideTapDismisser.shared.install()
            if LaunchOptions.current.demoNoteImages { showCapture = true }
        }
        .onChange(of: phase) { p in
            if p == .active {
                model.refresh()
                Task { await model.sync() }
            }
        }
    }

    private var noteButton: some View {
        Group { if !keyboardUp { fab } }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
    }

    private var fab: some View {
        Button { showCapture = true } label: {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundColor(Theme.onPink)
                .frame(width: 56, height: 56)
                .background(Theme.pink, in: Circle())
        }
        .padding(.trailing, 16).padding(.bottom, 62)
        .accessibilityLabel("New note")
        .accessibilityHint("Saves a note about something that came up today, for the nightly agent")
    }

    @ViewBuilder private var toast: some View {
        if let t = model.toast {
            Text(t).font(.display(.subheadline, .bold)).foregroundColor(Theme.onCoco)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Theme.coco, in: Capsule())
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task { try? await Task.sleep(nanoseconds: 1_800_000_000); withAnimation { model.toast = nil } }
        }
    }
}

// MARK: Notes

struct CaptureSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focused: Bool
    @State private var kind: CaptureKind = .forgotWord
    @State private var text = ""
    @State private var track: String?
    @State private var images: [PendingImage] = []
    @State private var picks: [PhotosPickerItem] = []
    @State private var loading = false
    @State private var unreadable = 0

    private var canSave: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !images.isEmpty }
    private var roomLeft: Int { CaptureImages.maxCount - images.count }

    /// Encodes the picked photos (off the main thread), adds them up to the limit, then clears the picker.
    private func load(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        loading = true
        var failed = 0
        for item in items.prefix(roomLeft) {
            if let raw = try? await item.loadTransferable(type: Data.self),
               let jpeg = await Task.detached(priority: .userInitiated, operation: { CaptureImages.encode(raw) }).value {
                if images.count < CaptureImages.maxCount { images.append(PendingImage(jpeg: jpeg)) }
            } else {
                failed += 1
            }
        }
        if images.count == 1, kind == .forgotWord { kind = .drillThis }
        unreadable = failed
        picks = []
        loading = false
    }

    private var imagesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Images (optional)").font(.subheadline).foregroundColor(Theme.soft)
            Text("Screenshots or photos of words you want to drill: a menu, a sign, a whiteboard. The nightly agent reads them and builds cards from what they show.")
                .font(.footnote).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            ForEach($images) { $img in
                HStack(alignment: .center, spacing: 10) {
                    if let ui = UIImage(data: img.jpeg) {
                        Image(uiImage: ui).resizable().scaledToFill().frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .accessibilityLabel("Attached image \((images.firstIndex(of: img) ?? 0) + 1)")
                    }
                    TextField("Caption (optional)", text: $img.caption)
                        .textFieldStyle(NeonFieldStyle()).tint(Theme.pink)
                        .onChange(of: img.caption) { c in if c.count > CaptureImages.captionLimit { img.caption = String(c.prefix(CaptureImages.captionLimit)) } }
                    Button { images.removeAll { $0.id == img.id } } label: {
                        Image(systemName: "xmark.circle.fill").font(.title2).foregroundColor(Theme.soft).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Remove image")
                }
            }
            HStack(spacing: 12) {
                PhotosPicker(selection: $picks, maxSelectionCount: max(1, roomLeft), matching: .images) {
                    Label(images.isEmpty ? "Add images" : "Add more", systemImage: "photo.on.rectangle.angled")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.neon(.outline(Theme.cyan), compact: true))
                .disabled(roomLeft == 0 || loading)
                .onChange(of: picks) { items in Task { await load(items) } }
                if loading { ProgressView().tint(Theme.cyan) }
                Text("\(images.count) of \(CaptureImages.maxCount)").font(.footnote).foregroundColor(Theme.dim)
            }
            if unreadable > 0 {
                Text("\(unreadable == 1 ? "One item" : "\(unreadable) items") could not be read as an image and was left out.")
                    .font(.footnote).foregroundColor(Theme.orange)
            }
        }
    }

    /// Debug launch option for screenshots: attach the sample course's bundled images, as if picked.
    private func loadDemoImages() {
        guard LaunchOptions.current.demoNoteImages, images.isEmpty,
              let root = Bundle.main.resourceURL?.appendingPathComponent("sample-course/spanish-a2/answers/images") else { return }
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "jpg" }.sorted { $0.path < $1.path }
        for f in files.prefix(CaptureImages.maxCount) {
            if let d = try? Data(contentsOf: f), let j = CaptureImages.encode(d) { images.append(PendingImage(jpeg: j, caption: "The board by the door")) }
        }
        kind = .drillThis
        text = "Lunch menu near the office. Drill the words I didn't know."
        track = model.course.tracks.first { $0.id == "food" }?.id
    }

    static func color(_ k: CaptureKind) -> Color {
        switch k {
        case .forgotWord: return Theme.sun
        case .wantToSay: return Theme.cyan
        case .needTopic: return Theme.coco
        case .struggleWith: return Theme.violet
        case .revisit: return Theme.pink
        case .drillThis: return Theme.orange
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("New note").font(.display(.largeTitle)).foregroundColor(Theme.ink).accessibilityAddTraits(.isHeader)
                        Text("What came up today? The nightly agent reads every note.").font(.display(.headline, .bold)).foregroundColor(Theme.cyan)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        FlowLayout(spacing: 8, lineSpacing: 8) {
                            ForEach(CaptureKind.allCases.filter { $0 != .revisit }, id: \.self) { k in
                                Button { kind = k } label: {
                                    Label(k.label, systemImage: kind == k ? "checkmark.circle.fill" : "circle")
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .padding(.horizontal, 12).frame(minHeight: 44)
                                        .foregroundColor(kind == k ? Theme.night : Self.color(k))
                                        .background(kind == k ? Self.color(k) : .clear, in: Capsule())
                                        .overlay(Capsule().stroke(Self.color(k), lineWidth: 1.5))
                                }
                                .accessibilityAddTraits(kind == k ? .isSelected : [])
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("In either language", text: $text, axis: .vertical)
                                .lineLimit(3...8)
                                .textFieldStyle(NeonFieldStyle())
                                .focused($focused)
                                .id("noteField")
                                .tint(Theme.pink)
                                .onChange(of: text) { t in if t.count > 500 { text = String(t.prefix(500)) } }
                                .accessibilityLabel("Note")
                            Text("\(text.count) of 500").font(.footnote).foregroundColor(Theme.dim)
                        }
                    }
                    .id("note")
                    .scrollsIntoViewWithKeyboard(id: typeSize.isAccessibilitySize ? "noteField" : "note", isFocused: focused,
                                                 anchor: typeSize.isAccessibilitySize ? .center : .top)
                    imagesSection
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Track (optional)").font(.subheadline).foregroundColor(Theme.soft)
                        FlowLayout(spacing: 8, lineSpacing: 8) {
                            ForEach(model.course.tracks, id: \.id) { t in
                                Button { track = track == t.id ? nil : t.id } label: {
                                    Chip(text: t.label, color: model.course.tint(t.id), filled: track == t.id, onFill: model.course.onTint(t.id))
                                        .frame(minHeight: 44)
                                }
                                .accessibilityAddTraits(track == t.id ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .nightScreen()
            .keyboardDone()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if model.addCapture(kind: kind, text: text, track: track, images: images) != nil {
                            model.toast = "Saved for tonight"
                            dismiss()
                        }
                    }
                    .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.large])
        .onAppear {
            loadDemoImages()
            focused = !LaunchOptions.current.demoNoteImages
        }
        .tint(Theme.pink)
        .preferredColorScheme(.dark)
    }
}
