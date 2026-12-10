#!/usr/bin/env python3
"""Check course content before it is published: the contract between the nightly agent and the app.

Usage:
    python3 tools/check_session.py <course-folder>                    every file in a course or data repo
    python3 tools/check_session.py --course <course.json> <file> ...   single session/answers/corrections files

A course folder holds course.json and any of sessions/, answers/, corrections/ (the data-repo layout).
Each file is validated against its schema in schema/, then against the rules a JSON Schema cannot express:

  R1  No answer in a prompt: a card's front never contains its back or an accepted answer; an item's stem or
      source never shows an accepted answer or the choose answer (the base word in `lemma` is the one exception).
  R2  Ids are unique in a file, and an id seen in two sessions keeps the same content (front and back).
  R3  Blocks reference every card, activity and journal prompt exactly once, and nothing else.
  R4  Block minutes add up to targetMinutes.
  R5  A choose item's answer is one of its options; options are unique.
  R6  An answers file names a session that exists, and every id it reports is in that session.
  R7  A session written by the nightly agent never claims reviewStatus native-checked.
  R8  grammarNote is at most two sentences.
  R9  Every track id is one of the course's tracks; a session covers at least three tracks (or all of them, if the
      course has fewer) and includes the course's primaryTrack when it has one. moduleId names a course module.
  R10 Every card and graded item names its target; targets are unique in the session and none appears as a whole
      word anywhere else the learner sees before answering (grammarDetail is exempt: it shows after the activities).
  R11 The primaryTrack has at least as many graded activity items as any other track.
  R12 No hint gives its own card away (target, back or an accepted answer).
  R13 Every capture in an answers file gets exactly one reply in that day's corrections file.
  R14 Images on a note: each path sits under answers/images/<the note's day>/ and is named after the note's id;
      no path repeats. In folder mode each file exists, is a JPEG, is at most 2 MB and its longest side is at
      most 1600 px. A reply's fromImages list (what the agent read in them) belongs only to a note with images.
  R15 A card's captureRef names a note from an answers file dated before the card's session (folder mode).
  cap A first day (`_firstDay` key) has at most 8 cards.

Exit 0 = publishable, 1 = refused (every problem printed), 2 = usage error. Reads only.
"""
import json
import pathlib
import re
import sys
import unicodedata
from collections import Counter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from schemalite import Validator  # noqa: E402

SCHEMA_DIR = pathlib.Path(__file__).resolve().parent.parent / "schema"
NEW_CARD_CAP = 8
MAX_IMAGE_BYTES = 2_000_000
MAX_IMAGE_SIDE = 1600


def load_validators():
    return {k: Validator(json.loads((SCHEMA_DIR / f"{k}.schema.json").read_text(encoding="utf-8")))
            for k in ("course", "session", "answers", "corrections")}


def norm(text):
    text = unicodedata.normalize("NFD", (text or "").lower())
    return "".join(c for c in text if unicodedata.category(c) != "Mn")


def has_word(needle, hay):
    n = norm(needle).strip()
    if not n:
        return False
    return re.search(r"(?<![\w])" + re.escape(n) + r"(?![\w])", norm(hay)) is not None


def strip_final(s):
    return s.rstrip(".?!¿¡ ")


def graded(item):
    return "answer" in item or "accept" in item


def visible_texts(day):
    """(owner id, text) for everything the learner sees before answering; grammarDetail is exempt."""
    out = [("grammarNote", day.get("grammarNote", ""))]
    for g in day.get("grammarPoints", []):
        out.append(("grammarPoints", g["label"] + " " + g.get("example", "")))
    for c in day["flashcards"]:
        for t in [c["front"], c["back"], c.get("note", "")] + c.get("alsoAccepted", []) + c.get("hints", []) + c.get("chain", []):
            out.append((c["id"], t))
    for a in day["activities"]:
        out.append((a["id"], a.get("context", "")))
        for i in a["items"]:
            for t in [i.get("stem", ""), i.get("source", ""), i.get("explanation", ""), i.get("trigger", "")] + i.get("options", []) + i.get("chain", []):
                out.append((i["id"], t))
    for j in day["journal"]:
        out.append((j["id"], j["prompt"]))
    return out


def check_course(course, v):
    problems = [f"schema: {e}" for e in v["course"].errors(course)]
    if problems:
        return problems
    tracks = [t["id"] for t in course["tracks"]]
    if len(set(tracks)) != len(tracks):
        problems.append("course: duplicate track ids")
    if course.get("primaryTrack") and course["primaryTrack"] not in tracks:
        problems.append(f"course: primaryTrack '{course['primaryTrack']}' is not a track")
    mods = [m["id"] for m in course["modules"]]
    if len(set(mods)) != len(mods):
        problems.append("course: duplicate module ids")
    return problems


def check_session(day, course, v):
    problems = [f"schema: {e}" for e in v["session"].errors(day)]
    if problems:
        return problems
    if day["courseId"] != course["id"]:
        problems.append(f"courseId '{day['courseId']}' is not this course ('{course['id']}')")
    items = [i for a in day["activities"] for i in a["items"]]
    # R2 (within the file) and R3
    ids = [c["id"] for c in day["flashcards"]] + [a["id"] for a in day["activities"]] + [j["id"] for j in day["journal"]]
    refs = [r for b in day["blocks"] for r in b["refs"]]
    if Counter(ids) != Counter(refs):
        problems.append(f"R3: blocks and items differ: {sorted(set(ids) ^ set(refs)) or 'an id is referenced twice'}")
    dup = [k for k, n in Counter(ids + [i["id"] for i in items]).items() if n > 1]
    if dup:
        problems.append(f"R2: duplicate ids {dup}")
    # R4
    if sum(b["minutes"] for b in day["blocks"]) != day["targetMinutes"]:
        problems.append("R4: block minutes do not add up to targetMinutes")
    # R1 and R5
    for c in day["flashcards"]:
        for ans in [c["back"]] + c.get("alsoAccepted", []):
            if norm(strip_final(ans)) in norm(c["front"]):
                problems.append(f"R1: {c['id']} front contains its answer")
    for i in items:
        body = i.get("stem", "") + " " + i.get("source", "")
        shown = list(i.get("accept", []))
        if "answer" in i:
            shown.append(i["answer"])
            if i["answer"] not in i.get("options", []):
                problems.append(f"R5: {i['id']} answer is not an option")
            if len(set(i.get("options", []))) != len(i.get("options", [])):
                problems.append(f"R5: {i['id']} repeats an option")
        for ans in shown:
            if i.get("lemma") and norm(i["lemma"]) == norm(strip_final(ans)):
                continue
            if has_word(strip_final(ans), body):
                problems.append(f"R1: {i['id']} stem shows an answer")
                break
    # R7
    if day["generatedBy"] == "nightly-agent" and day["reviewStatus"] == "native-checked":
        problems.append("R7: an agent-written session cannot be native-checked")
    # R8
    note = day.get("grammarNote", "")
    if len([s for s in re.split(r"(?<=[.!?])\s+", note.strip()) if s]) > 2:
        problems.append("R8: grammarNote is longer than two sentences")
    # R9
    track_ids = {t["id"] for t in course["tracks"]}
    if day["moduleId"] not in {m["id"] for m in course["modules"]}:
        problems.append(f"R9: moduleId '{day['moduleId']}' is not a course module")
    for x in day["flashcards"] + items + day["journal"]:
        if x.get("track") and x["track"] not in track_ids:
            problems.append(f"R9: {x['id']} has unknown track '{x['track']}'")
    sits = Counter(x["track"] for x in day["flashcards"] + items + day["journal"] if x.get("track"))
    need = min(3, len(track_ids))
    primary = course.get("primaryTrack")
    if len(sits) < need or (primary and primary not in sits):
        problems.append(f"R9: needs at least {need} tracks{' including ' + primary if primary else ''}, has {sorted(sits)}")
    # R10
    targets = [(c["id"], c.get("target")) for c in day["flashcards"]] + [(i["id"], i.get("target")) for i in items if graded(i)]
    for owner, t in targets:
        if not t:
            problems.append(f"R10: {owner} has no target")
    for t, n in Counter(norm(t) for _, t in targets if t).items():
        if n > 1:
            problems.append(f"R10: target '{t}' is tested more than once")
    texts = visible_texts(day)
    for owner, t in targets:
        if not t:
            continue
        for other, text in texts:
            if other != owner and text and has_word(t, text):
                problems.append(f"R10: target '{t}' of {owner} is shown in {other}")
    # R11
    act = Counter(i["track"] for i in items if graded(i))
    if primary and act and act.get(primary, 0) < max(act.values()):
        problems.append(f"R11: {primary} has fewer graded activity items than another track: {dict(act)}")
    # R12
    for c in day["flashcards"]:
        for h in c.get("hints", []):
            if has_word(c["target"], h):
                problems.append(f"R12: a hint on {c['id']} shows its target '{c['target']}'")
            for ans in [c["back"]] + c.get("alsoAccepted", []):
                if norm(strip_final(ans)) in norm(h):
                    problems.append(f"R12: a hint on {c['id']} contains its answer")
    # cap
    if "_firstDay" in day and len(day["flashcards"]) > NEW_CARD_CAP:
        problems.append(f"cap: a first day has {len(day['flashcards'])} cards, cap is {NEW_CARD_CAP}")
    return problems


def jpeg_size(data):
    """(width, height) from a JPEG's start-of-frame marker, or None if the bytes are not a readable JPEG."""
    if data[:3] != b"\xff\xd8\xff":
        return None
    i = 2
    while i + 9 < len(data):
        if data[i] != 0xFF:
            return None
        marker = data[i + 1]
        if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        length = int.from_bytes(data[i + 2:i + 4], "big")
        if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
            return int.from_bytes(data[i + 7:i + 9], "big"), int.from_bytes(data[i + 5:i + 7], "big")
        i += 2 + length
    return None


def check_images(a, root=None):
    """R14 for one answers file. `root` is the data-repo folder; without it only the paths are checked."""
    problems, seen = [], set()
    for c in a.get("captures", []):
        day = c["at"][:10]
        for img in c.get("images", []):
            path = img["path"]
            name = path.rsplit("/", 1)[-1]
            if path.split("/")[2] != day:
                problems.append(f"R14: {c['id']} image {path} is not in answers/images/{day}/")
            if not name.startswith(c["id"] + "-"):
                problems.append(f"R14: {c['id']} image {path} is not named after the note")
            if path in seen:
                problems.append(f"R14: image {path} is listed twice")
            seen.add(path)
            if root is None:
                continue
            f = pathlib.Path(root) / path
            if not f.is_file():
                problems.append(f"R14: image {path} is missing from the repository")
                continue
            data = f.read_bytes()
            size = jpeg_size(data)
            if size is None:
                problems.append(f"R14: image {path} is not a JPEG")
            elif max(size) > MAX_IMAGE_SIDE:
                problems.append(f"R14: image {path} is {size[0]}x{size[1]}; longest side must be at most {MAX_IMAGE_SIDE}")
            if len(data) > MAX_IMAGE_BYTES:
                problems.append(f"R14: image {path} is {len(data)} bytes; at most {MAX_IMAGE_BYTES}")
    return problems


def check_answers(a, course, sessions, v, root=None):
    problems = [f"schema: {e}" for e in v["answers"].errors(a)]
    if problems:
        return problems
    if a["courseId"] != course["id"]:
        problems.append(f"courseId '{a['courseId']}' is not this course")
    s = sessions.get(a["sessionDate"])
    if s is None:
        return problems + [f"R6: no session file for {a['sessionDate']}"]
    known = {c["id"] for c in s["flashcards"]} | {i["id"] for act in s["activities"] for i in act["items"]} | {j["id"] for j in s["journal"]}
    # Cards met on earlier days come back as reviews, so a review may name any card the course has shown so far.
    earlier = {c["id"] for d, other in sessions.items() if d <= a["sessionDate"] for c in other["flashcards"]}
    for r in a["reviews"]:
        if r["itemId"] not in known | earlier:
            problems.append(f"R6: review of unknown card {r['itemId']}")
    for r in a["responses"]:
        if r["itemId"] not in known:
            problems.append(f"R6: response to unknown item {r['itemId']}")
    for j in a["journal"]:
        if j["promptId"] not in known:
            problems.append(f"R6: journal entry for unknown prompt {j['promptId']}")
    return problems + check_images(a, root)


def check_corrections(c, course, answers, v):
    problems = [f"schema: {e}" for e in v["corrections"].errors(c)]
    if problems:
        return problems
    a = answers.get(c["sessionDate"])
    if a is None:
        return problems + [f"no answers file for {c['sessionDate']}"]
    caps = [x["id"] for x in a.get("captures", [])]
    replies = Counter(r["captureId"] for r in c.get("captureReplies", []))
    for cid in caps:
        if replies.get(cid, 0) != 1:
            problems.append(f"R13: capture {cid} has {replies.get(cid, 0)} replies, needs exactly 1")
    for cid in replies:
        if cid not in caps:
            problems.append(f"R13: reply to unknown capture {cid}")
    with_images = {x["id"] for x in a.get("captures", []) if x.get("images")}
    for r in c.get("captureReplies", []):
        if r.get("fromImages") and r["captureId"] not in with_images:
            problems.append(f"R14: reply to {r['captureId']} lists fromImages but that note has no images")
    return problems


def capture_refs(sessions, answers):
    """R15: a card made from a note points at a note that already existed."""
    problems = []
    for d in sorted(sessions):
        for c in sessions[d]["flashcards"]:
            ref = c.get("captureRef")
            if ref and not any(ad < d and any(x["id"] == ref for x in a.get("captures", [])) for ad, a in answers.items()):
                problems.append(f"R15: {c['id']} in {d} names note {ref}, which no earlier answers file holds")
    return problems


def cross_session(sessions):
    """R2 across files: an id that returns keeps its content."""
    problems, seen = [], {}
    for d in sorted(sessions):
        for c in sessions[d]["flashcards"]:
            key = (c["front"], c["back"])
            if c["id"] in seen and seen[c["id"]][1] != key:
                problems.append(f"R2: {c['id']} changed content between {seen[c['id']][0]} and {d}")
            seen.setdefault(c["id"], (d, key))
    return problems


def read(path):
    return json.loads(pathlib.Path(path).read_text(encoding="utf-8"))


def check_folder(root, v):
    root = pathlib.Path(root)
    report = []
    course_path = root / "course.json"
    if not course_path.exists():
        return [(str(course_path), ["missing course.json"])]
    course = read(course_path)
    cp = check_course(course, v)
    report.append((str(course_path), cp))
    if cp:
        return report
    sessions, answers = {}, {}
    for p in sorted((root / "sessions").glob("*.json")):
        s = read(p)
        report.append((str(p), check_session(s, course, v)))
        sessions[s.get("date", p.stem)] = s
    report.append((str(root / "sessions"), cross_session(sessions)))
    for p in sorted((root / "answers").glob("*.json")):
        a = read(p)
        report.append((str(p), check_answers(a, course, sessions, v, root)))
        answers[a.get("sessionDate", p.stem)] = a
    report.append((str(root / "answers"), capture_refs(sessions, answers)))
    for p in sorted((root / "corrections").glob("*.json")):
        report.append((str(p), check_corrections(read(p), course, answers, v)))
    return report


def main(argv):
    v = load_validators()
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 2
    if argv[0] == "--course":
        if len(argv) < 3:
            print(__doc__)
            return 2
        course = read(argv[1])
        report = [(argv[1], check_course(course, v))]
        for p in argv[2:]:
            d = read(p)
            if d.get("kind") == "session":
                report.append((p, check_session(d, course, v)))
            else:
                report.append((p, [f"single-file mode checks sessions only; got kind {d.get('kind')!r}"]))
    else:
        report = []
        for folder in argv:
            report += check_folder(folder, v)
    bad = 0
    for path, problems in report:
        for line in problems:
            print(f"{path}: {line}")
        if pathlib.Path(path).suffix == ".json":
            print(f"{path}: {'REFUSED' if problems else 'ok'} ({len(problems)} problem(s))")
        bad += bool(problems)
    print("check_session:", "REFUSED" if bad else "all files publishable")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
