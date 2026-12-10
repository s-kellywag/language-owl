import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var time = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var reminderMessage = ""
    @State private var token = ""
    @State private var repo = ""
    @State private var deviceCode: DeviceFlow.Code?
    @State private var signInMessage = ""
    @FocusState private var repoFocused: Bool
    @FocusState private var tokenFocused: Bool
    @State private var voices: [Speaker.VoiceOption] = []

    var body: some View {
        NavigationStack {
            Form {
                courseSection
                if model.isSample { sampleDaySection }
                reminderSection
                voiceSection
                if !model.isSample { syncSection; tokenSection }
                Section {
                    if let u = model.exportFile() { ShareLink("Export my data", item: u).frame(minHeight: 44) }
                } header: { Text("Data").foregroundColor(Theme.cyan) }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(NightBackground())
            .foregroundColor(Theme.ink)
            .tint(Theme.pink)
            .keyboardDone()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .preferredColorScheme(.dark)
            .onAppear {
                voices = Speaker.installedOptions(for: model.course.ttsVoice)
                repo = model.settings.repo
                if let h = model.settings.reminderHour, let m = model.settings.reminderMinute,
                   let d = Calendar.current.date(bySettingHour: h, minute: m, second: 0, of: Date()) { time = d }
            }
            .onChange(of: model.course.id) { _ in voices = Speaker.installedOptions(for: model.course.ttsVoice) }
        }
    }

    // MARK: Course

    private var courseSection: some View {
        Section {
            ForEach(model.samples.courseIds, id: \.self) { id in
                let c = model.samples.course(id)
                Button {
                    model.useSample(id)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: model.isSample && model.course.id == id ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(model.isSample && model.course.id == id ? Theme.coco : Theme.dim)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c?.title ?? id).foregroundColor(Theme.ink)
                            Text("Sample, \(Speaker.languageName(c?.targetLanguage ?? "")), \(model.samples.sessionDates(id).count) days, no sign-in")
                                .font(.footnote).foregroundColor(Theme.soft)
                        }
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.isSample && model.course.id == id ? .isSelected : [])
            }
            Button {
                model.useLive()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: model.isSample ? "circle" : "checkmark.circle.fill").foregroundColor(model.isSample ? Theme.dim : Theme.coco)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("My data repository").foregroundColor(Theme.ink)
                        Text("Your own course, synced with a private GitHub repository").font(.footnote).foregroundColor(Theme.soft)
                    }
                }
                .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        } header: { Text("Course").foregroundColor(Theme.cyan) } footer: {
            Text("The course file sets the language, the speech voice and the words on the tabs. Nothing in the app is tied to one language.")
                .foregroundColor(Theme.soft)
        }
        .listRowBackground(Theme.surface)
    }

    private var sampleDaySection: some View {
        Section {
            let dates = model.samples.sessionDates(model.course.id)
            ForEach(Array(dates.enumerated()), id: \.offset) { i, d in
                Button { model.useSample(model.course.id, day: i + 1) } label: {
                    HStack {
                        Image(systemName: model.today == d ? "checkmark.circle.fill" : "circle").foregroundColor(model.today == d ? Theme.coco : Theme.dim)
                        Text("Day \(i + 1), \(DayClock.display(d))").foregroundColor(Theme.ink)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        } header: { Text("Sample day").foregroundColor(Theme.cyan) } footer: {
            Text("Each day arrives with the answers and the agent's corrections from the days before it, as if the nightly agent had run.")
                .foregroundColor(Theme.soft)
        }
        .listRowBackground(Theme.surface)
    }

    // MARK: Reminder

    private var reminderSection: some View {
        Section {
            if model.settings.reminderSet {
                Text(String(format: "Reminder set for %02d:%02d every day.", model.settings.reminderHour ?? 0, model.settings.reminderMinute ?? 0))
            } else {
                Text("No reminder time is set.")
            }
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
            Button(model.settings.reminderSet ? "Change reminder time" : "Set reminder time") {
                let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                Task {
                    let ok = await model.setReminder(hour: c.hour ?? 18, minute: c.minute ?? 0)
                    reminderMessage = ok ? "" : "Notifications are off for this app. Turn them on in the iPhone Settings."
                }
            }
            .frame(minHeight: 44)
            if model.settings.reminderSet { Button("Turn the reminder off", role: .destructive) { model.clearReminder() } }
            if !reminderMessage.isEmpty { Text(reminderMessage).font(.footnote) }
        } header: { Text("Daily reminder").foregroundColor(Theme.cyan) } footer: { Text("Permission is asked only when a time is set.").foregroundColor(Theme.soft) }
        .listRowBackground(Theme.surface)
    }

    // MARK: Voice

    private var voiceSection: some View {
        Section {
            let name = Speaker.languageName(model.course.ttsVoice)
            if voices.isEmpty {
                Text("No \(name) voice is installed. iPhone Settings, Accessibility, Spoken Content, Voices, \(name).")
                    .font(.footnote).foregroundColor(Theme.soft)
            } else if !voices.contains(where: { $0.quality >= 2 }) {
                Text("Better \(name) voices are a free download: iPhone Settings › Accessibility › Spoken Content › Voices › \(name).")
                    .font(.footnote).foregroundColor(Theme.ink).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(voices) { v in
                HStack(spacing: 8) {
                    Button { model.pickVoice(v.id) } label: {
                        HStack(spacing: 10) {
                            Image(systemName: model.settings.voiceIds[model.course.languageCode] == v.id ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(model.settings.voiceIds[model.course.languageCode] == v.id ? Theme.coco : Theme.dim)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(v.name).foregroundColor(Theme.ink).lineLimit(1).minimumScaleFactor(0.7)
                                Text("\(v.language), \(v.qualityLabel)").font(.footnote).foregroundColor(Theme.soft)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    Button { Speaker.shared.say(model.course.ui.voiceSample, voiceId: v.id) } label: {
                        Image(systemName: "play.circle.fill").font(.title2).foregroundColor(Theme.cyan).frame(minWidth: 44, minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Play a sample of \(v.name)")
                }
            }
        } header: { Text("Voice (\(model.course.ttsVoice))").foregroundColor(Theme.cyan) } footer: {
            Text("The voice for the speaker button on the cards, from the course's ttsVoice. The course's region is listed first.")
                .foregroundColor(Theme.soft)
        }
        .listRowBackground(Theme.surface)
    }

    // MARK: Sync

    private var syncSection: some View {
        Section {
            Label(model.syncStatus.text, systemImage: model.syncStatus == .ready ? "checkmark.circle.fill" : "icloud.slash")
            if let at = model.settings.lastSyncAt { Text("Last sync: \(at)").font(.footnote) }
            if !model.outbox.isEmpty { Text("\(model.outbox.entries.count) file(s) waiting to be sent.").font(.footnote) }
            TextField("Repository", text: $repo, prompt: Text("Data repository, as owner/name").foregroundColor(Theme.soft))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($repoFocused)
                .onSubmit { model.saveRepo(repo) }
            Button("Sign in with GitHub") { if DeviceFlow.isAvailable { model.saveRepo(repo); signIn() } }
                .foregroundColor(DeviceFlow.isAvailable ? Theme.pink : Theme.soft)
                .disabled(repo.split(separator: "/").count != 2)
                .frame(minHeight: 44)
            if !DeviceFlow.isAvailable {
                Text("This build has no GitHub App client ID (GITHUB_CLIENT_ID in app/Config.xcconfig). Use an access token below.")
                    .font(.footnote).foregroundColor(Theme.soft)
            }
            if let c = deviceCode {
                Text("Enter this code on GitHub: \(c.userCode)").font(.headline)
                Link("Open GitHub", destination: URL(string: c.verificationURI) ?? URL(string: "https://github.com/login/device")!)
            }
            if !signInMessage.isEmpty { Text(signInMessage).font(.footnote) }
            Button("Sync now") { Task { await model.sync() } }.disabled(model.syncStatus == .notSetUp).frame(minHeight: 44)
        } header: { Text("Sync").foregroundColor(Theme.cyan) }
        .listRowBackground(Theme.surface)
    }

    private var tokenSection: some View {
        Section {
            SecureField("Access token", text: $token, prompt: Text("Fine-grained token").foregroundColor(Theme.soft))
                .focused($tokenFocused)
            Button("Save access") { model.saveToken(token, repo: repo); token = "" }
                .disabled(token.isEmpty || repo.split(separator: "/").count != 2).frame(minHeight: 44)
            if model.syncStatus != .notSetUp { Button("Remove access", role: .destructive) { model.signOut() } }
        } header: { Text("Access token (fallback)").foregroundColor(Theme.cyan) } footer: {
            Text("Kept in the phone's Keychain. The app writes only to answers/ in the one data repository.").foregroundColor(Theme.soft)
        }
        .listRowBackground(Theme.surface)
    }

    private func signIn() {
        Task {
            do {
                let flow = DeviceFlow()
                let c = try await flow.start()
                deviceCode = c
                try await flow.finish(c, secrets: model.secrets)
                deviceCode = nil
                signInMessage = "Signed in."
                model.saveRepo(repo)
                await model.sync()
            } catch {
                deviceCode = nil
                signInMessage = "Sign-in did not finish."
            }
        }
    }
}
