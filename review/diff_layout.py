"""Convert GitHub patches into bounded, navigable desk spreads. No I/O."""

import re
from collections import defaultdict
from dataclasses import dataclass
from pathlib import PurePosixPath

from review.patches import lines
from review.repository_rules import classify

ROWS = 23
COLUMNS = 94
PER_SPREAD = 4


def wrap(rows):
    for old, new, kind, value in rows:
        value = value.expandtabs(4)
        yield old, new, kind, value[:COLUMNS]
        for offset in range(COLUMNS, len(value), COLUMNS):
            yield "", "", kind, value[offset : offset + COLUMNS]


def file_context(path, rule):
    if re.search(r"(^|/)(__tests__|tests?|specs?)/|[.](test|spec)[.]", path):
        return "Tests · " + rule["component"]
    if path.lower().endswith((".md", ".mdx")):
        return "Documentation · " + rule["component"]
    locale = re.search(r"(?:^|/)(?:locales|translations)/([^/]+)/", path)
    if locale:
        return f"Translations · {locale[1]} · {rule['component']}"
    if path.endswith("package.json"):
        return "Package manifest"
    return rule["context"]


@dataclass(frozen=True)
class MatchedFile:
    change: dict
    root: str
    rule: dict

    @property
    def path(self) -> str:
        return self.change["filename"]


def cards(match: MatchedFile, ordinal: int):
    file = match.change
    path = match.path
    rule = match.rule
    rows = list(wrap(lines(file)))
    total = (len(rows) + ROWS - 1) // ROWS
    for part in range(total):
        yield {
            "id": f"file-{ordinal}-{part + 1}",
            "title": PurePosixPath(path).name,
            "path": path,
            "root": match.root,
            "evidence": rule["evidence"],
            "context": file_context(path, rule),
            "consumers": rule["consumers"],
            "status": file["status"],
            "additions": file.get("additions", 0),
            "deletions": file.get("deletions", 0),
            "ordinal": ordinal,
            "part": part + 1,
            "parts": total,
            "anchors": {},
            "rows": rows[part * ROWS : (part + 1) * ROWS],
        }


def layout(files, index):
    groups = defaultdict(list)
    for file in files:
        root, rule = classify(index, file["filename"])
        groups[rule["component"]].append(MatchedFile(file, root, rule))
    ordinal = 0
    for group_index, title in enumerate(
        sorted(groups, key=lambda title: (title.casefold(), title))
    ):
        members = sorted(groups[title], key=lambda member: member.path)
        pages = []
        for member in members:
            ordinal += 1
            pages.extend(cards(member, ordinal))
        count = (len(pages) + PER_SPREAD - 1) // PER_SPREAD
        for part in range(count):
            batch = pages[part * PER_SPREAD : (part + 1) * PER_SPREAD]
            board = {
                "id": f"group-{group_index}",
                "title": title,
                "host": members[0].rule["context"],
                "entry": f"{len(members)} files",
                "x": 0,
                "z": 0,
                "w": 11.6,
                "h": 7.25,
                "group": group_index,
                "files": len(members),
                "part": part + 1,
                "parts": count,
            }
            for slot, page in enumerate(batch):
                page.update(
                    environment=board["id"],
                    w=5.52,
                    h=3.04,
                    x=-2.84 + 5.68 * (slot % 2),
                    z=-1.24 + 3.18 * (slot // 2),
                )
            yield {"boards": [board], "pages": batch}
