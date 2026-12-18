"""Keep the shipped example, schema and the CLI in sync."""

import io
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

import desk
from project_store import read, save


class CuratedTests(unittest.TestCase):
    def test_demo_references_actual_lines(self):
        from curated_schema import schema

        self.assertEqual(read(desk.ROOT / "overview.schema.json"), schema)
        demo = read(desk.ROOT / "demo.json")
        desk.check(demo)
        for page in demo["pages"]:
            for excerpt in page["excerpts"]:
                source = (desk.ROOT / excerpt["file"]).read_text("utf8").splitlines()
                start = excerpt["start"] - 1
                self.assertEqual(
                    excerpt["lines"], source[start : start + len(excerpt["lines"])]
                )

    def test_cli_inspects_both_formats_and_protects_reviews(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(desk, "P", Path(tmp)):
            folder = desk.P / "diff-test"
            work = folder / "version"
            work.mkdir(parents=True)
            save(
                folder / "scene.json",
                {"version": "version", "title": "Review", "format": "file-diff-v1"},
            )
            save(
                work / "navigation.json",
                {
                    "paths": [{"path": "src/a", "spread": 0}],
                    "spreads": [{"part": 1, "group": "Application", "files": 1}],
                },
            )
            (desk.P / "manual").mkdir()
            save(desk.P / "manual" / "scene.json", {"title": "Map"})
            output = io.StringIO()
            with redirect_stdout(output):
                desk.main("list")
                desk.main("pages", "diff-test")
                desk.main("boards", "diff-test")
            for expected in [
                "manual Map",
                "diff-test Review",
                "1 src/a",
                "Application 1",
            ]:
                self.assertIn(expected, output.getvalue())
            with self.assertRaisesRegex(ValueError, "saved GitHub diff"):
                desk.main("apply", "diff-test", "ignored.json")
