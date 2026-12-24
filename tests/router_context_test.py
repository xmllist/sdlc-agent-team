"""Offline checks for the context and usage of the direct reviewer. Run: python3 -I -B tests/router_context_test.py"""
import contextlib
import io
import json
import runpy
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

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

    def test_task_block_ends_at_the_next_task_or_heading(self):
        plan = """## Hard rules
- Rule
## 6. Bất biến / Invariants
- Balance
## Threat model
- Spoofing
## Tasks
**M0-T1** Bold task

- Must not touch waivers

**M0-T2** Next task
- Other limit
- M0-T3 Loose item

  - Nested limit

  Second paragraph
- M0-T4 Last item

Unrelated prose
"""
        bold, loose, last = (compact(plan, task) for task in ("M0-T1", "M0-T3", "M0-T4"))
        self.assertIn("- Must not touch waivers", bold)
        self.assertNotIn("Other limit", bold)
        for kept in ("  - Nested limit", "  Second paragraph"):
            self.assertIn(kept, loose)
        self.assertNotIn("Last item", loose)
        self.assertNotIn("Unrelated prose", last)
        self.assertNotIn("- Rule", last)

    def test_paragraphs_are_kept_whole_and_unrelated_prose_is_dropped(self):
        plan = PLAN + """
Unrelated prose

- Other list

Ledger writes stay idempotent for
M0-T7 and its retries.
More of the same rule.

Another paragraph
- Parent rule
  - Applies to M0-T8
"""
        own = compact(plan, "M0-T60")
        self.assertIn("M0-T60 AC: Bundle registration.", own)
        for dropped in ("Unrelated prose", "Other list", "Ledger writes"):
            self.assertNotIn(dropped, own)
        mention = compact(plan, "M0-T7")
        self.assertIn("Ledger writes stay idempotent for\nM0-T7 and its retries.\nMore of the same rule.\n", mention)
        self.assertNotIn("Another paragraph", mention)
        self.assertIn("- Parent rule\n  - Applies to M0-T8\n", compact(plan, "M0-T8"))

    def test_a_task_about_invariants_is_not_the_core_section(self):
        plan = PLAN.replace("## 6. Invariants", "## 6. Rules").replace("### M0-T7 Heading task", "### M0-T7 Add invariants lint")
        self.assertEqual(compact(plan, "M0-T60"), plan)

    def test_request_uses_the_given_commit_and_the_raw_schema(self):
        answer = {"summary": "OK", "findings": [], "not_checked": [],
                  "ac_coverage": [{"ac": "AC1: x", "status": "covered", "evidence": "diff"}]}
        reply = {"model": "glm-5.3", "choices": [{"finish_reason": "stop", "message": {"content": json.dumps(answer)}}]}
        with tempfile.TemporaryDirectory() as root:
            def git(*args):
                return subprocess.check_output(["git", "-C", root, "-c", "user.name=Test", "-c", "user.email=test@example.org",
                                                *args], text=True).strip()
            git("init", "-q")
            (Path(root) / "docs").mkdir()
            for text in (PLAN, PLAN.replace("Balance equals entries", "Anything goes")):
                (Path(root) / "docs/PLAN.md").write_text(text)
                git("add", "docs")
                git("commit", "-qm", "plan")
            (Path(root) / "config.toml").write_text(
                '[model_providers.9router]\nbase_url = "http://127.0.0.1:20128/v1"\nexperimental_bearer_token = "synthetic"\n')
            out, err = io.StringIO(), io.StringIO()
            with mock.patch("http.client.HTTPConnection") as connection, mock.patch("sys.stdin", io.StringIO("diff text")), \
                    mock.patch("sys.argv", ["router", "glm/glm-5.3", root, "5", "1", root, git("rev-parse", "HEAD~1"), "M0-T60"]), \
                    contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                response = connection.return_value.getresponse.return_value.__enter__.return_value
                response.status = 200
                response.read.return_value = json.dumps(reply).encode()
                adapter["main"]()
                payload = json.loads(connection.return_value.request.call_args.args[2])
        system, user = (message["content"] for message in payload["messages"])
        self.assertTrue(user.startswith("diff text"))
        self.assertIn("Balance equals entries", user)
        self.assertNotIn("Anything goes", user)
        self.assertNotIn("Long narrative", user)
        # Output length sets the review time. The bound must not hide a blocking finding.
        self.assertIn("40 words", system)
        self.assertIn("every P0 and P1", system)
        self.assertIn("input or state", system)
        self.assertEqual(json.loads(out.getvalue()), answer)
        self.assertEqual(err.getvalue().strip(), "usage: unavailable")

    def test_usage_reports_provider_counts_only(self):
        counts = {"prompt_tokens": 12, "completion_tokens": 3, "total_tokens": 15}
        self.assertEqual(usage({"usage": {**counts, "note": "secret\nline"}}),
                         "usage: prompt_tokens=12 completion_tokens=3 total_tokens=15")
        for bad in ({}, {"usage": None}, {"usage": {**counts, "total_tokens": True}},
                    {"usage": {**counts, "prompt_tokens": -1}}, {"usage": {"prompt_tokens": "12"}}):
            self.assertEqual(usage(bad), "usage: unavailable")


if __name__ == "__main__":
    unittest.main()
