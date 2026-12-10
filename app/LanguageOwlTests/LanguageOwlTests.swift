import XCTest
import AVFoundation
@testable import LanguageOwl

// MARK: Helpers

/// The repository's sample-course/ folder (the same files the app bundles).
private let sampleRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("sample-course", isDirectory: true)
private let samples = SampleLibrary(root: sampleRoot)

private func spanishDay(_ date: String = "2026-12-01") throws -> Session {
    let d = try Data(contentsOf: sampleRoot.appendingPathComponent("spanish-a2/sessions/\(date).json"))
    return try JSONDecoder().decode(Session.self, from: d)
}

private func tempStore(_ tag: String = "") -> LocalStore {
    LocalStore(root: FileManager.default.temporaryDirectory.appendingPathComponent("lc-test-\(tag)\(UUID().uuidString)"))
}

/// A model on temporary folders: one for settings, one per mode and course.
private final class Folders {
    var byKey: [String: LocalStore]
    init(_ d: [String: LocalStore]) { byKey = d }
}

@MainActor
private func makeModel(appStore: LocalStore = tempStore(), data: Folders = Folders([:])) -> (AppModel, Folders) {
    let m = AppModel(appStore: appStore, samples: samples, secrets: MemorySecretStore(), makeStore: { mode, id in
        let key = mode == .live ? "live" : id
        if let s = data.byKey[key] { return s }
        let s = tempStore(key)
        data.byKey[key] = s
        return s
    })
    return (m, data)
}

private func review(_ id: String, _ day: String, _ grade: Grade, hour: String = "10") -> ReviewEntry {
    ReviewEntry(itemId: id, at: "\(day)T\(hour):00:00-05:00", grade: grade, typed: nil)
}

private struct FailingWriter: RemoteWriter {
    func put(path: String, data: Data) async throws { throw SyncError.http(500) }
}

private final class RecordingWriter: RemoteWriter {
    var written: [String] = []
    func put(path: String, data: Data) async throws { written.append(path) }
}

// MARK: Sample courses

final class SampleCourseTests: XCTestCase {
    func testBothSampleCoursesDecodeAndEveryDayPassesTheAppsChecks() throws {
        XCTAssertEqual(samples.courseIds, ["spanish-a2", "french-a1"])
        for id in samples.courseIds {
            let c = try XCTUnwrap(samples.course(id))
            XCTAssertEqual(c.schemaVersion, 2)
            for d in samples.sessionDates(id) {
                let data = try Data(contentsOf: sampleRoot.appendingPathComponent("\(id)/sessions/\(d).json"))
                let s = try JSONDecoder().decode(Session.self, from: data)
                XCTAssertEqual(s.courseId, id)
                XCTAssertNotNil(c.module(s.moduleId), "\(d) names a course module")
                let rep = SessionValidator.validate(s)
                XCTAssertTrue(rep.isClean, "\(id) \(d): \(rep.log)")
            }
        }
        XCTAssertEqual(samples.sessionDates("spanish-a2").count, 6)
        XCTAssertEqual(samples.sessionDates("french-a1").count, 1)
    }

    func testAnswersAndCorrectionsDecode() throws {
        for f in ["answers", "corrections"] {
            let dir = sampleRoot.appendingPathComponent("spanish-a2/\(f)")
            for u in try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) where u.pathExtension == "json" {
                let d = try Data(contentsOf: u)
                if f == "answers" { XCTAssertNoThrow(try JSONDecoder().decode(AnswersFile.self, from: d)) }
                else { XCTAssertNoThrow(try JSONDecoder().decode(CorrectionsFile.self, from: d)) }
            }
        }
    }
}

// MARK: Language comes from the course

@MainActor
final class LanguageAgnosticTests: XCTestCase {
    func testSampleModeStartsOnSpanishWithNoSignIn() {
        let (m, _) = makeModel()
        XCTAssertTrue(m.isSample)
        XCTAssertEqual(m.syncStatus, .sample)
        XCTAssertNil(m.client)
        XCTAssertEqual(m.course.id, "spanish-a2")
        XCTAssertEqual(m.today, "2026-12-06", "Sample mode opens on the course's last day")
        XCTAssertEqual(m.session.date, "2026-12-06")
        XCTAssertEqual(Lang.target, "es-MX")
        XCTAssertEqual(Lang.voice, "es-MX")
        XCTAssertEqual(m.course.ui.today, "Hoy")
    }

    func testSwitchingToFrenchChangesVoiceWordsAndZoneWithoutCodeChanges() {
        let (m, _) = makeModel()
        m.useSample("french-a1")
        XCTAssertEqual(m.course.id, "french-a1")
        XCTAssertEqual(Lang.target, "fr-FR")
        XCTAssertEqual(Lang.voice, "fr-FR")
        XCTAssertEqual(m.course.ui.today, "Aujourd'hui")
        XCTAssertEqual(m.course.ui.cards, "Cartes")
        XCTAssertEqual(DayClock.greeting(DayClock.date(from: "2026-12-01")!, words: m.course.ui), "Bon après-midi")
        XCTAssertEqual(TL.attributed("Où est la gare ?").languageIdentifier, "fr-FR")
        XCTAssertEqual(m.session.flashcards.count, 4)
        m.useSample("spanish-a2", day: 1)
        XCTAssertEqual(TL.attributed("Hola").languageIdentifier, "es-MX")
        XCTAssertEqual(m.today, "2026-12-01")
    }

    func testTheSpeakerPicksTheCoursesVoiceAndListsItsRegionFirst() {
        let opts = [Speaker.VoiceOption(id: "a", name: "Ana", language: "es-ES", quality: 3),
                    Speaker.VoiceOption(id: "b", name: "Beto", language: "es-MX", quality: 1),
                    Speaker.VoiceOption(id: "c", name: "Claire", language: "fr-FR", quality: 2)]
        XCTAssertEqual(Speaker.options(from: opts, for: "es-MX").map(\.id), ["b", "a"])
        XCTAssertEqual(Speaker.options(from: opts, for: "fr-FR").map(\.id), ["c"])
        XCTAssertEqual(Speaker.languageName("es-MX"), "Spanish")
        if let v = Speaker.voice(chosen: nil, tag: "fr-FR") { XCTAssertTrue(v.language.hasPrefix("fr")) }
    }

    func testAVoicePickIsStoredPerLanguage() {
        let app = tempStore()
        let (m, folders) = makeModel(appStore: app)
        m.pickVoice("voice-es")
        m.useSample("french-a1")
        m.pickVoice("voice-fr")
        let (again, _) = makeModel(appStore: app, data: folders)
        XCTAssertEqual(again.settings.voiceIds, ["es": "voice-es", "fr": "voice-fr"])
        XCTAssertEqual(Speaker.shared.chosenVoiceId, "voice-fr")
    }

    func testTheUtteranceKeepsAssistiveSettingsAndASlowerRate() {
        let u = Speaker.makeUtterance("Hola", voice: nil)
        XCTAssertTrue(u.prefersAssistiveTechnologySettings)
        XCTAssertEqual(u.rate, 0.45, accuracy: 0.001)
    }
}

// MARK: Sample history and corrections

@MainActor
final class SampleHistoryTests: XCTestCase {
    func testADayArrivesWithTheDaysBeforeItAndTheirCorrections() {
        let (m, _) = makeModel()
        m.useSample("spanish-a2", day: 3)
        XCTAssertEqual(Set(m.answers.keys), ["2026-12-01", "2026-12-02"])
        XCTAssertEqual(m.latestCorrections?.sessionDate, "2026-12-02")
        XCTAssertEqual(m.latestCorrections?.journal.first?.fixes.count, 2)
        XCTAssertTrue(m.currentAnswers.reviews.isEmpty, "today starts empty")
    }

    func testCardsFromEarlierDaysComeBackOnTheirDueDay() {
        let (m, _) = makeModel()
        m.useSample("spanish-a2", day: 2)
        // card-es-pret-fui was graded Again on day 1 (box 1, due a day later).
        XCTAssertTrue(m.queue.contains { $0.id == "card-es-pret-fui" })
        XCTAssertFalse(m.isNew(m.queue.first { $0.id == "card-es-pret-fui" }!))
    }

    func testNotesShowTheAgentsReply() {
        let (m, _) = makeModel()
        m.useSample("spanish-a2", day: 3)
        XCTAssertEqual(m.reply(for: "cap-20261201-1912-a1b2")?.status, "built")
        XCTAssertEqual(m.reply(for: "cap-20261202-2040-c3d4")?.status, "queued")
    }

    func testProgressCountsErrorTypesFromCorrections() {
        let (m, _) = makeModel()
        let p = m.progress()
        XCTAssertEqual(p.errorTypes.first?.type, "preposition")
        XCTAssertEqual(p.module, "Advice: deber, tener que and friendly commands")
        XCTAssertGreaterThan(p.cardsReviewed, 0)
    }
}

// MARK: Spaced repetition

final class SchedulerTests: XCTestCase {
    override func setUp() { DayClock.zone = TimeZone(identifier: "America/New_York")! }

    func testBoxes() {
        XCTAssertEqual(Scheduler.nextBox(current: 5, grade: .again), 1)
        XCTAssertEqual(Scheduler.nextBox(current: 0, grade: .good), 1)
        XCTAssertEqual(Scheduler.nextBox(current: 3, grade: .good), 4)
        XCTAssertEqual(Scheduler.nextBox(current: 3, grade: .easy), 5)
        XCTAssertEqual(Scheduler.nextBox(current: 7, grade: .easy), 7)
        XCTAssertEqual(Scheduler.nextBox(current: 2, grade: .hard), 2)
    }

    func testDueDatesFollowTheIntervals() {
        var day = "2026-12-01"
        var reviews: [ReviewEntry] = []
        for interval in [1, 3, 7, 14, 30, 60, 120] {
            reviews.append(review("card-x-abc", day, .good))
            let st = Scheduler.state(for: "card-x-abc", reviews: reviews)!
            XCTAssertEqual(st.due, DayClock.add(days: interval, to: day))
            day = st.due
        }
    }

    func testDeckHasAtMostEightNewCardsAndDueReviewsComeFirst() throws {
        var s = try spanishDay()
        let template = s.flashcards[0]
        s.flashcards = (0..<12).map { i in var c = template; c.id = "card-new-\(i)xx"; return c }
        var old = template; old.id = "card-old-abc"
        let reviews = [review("card-old-abc", "2026-11-28", .good)]
        let deck = Scheduler.deck(today: "2026-12-01", sessionCards: s.flashcards, library: ["card-old-abc": old], reviews: reviews)
        XCTAssertEqual(deck.first?.id, "card-old-abc")
        XCTAssertEqual(deck.count, 9)
    }
}

// MARK: Answers and the app's own checks

final class AnswerCheckerTests: XCTestCase {
    func testCaseSpacesAndPunctuationIncludingInvertedMarksAreIgnored() {
        XCTAssertEqual(AnswerChecker.check("  terminaste   EL informe ", accept: ["¿Terminaste el informe?"]), .right)
        XCTAssertEqual(AnswerChecker.check("¡Prueba la sopa, está deliciosa!", accept: ["¡Prueba la sopa, está deliciosa!"]), .right)
    }

    func testAccentOnlyDifferenceIsRightAccentMissing() {
        XCTAssertEqual(AnswerChecker.check("Antes mis vecinos tenian un perro.", accept: ["Antes mis vecinos tenían un perro."]), .rightAccentMissing)
    }

    func testAnythingElseIsNotMatched() {
        XCTAssertEqual(AnswerChecker.check("cocinaba", accept: ["cociné"]), .notMatched)
        XCTAssertEqual(AnswerChecker.check("", accept: ["cociné"]), .notMatched)
    }
}

final class ValidatorTests: XCTestCase {
    func testCardWhoseFrontContainsItsBackIsHidden() throws {
        var s = try spanishDay()
        s.flashcards[0].front += " " + s.flashcards[0].back
        let rep = SessionValidator.validate(s)
        XCTAssertTrue(rep.hiddenIds.contains(s.flashcards[0].id))
        XCTAssertEqual(SessionValidator.filtered(s, rep).flashcards.count, s.flashcards.count - 1)
    }

    func testBlockMinutesThatDoNotAddUpRefuseTheSession() throws {
        var s = try spanishDay()
        s.blocks[0].minutes += 3
        XCTAssertTrue(SessionValidator.validate(s).isRefused)
    }

    func testATargetShownElsewhereHidesTheLeakAndDropsAGrammarNote() throws {
        var s = try spanishDay()
        s.flashcards[1].note = "Compare llamé from the first card."
        XCTAssertTrue(SessionValidator.validate(s).hiddenIds.contains(s.flashcards[1].id))
        var t = try spanishDay()
        t.grammarNote = (t.grammarNote ?? "") + " Llamé."
        let rep = SessionValidator.validate(t)
        XCTAssertTrue(rep.hiddenGrammarNote)
        XCTAssertNil(SessionValidator.filtered(t, rep).grammarNote)
    }

    func testAHintThatGivesTheAnswerAwayIsDropped() throws {
        var c = try spanishDay().flashcards[0]
        c.hints = ["starts with llamé", "the verb is llamar"]
        XCTAssertEqual(SessionValidator.safeHints(c), ["the verb is llamar"])
    }

    func testTheFirstLettersHint() {
        XCTAssertEqual(AppHint.firstLetters(of: "Llamé al cliente ayer."), "L•••• a• c•••••• a•••.")
    }

    func testAVersionOneFileIsRefused() throws {
        var s = try spanishDay()
        s.schemaVersion = 1
        XCTAssertTrue(SessionValidator.validate(s).isRefused)
    }
}

// MARK: Sync

final class OutboxTests: XCTestCase {
    func testAnAnswerStaysUntilTheWriteIsConfirmedAndSurvivesARestart() async throws {
        let store = tempStore()
        let box = Outbox(store: store)
        box.enqueue(path: "answers/2026-12-01.json", data: Data("one".utf8))
        let sent = await box.flush(using: FailingWriter(), force: true)
        XCTAssertEqual(sent, 0)
        XCTAssertEqual(Outbox(store: store).entries.count, 1)
        let ok = RecordingWriter()
        _ = await box.flush(using: ok, force: true)
        XCTAssertEqual(ok.written, ["answers/2026-12-01.json"])
        XCTAssertTrue(box.isEmpty)
    }

    func testTheClientRefusesToWriteOutsideAnswers() async {
        let c = GitHubClient(repo: "example-user/example-data", token: "placeholder")
        do { try await c.put(path: "sessions/2026-12-01.json", data: Data()); XCTFail("should refuse") }
        catch { XCTAssertEqual(error as? SyncError, .forbiddenPath) }
    }

    func testNoClientIDIsCompiledIn() {
        XCTAssertFalse(DeviceFlow.clientID.lowercased().hasPrefix("iv23"), "the client ID comes only from the gitignored Config.xcconfig")
    }

    @MainActor
    func testSampleModeNeverQueuesAndLiveModeDoes() throws {
        let (m, folders) = makeModel()
        m.grade(m.queue[0], .good)
        XCTAssertTrue(m.outbox.isEmpty, "a sample course is never synced")
        m.useLive()
        XCTAssertNotNil(folders.byKey["live"])
        XCTAssertEqual(m.syncStatus, .notSetUp)
    }

    @MainActor
    func testLiveModeQueuesAnswersForToday() throws {
        let live = tempStore("live")
        DayClock.zone = TimeZone(identifier: "America/New_York")!
        let today = DayClock.string(from: Date())
        var s = try spanishDay()
        s.date = today
        live.write(samples.course("spanish-a2")!, "course.json")
        live.write(s, "sessions/\(today).json")
        let (m, _) = makeModel(data: Folders(["live": live]))
        m.useLive()
        XCTAssertFalse(m.isSample)
        XCTAssertEqual(m.session.date, today)
        m.grade(m.queue[0], .good)
        XCTAssertEqual(m.outbox.entries.map(\.path), ["answers/\(today).json"])
    }
}

// MARK: Days

final class DayClockTests: XCTestCase {
    func testDaysAreCountedInTheCoursesZone() {
        DayClock.zone = TimeZone(identifier: "America/New_York")!
        // 22:00 in New York on 1 Dec is 03:00 UTC on 2 Dec.
        let d = ISO8601DateFormatter().date(from: "2026-12-01T22:00:00-05:00")!
        XCTAssertEqual(DayClock.string(from: d), "2026-12-01")
        XCTAssertEqual(DayClock.timestamp(d), "2026-12-01T22:00:00-05:00")
        XCTAssertEqual(DayClock.weekStart(of: "2026-12-06"), "2026-11-30")
        DayClock.zone = TimeZone(identifier: "Asia/Tokyo")!
        XCTAssertEqual(DayClock.string(from: d), "2026-12-02")
    }

    func testTheReminderUsesTheCourseTitleAndMinutes() {
        let r = ReminderScheduler.requests(hour: 18, minute: 0, today: "2026-12-01", todayDone: true, title: "Spanish A2", minutes: 30)
        XCTAssertEqual(r.count, 13)
        XCTAssertEqual(r.first?.content.title, "Spanish A2")
        XCTAssertEqual(r.first?.content.body, "Today's session is ready (30 min).")
    }
}

// MARK: Journal

@MainActor
final class JournalTests: XCTestCase {
    func testJournalTextSavesAndSurvivesARestart() throws {
        let app = tempStore()
        let (m, folders) = makeModel(appStore: app)
        let prompt = try XCTUnwrap(m.activePrompt)
        m.saveJournal(promptId: prompt.id, text: "Primero, llega temprano.")
        m.saveJournal(promptId: prompt.id, text: "Primero, llega temprano. Segundo, pregunta mucho.")
        XCTAssertEqual(m.currentAnswers.journal.count, 1)
        let (again, _) = makeModel(appStore: app, data: folders)
        XCTAssertEqual(again.journalText(for: prompt.id), "Primero, llega temprano. Segundo, pregunta mucho.")
    }

    func testTheClassToggleSwapsInTheAfterClassPrompt() {
        let (m, _) = makeModel()
        XCTAssertEqual(m.activePrompt?.when, "daily")
        m.setClass(true)
        XCTAssertEqual(m.activePrompt?.when, "after-class")
    }
}

// MARK: Images on notes

private func solidImage(_ w: CGFloat, _ h: CGFloat) -> UIImage {
    let f = UIGraphicsImageRendererFormat()
    f.scale = 1
    return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { ctx in
        UIColor.systemTeal.setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        UIColor.white.setFill()
        ctx.fill(CGRect(x: w / 4, y: h / 4, width: w / 2, height: h / 2))
    }
}

private func pending(_ n: Int) -> [PendingImage] {
    let jpeg = CaptureImages.encode(solidImage(400, 300))!
    return (0..<n).map { PendingImage(jpeg: jpeg, caption: "image \($0 + 1)") }
}

private let sampleNote = "cap-20261205-2010-b7c8"

final class CaptureImageEncodingTests: XCTestCase {
    func testALargePhotoIsDownscaledToAJPEGWithinTheLimits() throws {
        let png = try XCTUnwrap(solidImage(4000, 3000).pngData())
        let jpeg = try XCTUnwrap(CaptureImages.encode(png))
        XCTAssertEqual(Array(jpeg.prefix(3)), [0xFF, 0xD8, 0xFF], "JPEG magic bytes")
        let back = try XCTUnwrap(UIImage(data: jpeg))
        XCTAssertEqual(back.size.width * back.scale, 1600, accuracy: 1)
        XCTAssertEqual(back.size.height * back.scale, 1200, accuracy: 1)
        XCTAssertLessThanOrEqual(jpeg.count, CaptureImages.maxBytes)
    }

    func testASmallImageKeepsItsSizeAndNonImageDataIsRefused() throws {
        let jpeg = try XCTUnwrap(CaptureImages.encode(solidImage(300, 500)))
        let back = try XCTUnwrap(UIImage(data: jpeg))
        XCTAssertEqual(back.size.height * back.scale, 500, accuracy: 1)
        XCTAssertNil(CaptureImages.encode(Data("not an image".utf8)))
    }

    func testPathsAndCaptionsFollowTheSchema() {
        XCTAssertEqual(CaptureImages.path(day: "2026-12-05", captureId: "cap-20261205-2010-abcd", index: 3),
                       "answers/images/2026-12-05/cap-20261205-2010-abcd-3.jpg")
        XCTAssertTrue(CaptureImages.path(day: "2026-12-05", captureId: "cap-x", index: 1).hasPrefix(GitHubClient.writableFolder))
        XCTAssertNil(CaptureImages.cleanCaption("   "))
        XCTAssertEqual(CaptureImages.cleanCaption(String(repeating: "a", count: 300))?.count, 200)
    }
}

@MainActor
final class CaptureImageTests: XCTestCase {
    func testANoteKeepsAtMostTenImagesAndStoresEachOnThePhone() throws {
        let (m, _) = makeModel()
        let e = try XCTUnwrap(m.addCapture(kind: .drillThis, text: "menu", images: pending(11)))
        let imgs = try XCTUnwrap(e.images)
        XCTAssertEqual(imgs.count, CaptureImages.maxCount)
        XCTAssertEqual(imgs.first?.path, "answers/images/\(m.today)/\(e.id)-1.jpg")
        XCTAssertEqual(imgs.last?.path, "answers/images/\(m.today)/\(e.id)-10.jpg")
        XCTAssertEqual(imgs.first?.caption, "image 1")
        for i in imgs { XCTAssertNotNil(m.imageData(i.path), i.path) }
        XCTAssertEqual(m.answers[m.today]?.captures?.last?.images?.count, 10, "the answers file names every image")
        XCTAssertTrue(m.outbox.isEmpty, "a sample course is never synced")
    }

    func testANoteWithOnlyImagesGetsAShortTextAndAnEmptyNoteIsRefused() {
        let (m, _) = makeModel()
        XCTAssertEqual(m.addCapture(kind: .drillThis, text: "  ", images: pending(2))?.text, "2 images to drill")
        XCTAssertNil(m.addCapture(kind: .drillThis, text: "  ", images: []))
    }

    func testTheAnswersFileWithImagesEncodesToTheSchemaShape() throws {
        let (m, _) = makeModel()
        let e = try XCTUnwrap(m.addCapture(kind: .drillThis, text: "sign", images: [PendingImage(jpeg: pending(1)[0].jpeg)]))
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: LocalStore.encoder.encode(e)) as? [String: Any])
        XCTAssertEqual(json["kind"] as? String, "drill-this")
        let imgs = try XCTUnwrap(json["images"] as? [[String: Any]])
        XCTAssertEqual(imgs.count, 1)
        XCTAssertNil(imgs[0]["caption"], "an empty caption is left out, not written as an empty string")
    }

    func testLiveModeSendsImagesBeforeTheAnswersFileThatNamesThem() async throws {
        let live = tempStore("live")
        DayClock.zone = TimeZone(identifier: "America/New_York")!
        let today = DayClock.string(from: Date())
        var s = try spanishDay()
        s.date = today
        live.write(samples.course("spanish-a2")!, "course.json")
        live.write(s, "sessions/\(today).json")
        let (m, _) = makeModel(data: Folders(["live": live]))
        m.useLive()
        m.grade(m.queue[0], .good)                       // the answers file is queued first...
        let e = try XCTUnwrap(m.addCapture(kind: .drillThis, text: "menu", images: pending(2)))
        let answersPath = "answers/\(today).json"
        let expected = ["answers/images/\(today)/\(e.id)-1.jpg", "answers/images/\(today)/\(e.id)-2.jpg", answersPath]
        XCTAssertEqual(m.outbox.entries.map(\.path), expected, "...and moves behind the images once it names them")
        XCTAssertTrue(m.outbox.entries.allSatisfy { $0.path.hasPrefix(GitHubClient.writableFolder) })
        let w = RecordingWriter()
        _ = await m.outbox.flush(using: w, force: true)
        XCTAssertEqual(w.written, expected)
        XCTAssertTrue(m.outbox.isEmpty)
    }

    func testTheClientRefusesImagePathsOutsideAnswers() async {
        let c = GitHubClient(repo: "example-user/example-data", token: "placeholder")
        for path in ["images/2026-12-05/cap-x-1.jpg", "answers/images/../course.json", "sessions/cap-x-1.jpg"] {
            do { try await c.put(path: path, data: Data([0xFF, 0xD8, 0xFF])); XCTFail("should refuse \(path)") }
            catch { XCTAssertEqual(error as? SyncError, .forbiddenPath, path) }
        }
    }

    func testTheSampleNoteArrivesWithItsImageAndTheNextDayDrillsIt() throws {
        let (m, _) = makeModel()
        m.useSample("spanish-a2", day: 6)
        let note = try XCTUnwrap(m.allCaptures.first { $0.id == sampleNote })
        XCTAssertEqual(note.kind, .drillThis)
        let path = try XCTUnwrap(note.images?.first?.path)
        XCTAssertNotNil(m.imageData(path).flatMap(UIImage.init(data:)), "the sample image is seeded with day 5's answers")
        let reply = try XCTUnwrap(m.reply(for: sampleNote))
        XCTAssertEqual(reply.status, "built")
        XCTAssertFalse(reply.fromImages?.isEmpty ?? true)
        let fromNote = m.session.flashcards.filter { $0.captureRef == sampleNote }
        XCTAssertGreaterThanOrEqual(fromNote.count, 3)
        XCTAssertTrue(SessionValidator.validate(m.session).isClean)
        m.useSample("spanish-a2", day: 5)
        XCTAssertNil(m.allCaptures.first { $0.id == sampleNote }, "day 5's note is not there before day 5 is over")
    }
}
