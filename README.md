# Language Owl

> **About this repo:** a de-identified, generally adoptable version of an app its author uses daily for their own language study. Personal answers, journal entries and course material are replaced with sample courses written from scratch, and the language, voice and data repository are configurable so any learner can adopt it.

An iPhone app plus an overnight agent that writes tomorrow's lesson from today's answers. During the day the
learner does a short session on the phone: flashcards, three small activities and a journal prompt. The app saves
the answers to the learner's own private GitHub repository. Each night a Claude agent reads them, corrects the
journal with a reason for every fix, answers the learner's notes, and writes the next day's session.
A note can carry up to 10 screenshots or photos (a menu, a sign, a whiteboard, a chat): the agent reads the
images, lists the words and grammar it found, and builds the next day's cards and drills from them. A schema and
a checker sit between the two, so the app only ever shows lessons that pass the same rules.

It works for any language. The course file sets the language, the speech voice and the words on the tabs; the
repository ships a six-day Spanish sample course and a one-day French course, both written from scratch.

| Today | Flashcard | Activity | Journal with corrections |
|---|---|---|---|
| ![Today](docs/screenshots/01-today.png) | ![Flashcard](docs/screenshots/03-flashcard-back.png) | ![Activity](docs/screenshots/04-activity.png) | ![Journal](docs/screenshots/05-journal-corrections.png) |

| Hint before the flip | Progress | Same app, French course | French flashcard |
|---|---|---|---|
| ![Hint](docs/screenshots/02-flashcard.png) | ![Progress](docs/screenshots/06-progress.png) | ![French](docs/screenshots/07-french-today.png) | ![French card](docs/screenshots/08-french-flashcard.png) |

| A note with an image attached | Next morning: what the agent read, and the cards it built |
|---|---|
| ![Note with image](docs/screenshots/09-note-images.png) | ![Note reply](docs/screenshots/10-note-reply.png) |

The image in the sample is a made-up menu board drawn by `tools/make_sample_image.py`, not a photo.

## Quick start

Needs a Mac with Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
Python 3.9+ for the checker; it has no third-party dependencies.

```sh
git clone <this repository> && cd language-owl

# The content contract: both sample courses pass, and the tests show each rule refusing broken input.
python3 tools/check_session.py sample-course/spanish-a2 sample-course/french-a1
python3 -m unittest discover -s tools/tests

# The app: generate the project, then build and test on a simulator.
cd app
xcodegen generate
xcodebuild -scheme LanguageOwl -destination 'platform=iOS Simulator,name=iPhone 17' test
# No "iPhone 17"? Use any name from: xcrun simctl list devices available
open LanguageOwl.xcodeproj   # then Run
```

The app starts in **Sample mode**: the bundled Spanish course, no sign-in, nothing synced. Settings (the gear on
the Today tab) switches to the French sample or to another sample day. Each day arrives with the answers and the
agent's corrections from the days before it, so the journal and the corrections card show what a real morning
looks like.

To use it for real, copy `data-repo-template/` into a private repository of your own, write a `course.json`, and
point the app at it (Settings, Course, "My data repository"). See "Configure it for your own use" below.

## Architecture

```mermaid
flowchart LR
    subgraph Phone["iPhone app (SwiftUI)"]
        UI["Today · Cards · Activities · Journal · Progress"]
        V["SessionValidator<br/>(R1, R3, R4, R5, R10, R12 on load)"]
        S["LocalStore + Outbox<br/>(JSON files, offline first)"]
        K["Keychain<br/>(GitHub token)"]
    end
    subgraph Repo["Learner's private GitHub repo"]
        C["course.json"]
        SE["sessions/"]
        A["answers/<br/>(+ answers/images/)"]
        CO["corrections/"]
        ST["state/error-log.json"]
    end
    subgraph Night["Nightly agent (Claude Code skill)"]
        N["agent/nightly-lesson.md"]
        CK["tools/check_session.py<br/>(R1 to R15)"]
    end
    UI --> S
    S -- "writes answers/ only" --> A
    C & SE & CO -- "read on sync" --> V --> UI
    A --> N
    N --> CK
    CK -- "told to commit only if it passes" --> SE & CO & ST
    K -. "device flow sign-in" .- S
```

- **The app** is SwiftUI with no third-party packages. Everything it stores is a plain JSON file that mirrors the
  data repository one to one, so it works offline and the sync is a file copy. Answers wait in an outbox until
  GitHub confirms the write. The app can write only under `answers/`; the client refuses any other path.
- **Images on notes.** The note sheet (the + button) has a photo picker for up to 10 images, each with an
  optional caption, shown as thumbnails that can be removed before Save. The app redraws each image upright at
  most 1600 px on its longest side and re-encodes it as JPEG (about 1.2 MB at most), which also drops the photo's
  metadata such as location. Images go to `answers/images/<day>/<note id>-<n>.jpg` through the same outbox as
  the answers, queued ahead of the answers file that names them, so the agent never sees a note before its
  images. The picker runs out of process, so the app needs no photo-library permission.
- **Sign-in** is GitHub's device flow for a GitHub App the learner registers under their own account. The access
  lives only in the Keychain and is renewed with the refresh token. A fine-grained token is the fallback.
- **The nightly agent** is a Claude Code skill (`agent/nightly-lesson.md`). It reads the day's answers, writes
  corrections and the next session, runs the checker, and is told to commit only if the checker passes. That
  is an instruction, not something a hook enforces; the enforced safety net is the app, which re-checks every
  session it downloads and refuses one that fails. The agent is not scheduled anywhere by this repository; the skill file shows how to run it from cron, launchd or a Claude Code cloud scheduled task.
- **The checker is the contract.** `tools/check_session.py` validates every file against `schema/` and then the
  rules a JSON Schema cannot express. The app re-checks what it can on load and hides a broken item rather than
  showing it, so a bad night fails safe.
- **Spaced repetition** is derived from the review log in the answers files (boxes with 1, 3, 7, 14, 30, 60 and
  120 day intervals, at most 8 new cards a day), so the phone and the agent always compute the same schedule.

### The content schema

Version 2, in `schema/`, one file per kind:

| File | Written by | Holds |
|---|---|---|
| `course.schema.json` | the learner (or the agent, once) | `targetLanguage`, `learnerLanguage`, `ttsVoice` (BCP-47), `timeZone`, `tracks[]`, `modules[]` (grammar focus, vocabulary themes), the target-language words for the tabs |
| `session.schema.json` | the nightly agent | `moduleId`, `blocks` with minutes, `flashcards`, `activities` (choose, rewrite, dialogue), `journal` prompts, grammar points |
| `answers.schema.json` | the app | card reviews with grades and hints used, activity responses, journal text, notes (with up to 10 attached image paths and captions) and "sounds off?" flags |
| `corrections.schema.json` | the nightly agent | the corrected journal with one reason per fix, verdicts on unmatched answers, replies to notes (with `fromImages`, what it read in a note's images) |

The rules the checker adds (the full list is at the top of `tools/check_session.py`):

- **R1** a prompt never contains its own answer. **R10** a form being tested never appears anywhere else the
  learner sees before answering. **R12** a hint never gives the card away. Together they stop a lesson from
  quietly leaking its answers, which is the mistake a generator makes most.
- **R3, R4** blocks reference every item exactly once and their minutes add up. **R5** a multiple-choice answer
  is one of its options.
- **R6** answers point at a session that exists. **R13** every learner note gets exactly one reply.
- **R7** an agent can never mark its own content as checked by a fluent speaker.
- **R14** a note's images sit in that day's `answers/images/` folder, are named after the note, exist, are JPEG,
  at most 2 MB and at most 1600 px on the longest side. **R15** a card built from a note names a note that
  already existed.
- **R9, R11** tracks and modules come from the course file; a day covers at least three tracks and leans on the
  course's primary track.

## How Claude built it

This is the open, language-agnostic version of a private app the author built for their own language study
alongside full-time study and work. The author is not an iOS developer: Claude Code wrote the SwiftUI app, the sync and the
tests over a series of sessions, and the author decided what the app should do and tested it on a real phone.

- **The schema came first.** Before any screen existed, a Claude Code session wrote the lesson format as a JSON
  Schema plus a checker for the rules a schema cannot express. The app and the nightly agent were then each built
  against that contract, which is why a new language needs a course file and nothing else.
- **The nightly agent** runs as a scheduled Claude routine in the original; this open version packages it as a
  Claude Code skill. Claude reads the day's answers, corrects them and writes the next session. It is told to
  commit only if the checker passes, and the app re-checks each session when it downloads it.
- **This repository** was assembled by a Claude Code build agent from an allowlisted export of the original app
  code. The agent rewrote it to be language-agnostic (the course file replaced every hard-coded language, voice
  and time zone), wrote the Spanish and French sample courses from scratch, ported the checker and its tests,
  and shot the screenshots from the simulator. Before anything is shared, a separate review by a different agent
  and the author's own read check it.
- **Images on notes** were added afterwards in one Claude Code session, porting the screenshot upload from the
  author's private app in generic form: the picker and encoding, the schema fields, checker rules R14 and R15,
  the agent's instructions for reading images, the generated sample image and the tests. As with everything here,
  the agent's image reading is an instruction in the skill; the checker verifies the files and references, not
  that the agent read the image correctly.
- **What a human decided:** what to practice and how (flashcards with hints, short activities, a daily journal,
  corrections with reasons), the privacy model (the app talks only to the learner's own private repository; the
  only other place the answers go is the Claude session that reads them overnight), and that no published
  course material goes into this version.

## Configure it for your own use

1. **Course.** Copy `data-repo-template/` into a new private repository. Write `course.json` (start from
   `sample-course/spanish-a2/course.json`) with your language, voice, tracks and modules, or run the nightly
   agent with `--language`.
2. **GitHub App (optional).** Register a GitHub App under your account with device flow enabled and repository
   permission Contents: read and write, and install it on the data repository only. Copy
   `app/Config.example.xcconfig` to `app/Config.xcconfig` (gitignored) and set `GITHUB_CLIENT_ID`. Without it,
   paste a fine-grained token in Settings instead.
3. **Run on a phone.** Set `DEVELOPMENT_TEAM` in the same `Config.xcconfig`, and change the bundle id in
   `app/project.yml` from `com.example.languageowl` to one of your own.
4. **The nightly agent.** Run `agent/nightly-lesson.md` with Claude Code against a clone of your data
   repository, by hand first, then on a schedule of your choice.

## Limits and known issues

- No App Store build; it runs from Xcode on a simulator or on your own device.
- Speech uses the voices installed on the device, so quality depends on iOS: the default voices are robotic and
  the enhanced ones are a separate free download in iOS Settings.
- Content written by an agent can be grammatical and still not idiomatic. Sessions stay marked `unchecked` until a
  fluent speaker reads them, and every card and item has a "sounds off?" flag that goes back to the agent.
- The device-flow token renewal follows GitHub's documentation for GitHub App user tokens; it has been used, not
  load-tested.
- Sample mode resets a sample course each time you switch to it, by design.
- Images live in the learner's GitHub repository, so ten photos a day add up (roughly 0.5 to 1.2 MB each). There
  is no automatic clean-up.
- The agent's reading of an image is only as good as the model's reading of that image: small or blurred text may
  be missed or misread. `fromImages` in the reply shows what it read, so the learner can check.
- The sample day-6 session shows what the agent writes from an image; it was written for this repository, not
  produced by a live agent run.

## License

Code: MIT (`LICENSE`). Sample courses: CC BY 4.0 (`sample-course/LICENSE`).
