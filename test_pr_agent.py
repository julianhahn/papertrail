import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import acp_client
import pr_agent

URL = "https://github.com/example/papertrail-demo/pull/42"
PR = {
    "number": 42,
    "title": "Send the rename through the API",
    "changed_files": 2,
    "base": {"ref": "main", "sha": "b" * 40},
    "head": {"sha": "a" * 40},
}
FILES = [
    {
        "filename": "editor.ts",
        "patch": "@@ -12,2 +12,2 @@\n const id = selected.id\n-write(id)\n+api.rename(id)",
    },
    {
        "filename": "api.ts",
        "patch": "@@ -0,0 +1,2 @@\n+function rename(id) {\n+  return repository.rename(id) }",
    },
]
PLAN = {
    "answer": "The editor now asks the API to rename the selected entry.",
    "pairs": [
        {
            "title": "Rename",
            "before": [1, 12, 13, "The client writes directly."],
            "after": [1, 12, 13, "The API owns the write."],
        }
    ],
    "runtime": [
        {
            "title": "Editor",
            "kind": "browser",
            "host": "Web app",
            "entry": "Rename",
            "source": [1, 12, 13, "Request"],
        },
        {
            "title": "Rename",
            "kind": "cloud-run-service",
            "host": "API",
            "entry": "Rename",
            "source": [2, 1, 2, "Write"],
        },
    ],
    "links": [[1, 13, 2, 1, "rpc", "Rename"]],
}


def fake_adapter():
    menus = [
        {
            "id": key,
            "currentValue": values[0],
            "options": [{"value": v, "name": v} for v in values],
        }
        for key, values in [
            ("model", ["first", "second"]),
            ("reasoning_effort", ["low", "high"]),
            ("fast-mode", ["off", "on"]),
        ]
    ]
    for line in sys.stdin:
        request = json.loads(line)
        method = request["method"]
        with open("methods", "a") as out:
            print(method, file=out)
        if method == "initialize":
            result = {"protocolVersion": 1, "agentCapabilities": {"loadSession": True}}
        elif method == "session/new":
            result = {"sessionId": "stable", "configOptions": menus}
        elif method == "session/load":
            if Path("reject").exists():
                print(
                    json.dumps({"id": request["id"], "error": {"message": "expired"}}),
                    flush=True,
                )
                continue
            assert request["params"]["sessionId"] == "stable"
            result = {"configOptions": menus}
        elif method == "session/set_config_option":
            assert request["params"]["sessionId"] == "stable"
            for opt in menus:
                if opt["id"] == request["params"]["configId"]:
                    opt["currentValue"] = request["params"]["value"]
            result = {"configOptions": menus}
        elif method == "session/prompt":
            assert request["params"]["sessionId"] == "stable"
            answer = (
                json.dumps(PLAN)
                if "ONLY one JSON" in request["params"]["prompt"][0]["text"]
                else "Same PR"
            )
            for part in [answer[:4], answer[4:]]:
                update = {
                    "sessionUpdate": "agent_message_chunk",
                    "content": {"type": "text", "text": part},
                }
                print(
                    json.dumps(
                        {
                            "method": "session/update",
                            "params": {"sessionId": "stable", "update": update},
                        }
                    )
                )
            result = {"stopReason": "end_turn"}
        print(json.dumps({"id": request["id"], "result": result}), flush=True)


def fake_agent(provider, folder, progress):
    return acp_client.Agent(
        provider,
        folder,
        progress,
        [sys.executable, str(Path(__file__).resolve()), "adapter"],
    )


class TestPR(unittest.TestCase):
    def test_resume_no_fallback(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            (folder / "work").mkdir()

            def ask():
                agent = fake_agent("Codex", folder, lambda text: None)
                try:
                    return agent.turn("Question")
                finally:
                    agent.close()

            self.assertEqual(ask(), "Same PR")
            self.assertEqual(ask(), "Same PR")
            (folder / "work/reject").touch()
            with self.assertRaisesRegex(RuntimeError, "expired"):
                ask()
            methods = (folder / "work/methods").read_text().splitlines()
            self.assertEqual(methods.count("session/new"), 1)
            self.assertEqual(methods.count("session/load"), 2)

    def test_render(self):
        import desk

        with (
            tempfile.TemporaryDirectory() as tmp,
            patch.object(desk, "P", Path(tmp)),
            patch.object(pr_agent, "evidence", return_value=(PR, FILES)),
        ):
            folder = Path(tmp)
            (folder / "work").mkdir()
            req = {
                "provider": "Codex",
                "url": URL,
                "question": "Explain",
                "build": True,
            }
            req["_preview"] = folder / "preview.json"
            result = pr_agent.perform(req, folder, lambda text: None, fake_agent)
            preview = desk.read(req["_preview"])
            scene = desk.read(folder / result["project"] / "scene.json")
            self.assertEqual(preview["version"], scene["version"])
            self.assertEqual(preview["total"], len(scene["pages"]))
            for page, final in zip(preview["pages"], scene["pages"], strict=True):
                self.assertEqual(page, {k: v for k, v in final.items() if k != "links"})
            project = desk.read(folder / result["project"] / "overview.json")
            self.assertEqual(
                project["pages"][0]["excerpts"][0]["lines"][-1], "write(id)"
            )
            self.assertEqual(project["pages"][1]["excerpts"][0]["highlight"], [13])
            self.assertEqual(project["trace"], ["step1", "step2"])
            self.assertEqual(len(project["calls"]), 1)

    def test_revision_changed(self):
        changed = dict(PR, head={"sha": "c" * 40})
        with (
            patch.object(pr_agent, "github", side_effect=[PR, FILES, changed]),
            self.assertRaisesRegex(RuntimeError, "changed while loading"),
        ):
            pr_agent.evidence({"url": URL, "public": True})

    def test_wrong_github_account(self):
        with (
            patch.object(pr_agent, "github", return_value={"login": "other"}),
            self.assertRaisesRegex(RuntimeError, "differs"),
        ):
            pr_agent.evidence({"url": URL, "public": False, "account": "example"})

    def test_signed_out_before_fetch(self):
        with (
            patch.object(
                pr_agent,
                "check_claude",
                side_effect=RuntimeError("Authentication required"),
            ),
            patch.object(pr_agent, "evidence") as read_pr,
            self.assertRaises(RuntimeError),
        ):
            pr_agent.perform({"provider": "Claude"}, None, lambda text: None)
        read_pr.assert_not_called()

    def test_configuration_before_prompt_and_on_resume(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            (folder / "work").mkdir()

            def ask(effort):
                agent = fake_agent("Codex", folder, lambda text: None)
                try:
                    agent.turn(
                        "Question", {"model": "second", "effort": effort, "fast": "on"}
                    )
                finally:
                    agent.close()

            ask("high")
            ask("high")
            with self.assertRaisesRegex(RuntimeError, "Unsupported effort"):
                ask("unavailable")
            methods = (folder / "work/methods").read_text().splitlines()
            self.assertEqual(methods.count("session/new"), 1)
            self.assertEqual(methods.count("session/prompt"), 2)
            for i, method in enumerate(methods):
                if method == "session/prompt":
                    self.assertEqual(
                        methods[i - 3 : i], ["session/set_config_option"] * 3
                    )

    def test_claude_configuration(self):
        result = {
            "configOptions": [
                {
                    "id": key,
                    "currentValue": "on",
                    "options": [{"value": "on", "name": "On"}],
                }
                for key in ["model", "effort", "fast", "ultracode"]
            ]
        }
        self.assertEqual(set(acp_client.options(result)), {"model", "effort", "fast"})

    def test_bad_line(self):
        with self.assertRaises(KeyError):
            pr_agent.project(
                {"url": URL},
                PR,
                pr_agent.hunks(FILES)[0],
                dict(
                    PLAN,
                    pairs=[
                        {
                            "title": "Bad",
                            "before": [1, 30, 31, "No such lines"],
                            "after": None,
                        }
                    ],
                ),
            )


if __name__ == "__main__":
    if sys.argv[1:] == ["adapter"]:
        fake_adapter()
    else:
        unittest.main()
