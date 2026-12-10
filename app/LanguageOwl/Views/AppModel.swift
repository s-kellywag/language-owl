import Foundation
import SwiftUI

enum SyncStatus: Equatable {
    case sample, notSetUp, paused, ready
    var text: String {
        switch self {
        case .sample: return "Sample mode: nothing is synced"
        case .notSetUp: return "Sync not set up"
        case .paused: return "Sync paused: GitHub sign-in needed"
        case .ready: return "Sync on"
        }
    }
}

struct SessionPart: Equatable {
    var type: String
    var minutes: Int
    var blocks: [Session.Block]
}

struct ProgressSummary: Equatable {
    var daysInARow = 0
    var minutesThisWeek = 0
    var weeklyMinutes = 210
    var cardsReviewed = 0
    var longTerm = 0
    var errorTypes: [(type: String, count: Int, falling: Bool)] = []
    var module = ""
    var tracks: [String: Int] = [:]

    /// A zero is written as a sentence, not drawn as an empty bar.
    var daysLine: String {
        daysInARow == 0 ? "No days practiced in a row yet. The count starts with the first practice day."
            : "\(daysInARow) \(daysInARow == 1 ? "day" : "days") practiced in a row."
    }
    var minutesLine: String {
        minutesThisWeek == 0 ? "No minutes logged yet this week, against \(weeklyMinutes)."
            : "\(minutesThisWeek) of \(weeklyMinutes) minutes this week."
    }
    var cardsLine: String {
        cardsReviewed == 0 ? "No cards reviewed yet." : "\(cardsReviewed) card \(cardsReviewed == 1 ? "review" : "reviews") so far."
    }
    var longTermLine: String {
        longTerm == 0 ? "No cards are long-term yet. A card becomes long-term at 30 days between reviews."
            : "\(longTerm) \(longTerm == 1 ? "card is" : "cards are") long-term."
    }
    func trackLine(_ t: Course.Track) -> String {
        let n = tracks[t.id] ?? 0
        return n == 0 ? "\(t.label): no items practiced this week." : "\(t.label): \(n) \(n == 1 ? "item" : "items") practiced this week."
    }

    static func == (a: ProgressSummary, b: ProgressSummary) -> Bool {
        a.daysInARow == b.daysInARow && a.minutesThisWeek == b.minutesThisWeek && a.cardsReviewed == b.cardsReviewed
            && a.longTerm == b.longTerm && a.module == b.module && a.tracks == b.tracks
    }
}

@MainActor
final class AppModel: ObservableObject {
    let appStore: LocalStore
    private(set) var store: LocalStore
    private(set) var outbox: Outbox
    let secrets: SecretStore
    let samples: SampleLibrary
    var now: () -> Date
    private let makeStore: (AppMode, String) -> LocalStore

    @Published private(set) var course: Course = .placeholder
    @Published private(set) var session: Session = .placeholder
    @Published private(set) var report = ValidationReport()
    @Published private(set) var isReviewOnly = false
    @Published private(set) var today: String
    @Published private(set) var answers: [String: AnswersFile] = [:]
    @Published private(set) var corrections: [String: CorrectionsFile] = [:]
    @Published private(set) var library = Library()
    @Published var settings = Settings()
    @Published private(set) var queue: [Card] = []
    @Published private(set) var deckSize = 0
    @Published private(set) var syncStatus: SyncStatus = .sample
    @Published private(set) var syncing = false
    @Published var tab: String = LaunchOptions.current.startTab ?? "today"
    @Published var toast: String?
    private var activity = ActivityLog()
    private var againCount: [String: Int] = [:]

    var isSample: Bool { settings.mode == .sample }

    /// `makeStore` gives the data folder for a mode and course; tests pass temporary folders.
    init(appStore: LocalStore = .appDefault(), samples: SampleLibrary = .bundled(),
         secrets: SecretStore = KeychainStore(), now: @escaping () -> Date = Date.init,
         makeStore: @escaping (AppMode, String) -> LocalStore = { mode, id in mode == .live ? .live() : .sample(id) }) {
        self.appStore = appStore
        self.samples = samples
        self.secrets = secrets
        self.now = now
        self.makeStore = makeStore
        let saved = appStore.read(Settings.self, "settings.json") ?? Settings()
        let id = saved.sampleCourseId ?? samples.courseIds.first ?? "none"
        let first = makeStore(saved.mode, id)
        self.store = first
        self.outbox = Outbox(store: first)
        self.today = DayClock.string(from: now())
        self.settings = saved
        reloadFromDisk()
    }

    // MARK: Modes and courses

    /// Sample mode on a bundled course. `day` is 1-based; nil means the course's last day. Switching wipes that
    /// sample's folder and seeds it again, so a sample never carries answers between visits.
    func useSample(_ courseId: String, day: Int? = nil) {
        settings.mode = .sample
        settings.sampleCourseId = courseId
        settings.sampleDay = day
        appStore.write(settings, "settings.json")
        store = makeStore(.sample, courseId)
        store.wipe()
        outbox = Outbox(store: store)
        samples.seed(courseId, upToDay: sampleDate(courseId, day), into: store)
        reloadFromDisk()
    }

    /// The learner's own data repository. The course arrives with the first sync.
    func useLive() {
        settings.mode = .live
        appStore.write(settings, "settings.json")
        store = makeStore(.live, "")
        outbox = Outbox(store: store)
        reloadFromDisk()
    }

    func sampleDate(_ courseId: String, _ day: Int?) -> String {
        let dates = samples.sessionDates(courseId)
        guard !dates.isEmpty else { return DayClock.string(from: now()) }
        let i = max(1, min(dates.count, day ?? dates.count))
        return dates[i - 1]
    }

    /// Takes the language, voice and time zone from the course: the only place they are set.
    private func apply(_ c: Course) {
        course = c
        Lang.target = c.targetLanguage
        Lang.voice = c.ttsVoice
        DayClock.zone = c.timeZone.flatMap(TimeZone.init(identifier:)) ?? .current
        Speaker.shared.chosenVoiceId = settings.voiceIds[c.languageCode]
    }

    // MARK: Loading

    func reloadFromDisk() {
        settings = appStore.read(Settings.self, "settings.json") ?? settings
        if isSample {
            let id = settings.sampleCourseId ?? samples.courseIds.first ?? "none"
            if store.read(Course.self, "course.json") == nil {
                samples.seed(id, upToDay: sampleDate(id, settings.sampleDay), into: store)
            }
        }
        apply(store.read(Course.self, "course.json") ?? samples.course(samples.courseIds.first ?? "") ?? .placeholder)
        today = isSample ? sampleDate(course.id, settings.sampleDay) : DayClock.string(from: now())
        activity = store.read(ActivityLog.self, "activity.json") ?? ActivityLog()
        library = store.read(Library.self, "library.json") ?? Library()
        answers = [:]
        for f in store.list("answers") {
            if let a = store.read(AnswersFile.self, "answers/" + f) { answers[a.sessionDate] = a }
        }
        corrections = [:]
        for f in store.list("corrections") {
            if let c = store.read(CorrectionsFile.self, "corrections/" + f) { corrections[c.sessionDate] = c }
        }
        chooseSession()
        rebuildQueue()
        refreshSyncStatus()
    }

    /// Today's session if it is on the phone and passes the checks; otherwise a review-only session built from
    /// the latest one; otherwise an empty placeholder.
    private func chooseSession() {
        isReviewOnly = false
        func load(_ path: String) -> Session? { store.read(Session.self, path) }
        var chosen: Session?
        var rep = ValidationReport()
        if let s = load("sessions/\(today).json") {
            rep = SessionValidator.validate(s)
            if !rep.isRefused { chosen = SessionValidator.filtered(s, rep) }
        }
        if chosen == nil, let latest = store.list("sessions").filter({ $0 < "\(today).json" }).last.flatMap({ load("sessions/" + $0) }) {
            let r = SessionValidator.validate(latest)
            if !r.isRefused {
                chosen = Session.reviewOnly(from: SessionValidator.filtered(latest, r), today: today)
                isReviewOnly = true
            }
        }
        session = chosen ?? .placeholder
        report = rep
        if !rep.log.isEmpty { store.write(rep.log, "hidden-items-log.json") }
        // Cards from earlier days come back on their due day, so the library holds every session already seen.
        for f in store.list("sessions") where f <= "\(today).json" {
            if let s = load("sessions/" + f), !SessionValidator.validate(s).isRefused { library.absorb(s) }
        }
        store.write(library, "library.json")
    }

    func rebuildQueue() {
        againCount = [:]
        let earlier = allReviews.filter { DayClock.day(ofTimestamp: $0.at) < today }
        let todays = currentAnswers.reviews
        queue = Scheduler.deck(today: today, sessionCards: session.flashcards, library: library.cards, reviews: earlier)
            .filter { c in !todays.contains { $0.itemId == c.id } }
        deckSize = queue.count + Set(todays.map(\.itemId)).count
    }

    /// Called when the app returns to the foreground: a new day starts a new deck (live mode only).
    func refresh() {
        guard !isSample else { return }
        if DayClock.string(from: now()) != today { reloadFromDisk() }
    }

    func wipeAll() {
        store.wipe()
        outbox.removeAll()
        if isSample, let id = settings.sampleCourseId { samples.seed(id, upToDay: today, into: store) }
        reloadFromDisk()
    }

    // MARK: Reading state

    var allReviews: [ReviewEntry] { answers.values.flatMap(\.reviews) }
    var historyIds: Set<String> { Set(allReviews.map(\.itemId)) }
    var currentAnswers: AnswersFile { answers[session.date] ?? .empty(courseId: course.id, date: session.date, now: now()) }
    var classToday: Bool { currentAnswers.classToday ?? false }
    var module: Course.Module? { course.module(session.moduleId) }

    func isNew(_ card: Card) -> Bool {
        Scheduler.isNew(id: card.id, history: Set(allReviews.filter { DayClock.day(ofTimestamp: $0.at) < today }.map(\.itemId)))
    }

    func response(for itemId: String) -> ResponseEntry? { currentAnswers.responses.last { $0.itemId == itemId } }

    var activePrompt: JournalPrompt? {
        let after = session.journal.first(where: \.isAfterClass)
        let daily = session.journal.first(where: { !$0.isAfterClass })
        return classToday ? (after ?? daily) : (daily ?? after)
    }

    func journalText(for promptId: String) -> String { currentAnswers.journal.last { $0.promptId == promptId }?.text ?? "" }

    var flashcardsDone: Bool { queue.isEmpty }
    var activitiesDone: Bool { SessionProgress.activitiesFinished(session, responses: currentAnswers.responses) }
    var journalDone: Bool { activePrompt.map { !journalText(for: $0.id).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? true }
    var moreGrammarAvailable: Bool { SessionProgress.moreGrammarAvailable(session, responses: currentAnswers.responses) }

    func blockDone(_ b: Session.Block) -> Bool {
        switch b.type {
        case "flashcards": return flashcardsDone
        case "activity": return b.refs.allSatisfy { ref in
            guard let a = session.activities.first(where: { $0.id == ref }) else { return true }
            let answered = Set(currentAnswers.responses.map(\.itemId))
            return a.items.filter(\.isGraded).allSatisfy { answered.contains($0.id) }
        }
        default: return journalDone
        }
    }

    /// The session's blocks grouped into its parts, in order: flashcards, activities, journal.
    var parts: [SessionPart] {
        var out: [SessionPart] = []
        for b in session.blocks {
            if let i = out.firstIndex(where: { $0.type == b.type }) {
                out[i].minutes += b.minutes
                out[i].blocks.append(b)
            } else {
                out.append(SessionPart(type: b.type, minutes: b.minutes, blocks: [b]))
            }
        }
        return out
    }

    /// How far through a part the learner is, 0 to 1, for the ring on its tile.
    func partFraction(_ p: SessionPart) -> Double {
        switch p.type {
        case "flashcards":
            return deckSize == 0 ? 1 : max(0, min(1, Double(deckSize - queue.count) / Double(deckSize)))
        case "activity":
            let ids = Set(p.blocks.flatMap(\.refs))
            let graded = session.activities.filter { ids.contains($0.id) }.flatMap(\.items).filter(\.isGraded)
            guard !graded.isEmpty else { return 1 }
            let answered = Set(currentAnswers.responses.map(\.itemId))
            return Double(graded.filter { answered.contains($0.id) }.count) / Double(graded.count)
        default:
            return journalDone ? 1 : 0
        }
    }
    func partDone(_ p: SessionPart) -> Bool { p.blocks.allSatisfy(blockDone) }
    var donePartCount: Int { parts.filter(partDone).count }
    var sessionDone: Bool { session.blocks.allSatisfy(blockDone) }
    var doneBlockCount: Int { session.blocks.filter(blockDone).count }

    /// The newest corrections from before today.
    var latestCorrections: CorrectionsFile? {
        corrections.values.filter { $0.sessionDate < today && (!$0.journal.isEmpty || !$0.responses.isEmpty) }
            .max { $0.sessionDate < $1.sessionDate }
    }

    // MARK: Writing state

    /// Rewrites one day's answers file and, in live mode, queues it for sync. `day` is the session day for practice
    /// and the calendar day for notes and flags.
    private func mutate(day: String? = nil, _ body: (inout AnswersFile) -> Void) {
        let n = now()
        let key = day ?? session.date
        activity.touch(day: today, now: n)
        store.write(activity, "activity.json")
        var a = answers[key] ?? .empty(courseId: course.id, date: key, now: n)
        body(&a)
        a.updated = DayClock.timestamp(n)
        a.minutes = Int((activity.seconds[key] ?? 0) / 60.0)
        answers[key] = a
        let path = "answers/\(key).json"
        store.write(a, path)
        if !isSample, let d = try? LocalStore.encoder.encode(a) { outbox.enqueue(path: path, data: d, now: n) }
        objectWillChange.send()
    }

    /// `deck` is "today" for the day's deck, or a track id for a topic deck. Only the day's deck changes the queue.
    func grade(_ card: Card, _ grade: Grade, typed: String? = nil, hintsUsed: Int = 0, deck: String = "today") {
        let n = now()
        mutate { $0.reviews.append(ReviewEntry(itemId: card.id, at: DayClock.timestamp(n), grade: grade, typed: typed,
                                               hintsUsed: min(3, max(0, hintsUsed)), deck: deck)) }
        if deck == "today" {
            if let i = queue.firstIndex(where: { $0.id == card.id }) { queue.remove(at: i) }
            if grade == .again, againCount[card.id, default: 0] < 2 {
                againCount[card.id, default: 0] += 1
                queue.append(card)
            }
        }
        updateReminder()
    }

    /// Cards already met, by track.
    func libraryCards(for track: String) -> [Card] {
        library.cards.values.filter { $0.track == track }.sorted { $0.id < $1.id }
    }

    // MARK: Notes (the + button) and "sounds off?"

    /// Saves a note. `images` are JPEGs from `CaptureImages.encode` (at most `CaptureImages.maxCount`; extras are
    /// dropped). Each is written to the phone under answers/images/<today>/ and, in live mode, queued before the
    /// answers file that names it, so the nightly agent never sees a note whose images have not arrived.
    @discardableResult
    func addCapture(kind: CaptureKind, text: String, track: String? = nil, itemId: String? = nil,
                    images: [PendingImage] = []) -> CaptureEntry? {
        let pics = Array(images.prefix(CaptureImages.maxCount))
        var t = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        if t.isEmpty, !pics.isEmpty { t = pics.count == 1 ? "An image to drill" : "\(pics.count) images to drill" }
        guard !t.isEmpty else { return nil }
        let n = now()
        let stamp = DayClock.timestamp(n).filter { $0.isNumber }.prefix(12)
        let suffix = String(UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(4))
        var entry = CaptureEntry(id: "cap-\(stamp.prefix(8))-\(stamp.dropFirst(8))-\(suffix)", at: DayClock.timestamp(n),
                                 kind: kind, text: t, track: track, itemId: itemId)
        if !pics.isEmpty {
            entry.images = pics.enumerated().map { i, pic in
                let path = CaptureImages.path(day: today, captureId: entry.id, index: i + 1)
                store.writeData(pic.jpeg, path)
                if !isSample { outbox.enqueue(path: path, data: pic.jpeg, now: n) }
                return CaptureImage(path: path, caption: CaptureImages.cleanCaption(pic.caption))
            }
        }
        let saved = entry
        mutate(day: today) { a in
            var list = a.captures ?? []
            list.append(saved)
            a.captures = list
        }
        return entry
    }

    func flag(itemId: String, comment: String? = nil) {
        let n = now()
        let c = comment?.trimmingCharacters(in: .whitespacesAndNewlines)
        mutate(day: today) { a in
            var list = a.flags ?? []
            list.append(FlagEntry(itemId: itemId, at: DayClock.timestamp(n), comment: (c?.isEmpty ?? true) ? nil : String(c!.prefix(300))))
            a.flags = list
        }
    }

    func isFlagged(_ itemId: String) -> Bool {
        answers.values.contains { ($0.flags ?? []).contains { $0.itemId == itemId } }
    }

    /// Every note, newest first.
    var allCaptures: [CaptureEntry] {
        answers.values.flatMap { $0.captures ?? [] }.sorted { ($1.at, $1.id) < ($0.at, $0.id) }
    }

    /// The JPEG of an attached image, from the phone's copy of the data repository.
    func imageData(_ path: String) -> Data? { store.readData(path) }

    func reply(for captureId: String) -> CorrectionsFile.CaptureReply? {
        corrections.values.flatMap { $0.captureReplies ?? [] }.first { $0.captureId == captureId }
    }

    @discardableResult
    func submit(item: ActivityItem, response: String) -> ResultKind {
        let result: ResultKind
        if let answer = item.answer {
            result = AnswerChecker.normalize(response) == AnswerChecker.normalize(answer) ? .right : .wrong
        } else {
            result = AnswerChecker.check(response, accept: item.accept ?? [])
        }
        let n = now()
        let attempt = currentAnswers.responses.filter { $0.itemId == item.id }.count + 1
        mutate { $0.responses.append(ResponseEntry(itemId: item.id, at: DayClock.timestamp(n), response: response, result: result, attempt: min(attempt, 5))) }
        updateReminder()
        return result
    }

    func saveJournal(promptId: String, text: String) {
        let n = now()
        mutate { a in
            a.journal.removeAll { $0.promptId == promptId }
            a.journal.append(JournalEntry(promptId: promptId, at: DayClock.timestamp(n), text: text))
        }
        updateReminder()
    }

    func setClass(_ on: Bool) { mutate { $0.classToday = on } }

    func saveSettings() {
        appStore.write(settings, "settings.json")
        Speaker.shared.chosenVoiceId = settings.voiceIds[course.languageCode]
        refreshSyncStatus()
    }

    func pickVoice(_ id: String?) {
        settings.voiceIds[course.languageCode] = id
        saveSettings()
    }

    // MARK: Reminder

    func setReminder(hour: Int, minute: Int) async -> Bool {
        guard await ReminderScheduler.requestPermission() else { return false }
        settings.reminderHour = hour
        settings.reminderMinute = minute
        saveSettings()
        await ReminderScheduler.reschedule(hour: hour, minute: minute, today: DayClock.string(from: now()), todayDone: sessionDone,
                                           title: course.title, minutes: course.dailyMinutes)
        return true
    }

    func clearReminder() {
        settings.reminderHour = nil
        settings.reminderMinute = nil
        saveSettings()
        Task { await ReminderScheduler.clear() }
    }

    private func updateReminder() {
        guard !isSample, let h = settings.reminderHour, let m = settings.reminderMinute else { return }
        let done = sessionDone, t = today, title = course.title, mins = course.dailyMinutes
        Task { await ReminderScheduler.reschedule(hour: h, minute: m, today: t, todayDone: done, title: title, minutes: mins) }
    }

    // MARK: Sync (live mode only)

    var client: GitHubClient? {
        guard !isSample, let t = secrets.get(SecretKey.accessToken), !t.isEmpty,
              settings.repo.split(separator: "/").count == 2 else { return nil }
        return GitHubClient(repo: settings.repo, token: t)
    }

    func refreshSyncStatus() {
        syncStatus = isSample ? .sample : (client == nil ? .notSetUp : (settings.syncPaused ? .paused : .ready))
    }

    func saveToken(_ token: String, repo: String) {
        secrets.set(token.trimmingCharacters(in: .whitespacesAndNewlines), for: SecretKey.accessToken)
        saveRepo(repo)
    }

    func saveRepo(_ repo: String) {
        settings.repo = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.syncPaused = false
        saveSettings()
    }

    func signOut() {
        secrets.set(nil, for: SecretKey.accessToken)
        secrets.set(nil, for: SecretKey.refreshToken)
        settings.syncPaused = false
        saveSettings()
    }

    /// Sends the outbox, then reads the course, today's and tomorrow's sessions and recent corrections.
    /// Never blocks practice. Expiring access is renewed with the refresh token; only when renewal fails is sync
    /// paused for a new sign-in.
    func sync() async {
        guard client != nil, !syncing else { refreshSyncStatus(); return }
        syncing = true
        defer { syncing = false }
        var renewed = false
        if accessExpiresSoon, (try? await DeviceFlow().refresh(secrets: secrets)) != nil { renewed = true }
        do {
            try await syncOnce(forceOutbox: renewed)
        } catch SyncError.refused {
            do {
                try await DeviceFlow().refresh(secrets: secrets)
                try await syncOnce(forceOutbox: true)
            } catch {
                settings.syncPaused = true
                saveSettings()
            }
        } catch {
            // Offline or a server error: practice carries on from the phone and the outbox keeps the answers.
        }
        refreshSyncStatus()
    }

    private var accessExpiresSoon: Bool {
        guard let s = secrets.get(SecretKey.expiresAt), let t = Double(s) else { return false }
        return Date(timeIntervalSince1970: t).timeIntervalSince(now()) < 300
    }

    private func syncOnce(forceOutbox: Bool) async throws {
        guard let c = client else { throw SyncError.notConfigured }
        _ = await outbox.flush(using: c, force: forceOutbox)
        if let d = try await c.get(path: "course.json"), (try? JSONDecoder().decode(Course.self, from: d)) != nil {
            store.writeData(d, "course.json")
        }
        for offset in [0, 1] {
            let day = DayClock.add(days: offset, to: today)
            if let d = try await c.get(path: "sessions/\(day).json"),
               let s = try? JSONDecoder().decode(Session.self, from: d), !SessionValidator.validate(s).isRefused {
                store.writeData(d, "sessions/\(day).json")
            }
        }
        for back in 1...3 {
            let day = DayClock.add(days: -back, to: today)
            if let d = try await c.get(path: "corrections/\(day).json"), (try? JSONDecoder().decode(CorrectionsFile.self, from: d)) != nil {
                store.writeData(d, "corrections/\(day).json")
            }
        }
        settings.syncPaused = false
        settings.lastSyncAt = DayClock.timestamp(now())
        saveSettings()
        reloadFromDisk()
    }

    // MARK: Progress and export

    func progress() -> ProgressSummary {
        var p = ProgressSummary()
        p.weeklyMinutes = course.weeklyMinutes
        let reviews = allReviews.filter { DayClock.day(ofTimestamp: $0.at) <= today }
        let responses = answers.values.flatMap(\.responses).filter { DayClock.day(ofTimestamp: $0.at) <= today }
        let journals = answers.values.flatMap(\.journal)
        var days = Set(reviews.map { DayClock.day(ofTimestamp: $0.at) })
        days.formUnion(responses.map { DayClock.day(ofTimestamp: $0.at) })
        days.formUnion(journals.filter { !$0.text.isEmpty }.map { DayClock.day(ofTimestamp: $0.at) })
        var d = days.contains(today) ? today : DayClock.add(days: -1, to: today)
        while days.contains(d) { p.daysInARow += 1; d = DayClock.add(days: -1, to: d) }

        let ws = DayClock.weekStart(of: today)
        let weekDays = (0..<7).map { DayClock.add(days: $0, to: ws) }
        let weekSet = Set(weekDays)
        // Minutes: the phone's own activity log, plus the minutes recorded in answers files from other devices.
        let logged = weekDays.map { activity.seconds[$0] ?? 0 }.reduce(0, +) / 60.0
        let filed = answers.values.filter { weekSet.contains($0.sessionDate) && activity.seconds[$0.sessionDate] == nil }.map(\.minutes).reduce(0, +)
        p.minutesThisWeek = Int(logged) + filed
        p.cardsReviewed = reviews.count
        p.longTerm = Scheduler.longTermCount(reviews: reviews)
        p.module = module?.title ?? ""
        for t in course.tracks { p.tracks[t.id] = 0 }
        let stamps = reviews.map { ($0.itemId, $0.at) } + responses.map { ($0.itemId, $0.at) }
        for (id, at) in stamps where weekSet.contains(DayClock.day(ofTimestamp: at)) {
            if let t = library.itemTrack[id] { p.tracks[t, default: 0] += 1 }
        }

        var recent: [String: Int] = [:], before: [String: Int] = [:]
        for c in corrections.values where c.sessionDate < today {
            let age = DayClock.daysBetween(c.sessionDate, today)
            for f in c.journal.flatMap(\.fixes) + c.responses.compactMap({ $0.errorType.map { CorrectionsFile.Fix(wrong: "", right: "", reason: "", errorType: $0) } }) {
                if age <= 7 { recent[f.errorType, default: 0] += 1 } else if age <= 14 { before[f.errorType, default: 0] += 1 }
            }
        }
        var total: [String: Int] = recent
        for (k, v) in before { total[k, default: 0] += v }
        p.errorTypes = total.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(3).map {
            ($0.key, $0.value, (recent[$0.key] ?? 0) < (before[$0.key] ?? 0))
        }
        return p
    }

    func exportFile() -> URL? {
        struct Export: Encodable { var exported: String; var course: String; var answers: [AnswersFile]; var corrections: [CorrectionsFile] }
        let e = Export(exported: DayClock.timestamp(now()), course: course.id,
                       answers: answers.values.sorted { $0.sessionDate < $1.sessionDate },
                       corrections: corrections.values.sorted { $0.sessionDate < $1.sessionDate })
        guard let d = try? LocalStore.encoder.encode(e) else { return nil }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("language-owl-export.json")
        try? d.write(to: u, options: .atomic)
        return u
    }
}

extension AppModel {
    var sampleDayCount: Int { samples.sessionDates(course.id).count }
    var sampleDayNumber: Int { (samples.sessionDates(course.id).firstIndex(of: today) ?? 0) + 1 }
}
