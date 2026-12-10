# Sample courses

Two courses written from scratch for this repository, CC BY 4.0 (see `LICENSE`). No textbook was used.
The learner is fictional and every name in a dialogue is invented.

- `spanish-a2/`: six days (preterite, imperfect, plans, advice). Days 1 to 5 have the fictional learner's
  answers, the nightly agent's corrections and `state/error-log.json`. On day 5 the learner attaches an image to
  a "Drill this" note: `answers/images/2026-12-05/`, a set-menu board from an invented eatery, drawn by
  `tools/make_sample_image.py` (no photo). Day 6 is the next morning's session, with cards built from the board.
- `french-a1/`: one day, to show the app is language-agnostic: the voice, the tab names and the greeting change
  with no code change.
- `courses.json`: the order the app lists them in.

These files are generated. Edit `tools/build_sample_course.py`, then run it and the checker:

    python3 tools/build_sample_course.py
    python3 tools/make_sample_image.py     # only if you change the image; needs Pillow
    python3 tools/check_session.py sample-course/spanish-a2 sample-course/french-a1
