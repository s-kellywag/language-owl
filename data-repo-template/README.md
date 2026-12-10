# Data repository template

Copy this folder into a new **private** GitHub repository of your own. It is the only place your answers live.

```
course.json                   you write it once (or ask the nightly agent to, with --language); the app reads it
sessions/YYYY-MM-DD.json      the nightly agent writes; the app reads
answers/YYYY-MM-DD.json       the app writes; the nightly agent reads (never edits)
answers/images/YYYY-MM-DD/    images attached to notes (JPEG, at most 10 a note); the app writes, the agent reads
corrections/YYYY-MM-DD.json   the nightly agent writes; the app reads
state/error-log.json          the nightly agent only
```

1. Create `course.json`: copy `../sample-course/spanish-a2/course.json` and change the language, voice, tracks
   and modules, or run the nightly agent once with `--language` and let it write one.
2. Run the agent once by hand to write your first `sessions/<today>.json`.
3. In the app: Settings, Course, "My data repository", type `owner/name`, then sign in with GitHub or paste a
   fine-grained token limited to Contents read and write on this one repository.
4. Check everything with `python3 tools/check_session.py <this folder>` from the app repository.
