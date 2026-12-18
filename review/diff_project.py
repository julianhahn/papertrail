"""Build the file review model without invoking an ACP client."""

import hashlib
import json

from project_store import publish, read, save
from review.diff_layout import layout
from review.github_source import evidence, parse_url
from review.repository_index import onboard

FORMAT = "file-diff-v1"
LAYOUT_VERSION = 3


def complete(folder, scene):
    try:
        work = folder / scene["version"]
        if not (work / "cover.jpg").is_file() or scene.get("warnings"):
            return False
        index = read(work / "navigation.json")
        return (
            len(index["paths"]) == scene["file_count"]
            and bool(index["spreads"])
            and all(
                (work / f"spread-{i}.json").stat().st_size > 0
                for i in range(len(index["spreads"]))
            )
        )
    except (OSError, ValueError, TypeError, KeyError):
        return False


def write_spreads(work, files, index):
    """Build the navigation index while writing. Each file has one destination."""
    manifest = []
    paths = []
    warnings = set()
    for idx, spread in enumerate(layout(files, index)):
        board = spread["boards"][0]
        save(work / f"spread-{idx}.json", spread)
        manifest.append(
            {
                "group": board["title"],
                "files": board["files"],
                "part": board["part"],
                "parts": board["parts"],
            }
        )
        for slot, page in enumerate(spread["pages"]):
            if page["part"] == 1:
                paths.append({"path": page["path"], "spread": idx, "slot": slot})
            if any(row[2] == "warning" for row in page["rows"]):
                warnings.add(page["path"])
    save(work / "navigation.json", {"spreads": manifest, "paths": paths})
    return manifest, warnings


def prepare(req, root, progress):
    owner, name, number = parse_url(req["url"])
    repo = f"{owner}/{name}".lower()
    progress("Reading changed files from GitHub…")
    pr, files = evidence(req)
    if not files:
        raise ValueError("This pull request has no file changes.")
    if len(files) != pr["changed_files"] or len({f["filename"] for f in files}) != len(
        files
    ):
        raise ValueError(
            f"GitHub returned {len(files)} of {pr['changed_files']} files. Cannot build a complete view."
        )

    base, head = (pr[key]["sha"] for key in ("base", "head"))
    progress("Matching packages against the repository index…")
    index = onboard(repo, root, req, base)
    project = "diff-" + hashlib.sha256(req["url"].lower().encode()).hexdigest()[:20]
    folder = root / project
    key = hashlib.sha256(
        json.dumps(
            [FORMAT, LAYOUT_VERSION, base, head, pr["title"], index], sort_keys=True
        ).encode()
    ).hexdigest()
    scene_file = folder / "scene.json"
    if scene_file.exists():
        try:
            previous = read(scene_file)
        except ValueError:
            previous = {}
        if not isinstance(previous, dict):
            previous = {}
        if previous.get("pull_url", req["url"]).lower() != req["url"].lower():
            raise ValueError("Project belongs to another pull request.")
        if previous.get("cache_key") == key and complete(folder, previous):
            return project

    progress(f"Grouping {len(files)} files by component…")
    title = f"#{number}   /   {pr['title']}"
    revision = f"{base[:8]} → {head[:8]}"
    from folders import cover

    with publish(folder) as work:
        manifest, warnings = write_spreads(work, files, index)
        scene = {
            "version": work.name,
            "format": FORMAT,
            "cache_key": key,
            "title": title,
            "revision": revision,
            "pull_url": req["url"],
            "calls": [],
            "file_count": len(files),
            "warnings": sorted(warnings),
            "head": head,
            "base": base,
            "profile_revision": index["revision"],
        }
        cover(
            project,
            {"title": title, "revision": revision, "pages": manifest},
            work / "cover.jpg",
        )
        save(work / "overview.json", dict(**scene, pages=[]))
        save(scene_file, scene)
    return project
