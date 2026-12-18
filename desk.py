"""Command line entry point for opening projects and building curated maps."""

import subprocess
import sys
import time
import uuid
from pathlib import Path

from project_store import publish, read, save, slug

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "tools/lib"))
P = ROOT / "projects"


def check(data):
    from curated_schema import check as validate

    validate(data)


def build(name, d):
    import boards
    from sheets import sheet

    check(d)
    folder = P / slug(name)
    with publish(folder) as work:
        rev = work.name
        plates = []
        if d.get("environments"):
            pages, plates = boards.layout(d, work, sheet)
        else:
            cols = sorted({p["column"] for p in d["pages"]})
            stride = 11.15 / len(cols)
            w = min(7.6, stride - 0.73)
            pages = []
            for i, p in enumerate(d["pages"]):
                col = [q for q in d["pages"] if q["column"] == p["column"]]
                weights = [
                    5 + sum(len(e["lines"]) + 2 for e in q["excerpts"]) for q in col
                ]
                ix = col.index(p)
                unit = (7.1 - 0.27 * (len(col) - 1)) / sum(weights)
                h = weights[ix] * unit
                z = -3.55 + sum(weights[:ix]) * unit + 0.27 * ix + h / 2
                x = (cols.index(p["column"]) - (len(cols) - 1) / 2) * stride
                anchors = sheet(p, i, w, h, work / (p["id"] + ".png"))
                pages.append(
                    {
                        "id": p["id"],
                        "title": p["title"],
                        "x": x,
                        "z": z,
                        "w": w,
                        "h": h,
                        "anchors": anchors,
                    }
                )
        from folders import cover

        cover(name, d, work / "cover.jpg")
        save(work / "overview.json", d)
        by_id = {p["id"]: p for p in d["pages"]}
        for card in pages:
            card["links"] = [n["url"] for n in by_id[card["id"]].get("comments", [])]
        scene = {
            "trace": d.get("trace", []),
            "title": d["title"],
            "revision": d["revision"],
            "version": rev,
            "pages": pages,
            "boards": plates,
            "calls": d["calls"],
        }
        for key in ("pull_url", "stack_id"):
            if key in d:
                scene[key] = d[key]
        save(folder / "overview.json", d)
        save(folder / "scene.json", scene)
    print("Built", name, rev)


def show(name):
    folder = P / slug(name)
    if not (folder / "scene.json").exists():
        raise ValueError("Unknown project " + name)
    token = uuid.uuid4().hex
    save(ROOT / "open.json", {"id": name, "nonce": token})
    if (
        not (ROOT / "alive").exists()
        or time.time() - (ROOT / "alive").stat().st_mtime > 3
    ):
        subprocess.Popen([str(ROOT / "Papertrail.exe"), "--", "--requested"], cwd=ROOT)
    for _ in range(120):
        try:
            state = read(ROOT / "active.json")
            if (
                state.get("nonce") == token
                and state.get("project") == name
                and state.get("version") == read(folder / "scene.json")["version"]
            ):
                print("Open", state)
                return
        except (ValueError, OSError):
            pass
        time.sleep(0.1)
    raise RuntimeError("No viewer acknowledgement within 12s")


def main(cmd="help", name="", *args):
    if cmd == "list":
        for path in sorted(P.glob("*/scene.json")):
            print(path.parent.name, read(path)["title"])
        return
    if cmd == "schema":
        from curated_schema import schema

        save(ROOT / "overview.schema.json", schema)
        return
    if cmd == "check":
        check(read(name))
        print("Valid")
        return
    if cmd == "open":
        show(name)
        return
    if cmd not in (
        "apply",
        "rebuild",
        "pages",
        "put-page",
        "drop-page",
        "move-page",
        "assign",
        "boards",
        "links",
    ):
        print(
            "desk.py list | check FILE | apply ID FILE | open ID | rebuild ID | pages ID | put-page ID FILE | drop-page ID PAGE | move-page ID PAGE COLUMN INDEX | assign ID PAGE ENV COLUMN | boards ID | links ID FILE"
        )
        return
    folder = P / slug(name)
    scene_file = folder / "scene.json"
    if scene_file.exists():
        scene = read(scene_file)
        if scene.get("format") == "file-diff-v1":
            navigation = read(folder / scene["version"] / "navigation.json")
            if cmd == "pages":
                for entry in navigation["paths"]:
                    print(entry["spread"] + 1, entry["path"])
                return
            if cmd == "boards":
                for spread in navigation["spreads"]:
                    if spread["part"] == 1:
                        print(spread["group"], spread["files"])
                return
            raise ValueError(
                "This is a saved GitHub diff. Use a different ID for a curated map."
            )
    path = folder / "overview.json"
    d = read(args[0]) if cmd == "apply" else read(path)
    if cmd == "boards":
        for b in d.get("environments", []):
            print(b["id"], b["title"], b["host"], b["entry"])
        return
    if cmd == "assign":
        q = next(p for p in d["pages"] if p["id"] == args[0])
        q.update(environment=args[1], column=int(args[2]))
    if cmd == "pages":
        for p in d["pages"]:
            print(
                p.get("environment", "-"),
                p["column"],
                p["id"],
                p["title"],
                [e["id"] for e in p["excerpts"]],
            )
        return
    if cmd == "links":
        d["calls"] = read(args[0])
    if cmd == "put-page":
        p = read(args[0])
        j = next(
            (i for i, q in enumerate(d["pages"]) if q["id"] == p["id"]), len(d["pages"])
        )
        d["pages"][j : j + 1] = [p]
    if cmd in ("drop-page", "move-page"):
        p = next(q for q in d["pages"] if q["id"] == args[0])
        d["pages"].remove(p)
        if cmd == "drop-page":
            if p["id"] in d.get("trace", []):
                d["trace"].remove(p["id"])
            removed = {e["id"] for e in p["excerpts"]}
            d["calls"] = [
                c
                for c in d["calls"]
                if all(a["excerpt"] not in removed for a in (c["source"], c["target"]))
            ]
        else:
            p["column"] = int(args[1])
            d["pages"].insert(int(args[2]), p)
    build(name, d)
    if "--no-open" not in args:
        show(name)


if __name__ == "__main__":
    main(*sys.argv[1:])
