"""One parser for unified GitHub patches. Keep source numbers independent of printed wraps."""

import re

HUNK = re.compile(r"^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@")


def lines(file):
    """Emit old line, new line, kind and literal text. Never interpret markup."""
    old = new = 0
    additions = deletions = 0
    if "previous_filename" in file:
        yield "", "", "info", "From " + file["previous_filename"]
    patch = file.get("patch")
    if not patch:
        if file.get("changes") == 0 and file.get("status") == "renamed":
            yield "", "", "info", "No text changes reported · " + file["status"]
        else:
            yield (
                "",
                "",
                "warning",
                "Patch unavailable from GitHub · binary or oversized file",
            )
        return
    for line in patch.split("\n"):
        match = HUNK.match(line)
        if match:
            old, new = map(int, match.groups())
            yield "", "", "hunk", line
        elif line.startswith("-"):
            yield str(old), "", "remove", line
            old += 1
            deletions += 1
        elif line.startswith("+"):
            yield "", str(new), "add", line
            new += 1
            additions += 1
        elif line.startswith(" "):
            yield str(old), str(new), "context", line
            old += 1
            new += 1
        elif line:
            yield "", "", "info", line
    if additions != file.get("additions", additions) or deletions != file.get(
        "deletions", deletions
    ):
        yield "", "", "warning", "Incomplete GitHub patch · check the original file"


def is_partial(file):
    return not file.get("patch") or any(
        kind == "warning" for _, _, kind, _ in lines(file)
    )
