"""Offline checks for the context and usage of the direct reviewer. Run: python3 -I -B tests/router_context_test.py"""
import runpy
import unittest
from pathlib import Path

adapter = runpy.run_path(str(Path(__file__).parents[1] / "kit/.review/router-review.py"))
compact, usage = adapter["compact_plan"], adapter["usage_line"]

PLAN = """# Plan
Intro
## 1. Scope
Long narrative
## 6. Invariants
- Balance equals entries
```
## not a heading
```
- Kept after the fence
## 11. Tasks
- M0-T60 Faster proof. AC: Reduce time.
  Continuation of T60
- M0-T601 Other. AC: Other.
- M0-T60-A Stage. AC: Stage.
### M0-T7 Heading task
Body of T7
### M0-T8 Next
Body of T8
## 15. Threat model and controls
- Spoofing
## 19. Additions
M0-T60 AC: Bundle registration.
"""


class Context(unittest.TestCase):
    def test_core_sections_and_only_this_task(self):
        text = compact(PLAN, "M0-T60")
        for kept in ("- Balance equals entries", "- Kept after the fence", "- Spoofing", "Reduce time",
                     "  Continuation of T60", "M0-T60 AC: Bundle registration."):
            self.assertIn(kept, text)
        for dropped in ("Long narrative", "M0-T601", "M0-T60-A", "Body of T7"):
            self.assertNotIn(dropped, text)

    def test_heading_task_keeps_its_body(self):
        text = compact(PLAN, "M0-T7")
        self.assertIn("Body of T7", text)
        self.assertNotIn("Body of T8", text)

    def test_new_task_is_reported_as_absent(self):
        self.assertIn("M0-T99 is not in the base plan", compact(PLAN, "M0-T99"))

    def test_unrecognised_plan_is_sent_whole(self):
        for plan in (PLAN.replace("Invariants", "Rules"), PLAN.replace("Threat model", "Risks"),
                     PLAN.replace("- Spoofing\n", ""), "free text"):
            self.assertEqual(compact(plan, "M0-T60"), plan)
        self.assertEqual(compact(PLAN, ""), PLAN)

    def test_usage_reports_provider_counts_only(self):
        counts = {"prompt_tokens": 12, "completion_tokens": 3, "total_tokens": 15}
        self.assertEqual(usage({"usage": {**counts, "note": "secret\nline"}}),
                         "usage: prompt_tokens=12 completion_tokens=3 total_tokens=15")
        for bad in ({}, {"usage": None}, {"usage": {**counts, "total_tokens": True}},
                    {"usage": {**counts, "prompt_tokens": -1}}, {"usage": {"prompt_tokens": "12"}}):
            self.assertEqual(usage(bad), "usage: unavailable")


if __name__ == "__main__":
    unittest.main()
