"""Tests for tools/check_session.py: the sample courses pass, and each rule refuses input that breaks it.

    python3 -m unittest discover -s tools/tests -v
"""
import copy
import json
import pathlib
import shutil
import subprocess
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parent.parent
sys.path.insert(0, str(REPO / "tools"))

import check_session as cs  # noqa: E402
from schemalite import Validator, unsupported_keywords  # noqa: E402

ES = REPO / "sample-course" / "spanish-a2"
V = cs.load_validators()


def read(p):
    return json.loads(pathlib.Path(p).read_text(encoding="utf-8"))


COURSE = read(ES / "course.json")
DAY1 = read(ES / "sessions" / "2026-12-01.json")


def problems(day):
    return cs.check_session(day, COURSE, V)


def rules(day):
    return {p.split(":")[0] for p in problems(day)}


class SampleCourses(unittest.TestCase):
    def test_both_sample_courses_pass(self):
        for folder in ("spanish-a2", "french-a1"):
            report = cs.check_folder(REPO / "sample-course" / folder, V)
            bad = [(p, x) for p, x in report if x]
            self.assertEqual(bad, [], folder)

    def test_cli_exits_zero_on_the_spanish_sample(self):
        r = subprocess.run([sys.executable, str(REPO / "tools" / "check_session.py"), str(ES)], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_the_sample_files_match_the_generator(self):
        r = subprocess.run([sys.executable, str(REPO / "tools" / "build_sample_course.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_no_session_carries_a_textbook_unit_field(self):
        for p in (REPO / "sample-course").rglob("*.json"):
            self.assertNotIn('"unit"', p.read_text(encoding="utf-8"), p)


class BrokenFixture(unittest.TestCase):
    def test_cli_refuses_the_broken_fixture(self):
        r = subprocess.run([sys.executable, str(REPO / "tools" / "check_session.py"), "--course", str(ES / "course.json"),
                            str(HERE / "fixtures" / "broken-session.json")], capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        for rule in ("R1", "R4", "R7", "R9", "R10"):
            self.assertIn(f": {rule}:", r.stdout, rule)


class Rules(unittest.TestCase):
    def setUp(self):
        self.day = copy.deepcopy(DAY1)

    def test_clean_day_has_no_problems(self):
        self.assertEqual(problems(self.day), [])

    def test_schema_refuses_an_unknown_key(self):
        self.day["unit"] = 6
        self.assertTrue(any(p.startswith("schema") for p in problems(self.day)))

    def test_r1_front_containing_the_back(self):
        c = self.day["flashcards"][0]
        c["front"] = c["front"] + " " + c["back"]
        self.assertIn("R1", rules(self.day))

    def test_r1_stem_showing_an_accepted_answer(self):
        i = self.day["activities"][1]["items"][0]
        i["source"] = i["accept"][0]
        self.assertIn("R1", rules(self.day))

    def test_r2_duplicate_ids(self):
        self.day["activities"][0]["items"][1]["id"] = self.day["activities"][0]["items"][0]["id"]
        self.assertIn("R2", rules(self.day))

    def test_r2_an_id_that_changes_content_across_days(self):
        later = copy.deepcopy(DAY1)
        later["date"] = "2026-12-09"
        later["flashcards"][0]["back"] = "Algo distinto."
        self.assertTrue(cs.cross_session({"2026-12-01": DAY1, "2026-12-09": later}))

    def test_r3_unreferenced_card(self):
        self.day["blocks"][0]["refs"].pop()
        self.assertIn("R3", rules(self.day))

    def test_r4_minutes(self):
        self.day["targetMinutes"] += 1
        self.assertIn("R4", rules(self.day))

    def test_r5_answer_not_an_option(self):
        self.day["activities"][0]["items"][0]["answer"] = "otra"
        self.assertIn("R5", rules(self.day))

    def test_r6_answers_for_a_missing_session(self):
        a = read(ES / "answers" / "2026-12-01.json")
        a["sessionDate"] = "2027-01-01"
        self.assertTrue(any(p.startswith("R6") for p in cs.check_answers(a, COURSE, {"2026-12-01": DAY1}, V)))

    def test_r7_agent_cannot_claim_native_checked(self):
        self.day["generatedBy"] = "nightly-agent"
        self.day["reviewStatus"] = "native-checked"
        self.assertIn("R7", rules(self.day))

    def test_r8_long_grammar_note(self):
        self.day["grammarNote"] = "One. Two. Three."
        self.assertIn("R8", rules(self.day))

    def test_r9_unknown_track_and_too_few_tracks(self):
        self.day["flashcards"][0]["track"] = "astronomy"
        self.assertIn("R9", rules(self.day))
        day = copy.deepcopy(DAY1)
        for x in day["flashcards"] + [i for a in day["activities"] for i in a["items"]] + day["journal"]:
            if "track" in x:
                x["track"] = "work"
        self.assertIn("R9", rules(day))

    def test_r9_module_must_exist(self):
        self.day["moduleId"] = "unit-6"
        self.assertIn("R9", rules(self.day))

    def test_r10_target_shown_elsewhere(self):
        self.day["journal"][0]["prompt"] += " ¿Llamé bien?"
        self.assertIn("R10", rules(self.day))

    def test_r10_graded_item_without_target(self):
        del self.day["activities"][0]["items"][0]["target"]
        self.assertTrue(problems(self.day))

    def test_r11_primary_track_outnumbered(self):
        for a in self.day["activities"]:
            for i in a["items"]:
                if i["track"] == "work":
                    i["track"] = "travel"
        self.assertIn("R11", rules(self.day))

    def test_r12_hint_gives_the_answer(self):
        c = self.day["flashcards"][0]
        c["hints"] = ["it is " + c["target"]]
        self.assertIn("R12", rules(self.day))

    def test_r13_capture_without_a_reply(self):
        a = read(ES / "answers" / "2026-12-01.json")
        c = read(ES / "corrections" / "2026-12-01.json")
        c["captureReplies"] = []
        self.assertTrue(any(p.startswith("R13") for p in cs.check_corrections(c, COURSE, {"2026-12-01": a}, V)))

    def test_first_day_card_cap(self):
        extra = copy.deepcopy(self.day["flashcards"][0])
        for n in range(3):
            c = copy.deepcopy(extra)
            c.update(id=f"card-extra-{n}x", front=f"Extra {n}", back=f"Extra back {n}", target=f"extrax{n}")
            self.day["flashcards"].append(c)
            self.day["blocks"][0]["refs"].append(c["id"])
        self.assertIn("cap", rules(self.day))


CAP = "cap-20261205-2010-b7c8"


class Images(unittest.TestCase):
    """R14 (images on a note) and R15 (cards made from a note)."""

    def setUp(self):
        self.answers = read(ES / "answers" / "2026-12-05.json")
        self.cap = next(c for c in self.answers["captures"] if c["id"] == CAP)
        self.tmp = pathlib.Path(tempfile.mkdtemp())
        self.repo = self.tmp / "spanish-a2"
        shutil.copytree(ES, self.repo)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def r14(self, root=None):
        return [p for p in cs.check_images(self.answers, root) if p.startswith("R14")]

    def folder_problems(self):
        return [x for _, xs in cs.check_folder(self.repo, V) for x in xs]

    def test_the_sample_note_has_one_image_that_passes(self):
        self.assertEqual(len(self.cap["images"]), 1)
        self.assertEqual(self.r14(ES), [])
        self.assertEqual(cs.jpeg_size((ES / self.cap["images"][0]["path"]).read_bytes()), (900, 1200))

    def test_schema_refuses_eleven_images_and_a_path_outside_answers_images(self):
        self.cap["images"] = [{"path": f"answers/images/2026-12-05/{CAP}-{n}.jpg"} for n in range(1, 11)]
        self.assertEqual(V["answers"].errors(self.answers), [])
        self.cap["images"].append({"path": f"answers/images/2026-12-05/{CAP}-1.jpg"})
        self.assertTrue(V["answers"].errors(self.answers))
        self.cap["images"] = [{"path": f"sessions/{CAP}-1.jpg"}]
        self.assertTrue(V["answers"].errors(self.answers))
        self.cap["images"] = [{"path": f"answers/images/2026-12-05/{CAP}-1.png"}]
        self.assertTrue(V["answers"].errors(self.answers))

    def test_r14_image_in_another_days_folder(self):
        self.cap["images"][0]["path"] = f"answers/images/2026-12-04/{CAP}-1.jpg"
        self.assertTrue(any("not in answers/images/2026-12-05" in p for p in self.r14()))

    def test_r14_image_not_named_after_its_note(self):
        self.cap["images"][0]["path"] = "answers/images/2026-12-05/cap-20261205-0000-zzzz-1.jpg"
        self.assertTrue(any("not named after the note" in p for p in self.r14()))

    def test_r14_the_same_image_listed_twice(self):
        self.cap["images"].append(dict(self.cap["images"][0]))
        self.assertTrue(any("listed twice" in p for p in self.r14()))

    def test_r14_missing_file_in_folder_mode(self):
        (self.repo / self.cap["images"][0]["path"]).unlink()
        self.assertTrue(any(p.startswith("R14") and "missing" in p for p in self.folder_problems()))

    def test_r14_a_file_that_is_not_a_jpeg(self):
        (self.repo / self.cap["images"][0]["path"]).write_bytes(b"\x89PNG\r\n\x1a\n" + b"0" * 100)
        self.assertTrue(any("not a JPEG" in p for p in self.folder_problems()))

    def test_r14_an_image_too_large(self):
        f = self.repo / self.cap["images"][0]["path"]
        data = bytearray(f.read_bytes())
        i = data.index(b"\xff\xc0")  # baseline start-of-frame: height then width
        data[i + 5:i + 7] = (2400).to_bytes(2, "big")
        f.write_bytes(bytes(data) + b"\0" * 2_000_001)
        problems = self.folder_problems()
        self.assertTrue(any("longest side" in p for p in problems))
        self.assertTrue(any("bytes; at most" in p for p in problems))

    def test_r14_from_images_only_on_a_note_with_images(self):
        a = read(ES / "answers" / "2026-12-04.json")
        c = read(ES / "corrections" / "2026-12-04.json")
        c["captureReplies"][0]["fromImages"] = ["algo"]
        self.assertTrue(any(p.startswith("R14") for p in cs.check_corrections(c, COURSE, {"2026-12-04": a}, V)))

    def test_r15_card_naming_a_note_that_does_not_exist_yet(self):
        sessions = {d: read(ES / "sessions" / f"{d}.json") for d in ("2026-12-05", "2026-12-06")}
        answers = {"2026-12-05": self.answers}
        self.assertEqual(cs.capture_refs(sessions, answers), [])
        self.assertTrue(cs.capture_refs(sessions, {}))
        sessions["2026-12-06"]["date"] = "2026-12-05"
        self.assertTrue(cs.capture_refs({"2026-12-05": sessions["2026-12-06"]}, answers), "a note from the same day is too late")

    def test_the_day_after_the_photo_drills_what_it_showed(self):
        day6 = read(ES / "sessions" / "2026-12-06.json")
        reply = next(r for r in read(ES / "corrections" / "2026-12-05.json")["captureReplies"] if r["captureId"] == CAP)
        from_note = [c for c in day6["flashcards"] if c.get("captureRef") == CAP]
        self.assertGreaterEqual(len(from_note), 3)
        shown = " ".join(reply["fromImages"])
        for c in from_note:
            self.assertTrue(cs.has_word(c["target"], shown), c["target"])
        self.assertEqual(cs.check_session(day6, COURSE, V), [])


class Schemas(unittest.TestCase):
    def test_every_schema_uses_only_supported_keywords(self):
        for p in (REPO / "schema").glob("*.json"):
            self.assertEqual(unsupported_keywords(read(p)), [], p.name)

    def test_validator_refuses_an_unknown_keyword(self):
        with self.assertRaises(ValueError):
            Validator({"type": "object", "oneOf": []})


if __name__ == "__main__":
    unittest.main()
