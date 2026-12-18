"""Atomic JSON writes and version directories shared by desk builders."""

import json
import re
import shutil
import uuid
from contextlib import contextmanager
from pathlib import Path


def read(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))


def save(path, data):
    temp = path.with_suffix("." + uuid.uuid4().hex + ".tmp")
    try:
        temp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf8")
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


@contextmanager
def publish(folder):
    """Callers write assets first and replace scene.json as their final operation."""
    work = folder / uuid.uuid4().hex
    work.mkdir(parents=True)
    try:
        yield work
    except Exception:
        shutil.rmtree(work, ignore_errors=True)
        raise
    versions = [
        d
        for d in folder.iterdir()
        if re.fullmatch("[0-9a-f]{32}", d.name)
        and d.is_dir()
        and not d.is_symlink()
        and not d.is_junction()
        and (d / "overview.json").is_file()
        and d != work
    ]
    for old in sorted(versions, key=lambda d: d.stat().st_mtime, reverse=True)[1:]:
        shutil.rmtree(old, ignore_errors=True)


def run_job(handler):
    """Shared process boundary for the Godot file-based job protocol."""
    import sys

    job = Path(sys.argv[1]).resolve()
    try:
        result = handler(job)
    except FileNotFoundError:
        result = {
            "error": "Missing local dependency. Check GitHub CLI, Python packages and optional chat adapters."
        }
    except Exception as exc:  # noqa: BLE001 - display failures in the desktop app
        result = {"error": str(exc)[:320] or "Could not finish the request."}
    save(job / "result.json", result)


def slug(s):
    if not re.fullmatch("[a-z][a-z0-9-]{0,47}", s) or re.fullmatch(
        "con|prn|aux|nul|com[0-9]|lpt[0-9]", s
    ):
        raise ValueError("Invalid project id")
    return s
