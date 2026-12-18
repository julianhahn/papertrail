"""Offline contracts for indexing, GitHub snapshots and printed diff pages."""

import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from project_store import publish, read, save
from review.diff_layout import COLUMNS, PER_SPREAD, ROWS, layout, wrap
from review.diff_project import prepare
from review.github_source import evidence
from review.patches import lines
from review.repository_index import profile
from review.repository_rules import classify, discover
from review.repository_sources import git, local_sources, remote_sources

REPO = "example/shop"
REQUEST = {"url": f"https://github.com/{REPO}/pull/42", "public": True}
PR = {
    "title": "Checkout",
    "base": {"sha": "base"},
    "head": {"sha": "head"},
    "changed_files": 1,
}


def example():
    docs = {
        "docs/conventions.mdx": "Portable libraries use *-shared.",
        "apps/api/package.json": '{"dependencies":{"@store/cart":"workspace:*"}}',
        "packages/cart/package.json": '{"name":"@store/cart","nx":{"tags":["type:backend-service"]}}',
        "packages/cart/web/package.json": '{"nx":{"tags":["type:frontend-web"]}}',
        "packages/cart/payment-shared/package.json": "{}",
        "services/delivery/README.md": "# Delivery scheduler",
    }
    return discover(REPO, "abc", list(docs), docs)


def change(name="test.py", count=1):
    return {
        "filename": name,
        "status": "added",
        "additions": count,
        "deletions": 0,
        "patch": f"@@ -0,0 +1,{count} @@\n"
        + "\n".join(f"+row {i}" for i in range(count)),
    }


class RepositoryTests(unittest.TestCase):
    def test_single_app_root_tag_and_nested_package(self):
        docs = {
            "package.json": '{"nx":{"tags":["type:frontend-web"]}}',
            "src/api/package.json": '{"nx":{"tags":["type:backend-service"]}}',
        }
        index = discover(REPO, "head", [*docs, "src/main.ts", "docs/guide.md"], docs)
        self.assertEqual(classify(index, "src/main.ts")[1]["component"], "Web app")
        self.assertEqual(
            classify(index, "src/api/server.ts")[1]["component"], "API services"
        )
        self.assertEqual(
            classify(index, "docs/guide.md")[1]["component"], "Documentation"
        )

    def test_longest_match_and_evidence(self):
        index = example()
        self.assertEqual(index["markdown"], 2)
        for path, group in [
            ("packages/cart/index.ts", "API services"),
            ("packages/cart/web/index.ts", "Web app"),
            ("packages/cart/web/run.worker.ts", "Web workers"),
            ("packages/cart/web/service-worker.ts", "Service workers"),
            ("packages/cart/payment-shared/index.ts", "Shared libraries"),
            ("services/delivery/run.py", "Delivery scheduler"),
            ("packages/cartoon/a.ts", "Packages"),
            ("additions/sample", "additions"),
            ("Makefile", "Repository root"),
        ]:
            with self.subTest(path=path):
                self.assertEqual(classify(index, path)[1]["component"], group)
        rule = classify(index, "packages/cart/a.ts")[1]
        self.assertEqual(rule["consumers"], ["apps/api"])
        self.assertEqual(rule["evidence"], "packages/cart/package.json")
        self.assertEqual(
            classify(index, "packages/cart/payment-shared/a.ts")[1]["evidence"],
            "docs/conventions.mdx",
        )

    def test_named_apps_keep_their_own_runtime_and_explicit_tags_win(self):
        docs = {
            "apps/reports/package.json": '{"nx":{"tags":["type:frontend-web-entrypoint"]}}',
            "apps/auth/package.json": '{"nx":{"tags":["type:backend-service"]}}',
            "apps/auth/README.md": "# Authentication for a web app",
            "packages/tools-shared/package.json": "{}",
            "README.md": "The *-shared-extra convention",
        }
        index = discover(REPO, "abc", list(docs), docs)
        self.assertEqual(
            classify(index, "apps/reports/app.ts")[1]["component"], "Reports"
        )
        self.assertEqual(
            classify(index, "apps/reports/run.worker.ts")[1]["component"], "Web workers"
        )
        self.assertIn("Server", classify(index, "apps/auth/routes.ts")[1]["context"])
        self.assertNotEqual(
            classify(index, "packages/tools-shared/a.ts")[1]["component"],
            "Shared libraries",
        )

    @patch("review.repository_sources.github")
    @patch("review.repository_sources.gh_api")
    def test_remote_index_batches_and_filters_metadata(self, api, github):
        entries = [
            {"type": "blob", "mode": "100644", "path": f"docs/{i}.md", "sha": str(i)}
            for i in range(26)
        ]
        entries.extend(
            [
                dict(entries[0], path="src/main.py"),
                dict(entries[0], mode="120000", path="alias.md"),
            ]
        )
        github.return_value = {"tree": entries}
        api.return_value = {
            "data": {"repository": {f"p{i}": {"text": "content"} for i in range(25)}}
        }
        _, paths, metadata = remote_sources(REPO, "head", False)
        self.assertEqual(len(metadata), 26)
        self.assertNotIn("alias.md", paths)
        self.assertNotIn("src/main.py", metadata)
        self.assertEqual(api.call_count, 2)

    @patch("review.repository_sources.github", return_value={"truncated": True})
    def test_rejects_truncated_tree(self, _):
        with self.assertRaisesRegex(RuntimeError, "truncated"):
            remote_sources(REPO, "base", True)

    def test_only_committed_metadata_for_matching_remote(self):
        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(Path, "home", return_value=Path(tmp)),
        ):
            root = Path(tmp) / "shop"
            root.mkdir()
            git(root, "init")
            git(root, "remote", "add", "origin", f"git@github.com:{REPO}.git")
            (root / "README.md").write_text("committed")
            (root / "script.py").write_text("ignore")
            git(root, "add", ".")
            git(
                root,
                "-c",
                "user.name=Tester",
                "-c",
                "user.email=test@example.org",
                "-c",
                "commit.gpgsign=false",
                "commit",
                "-m",
                "fixture",
            )
            (root / "README.md").write_text("edited")
            (root / "private.md").write_text("untracked")
            revision, paths, docs = local_sources(REPO)
            self.assertTrue(revision)
            self.assertIn("script.py", paths)
            self.assertEqual(docs, {"README.md": "committed"})
            self.assertIsNone(local_sources("different/shop"))

    @patch("review.repository_index.local_sources", return_value=("v1", ["src/a"], {}))
    def test_profile_is_reused_and_can_be_refreshed(self, source):
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            self.assertEqual(profile(REPO, directory), profile(REPO.upper(), directory))
            source.assert_called_once()
            source.return_value = ("v2", [], {})
            self.assertEqual(profile(REPO, directory, refresh=True)["revision"], "v2")
            next(directory.glob("*.json")).write_text("{")
            self.assertEqual(profile(REPO, directory)["revision"], "v2")


class PatchTests(unittest.TestCase):
    def test_line_numbers_rename_and_multiple_hunks(self):
        file = {
            "previous_filename": "old",
            "patch": "@@ -8,2 +8,2 @@ fn\n-old\n+new\n same\n@@ -40 +41 @@\n-end\n+done",
        }
        rows = list(lines(file))
        self.assertEqual(rows[0][3], "From old")
        self.assertEqual(rows[2][:3], ("8", "", "remove"))
        self.assertEqual(rows[3][:3], ("", "8", "add"))
        self.assertEqual(rows[4][:3], ("9", "9", "context"))
        self.assertEqual(rows[-1][:3], ("", "41", "add"))

    def test_unavailable_and_incomplete(self):
        for file in [{}, dict(change(), additions=2)]:
            self.assertEqual(list(lines(file))[-1][2], "warning")
        self.assertEqual(
            next(iter(lines({"status": "renamed", "changes": 0})))[2], "info"
        )

    def test_printed_totals_count_numbered_changes_across_spreads(self):
        file = change(count=57)
        file["patch"] = file["patch"].replace("+row", "+" + "x" * COLUMNS + " row")
        pages = [
            page for spread in layout([file], example()) for page in spread["pages"]
        ]
        self.assertGreater(len(pages), PER_SPREAD)
        numbered = [
            int(new)
            for page in pages
            for _, new, kind, _ in page["rows"]
            if kind == "add" and new
        ]
        self.assertEqual(numbered, list(range(1, 58)))

    def test_wrapping_preserves_contents_and_numbers_once(self):
        text = "+" + "x" * COLUMNS * 2
        rows = list(wrap([("", "12", "add", text)]))
        self.assertEqual("".join(row[3] for row in rows), text)
        self.assertEqual([row[1] for row in rows], ["12", "", ""])

    def test_every_file_and_line_once_sorted_by_component(self):
        files = [
            change("packages/cart/web/ui.ts"),
            change("packages/cart/a.ts", 145),
            change("packages/cart/a.spec.ts"),
        ]
        spreads = list(layout(files, example()))
        self.assertEqual(spreads, list(layout(reversed(files), example())))
        self.assertTrue(all(1 <= len(s["pages"]) <= PER_SPREAD for s in spreads))
        pages = [page for s in spreads for page in s["pages"]]
        self.assertEqual(
            {p["path"] for p in pages if p["part"] == 1}, {f["filename"] for f in files}
        )
        self.assertTrue(all(len(p["rows"]) <= ROWS for p in pages))
        self.assertTrue(pages[0]["context"].startswith("Tests"))
        self.assertEqual(sum(r[2] == "add" for p in pages for r in p["rows"]), 147)


class ReviewTests(unittest.TestCase):
    @patch("review.github_source.github")
    def test_reads_more_than_one_page_and_rechecks_snapshot(self, github):
        pr = dict(PR, changed_files=101)
        github.side_effect = [pr, [{}] * 100, [{}], pr]
        self.assertEqual(len(evidence(REQUEST)[1]), 101)
        github.side_effect = [PR, [{}], dict(PR, head={"sha": "changed"})]
        with self.assertRaisesRegex(RuntimeError, "changed while loading"):
            evidence(REQUEST)

    @patch(
        "review.diff_project.evidence",
        return_value=(dict(PR, changed_files=2), [change()]),
    )
    def test_no_partial_inventory(self, _):
        with self.assertRaisesRegex(ValueError, "1 of 2"):
            prepare(REQUEST, None, lambda _: None)

    @patch("review.diff_project.onboard", return_value=example())
    @patch("review.diff_project.evidence", return_value=(PR, [change(count=175)]))
    def test_cache_hit_and_repair(self, fetch, _):
        with tempfile.TemporaryDirectory() as tmp:

            def build():
                folder = Path(tmp) / prepare(REQUEST, Path(tmp), lambda _: None)
                return folder / read(folder / "scene.json")["version"]

            first = build()
            self.assertEqual(first, build())
            nav = read(first / "navigation.json")
            self.assertEqual(len(nav["paths"]), 1)
            self.assertGreater(len(nav["spreads"]), 1)
            (first / "spread-1.json").unlink()
            second = build()
            self.assertNotEqual(first, second)
            fetch.return_value = (dict(PR, head={"sha": "new"}), [change()])
            self.assertNotEqual(second, build())

    def test_interrupted_write_keeps_previous_scene(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            save(folder / "scene.json", {"version": "previous"})
            with self.assertRaises(OSError), publish(folder) as work:
                raise OSError("interrupted")
            self.assertFalse(work.exists())
            self.assertEqual(read(folder / "scene.json")["version"], "previous")
