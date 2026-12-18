"""Extract a numbered excerpt from a tracked file or committed Git revision."""

import argparse
import json
import subprocess
import textwrap
from pathlib import Path

p = argparse.ArgumentParser()
for name in ["repo", "revision", "path", "start", "end", "id"]:
    p.add_argument(name)
p.add_argument("--language", default="typescript")
p.add_argument("--out")
a = p.parse_args()
root = Path(a.repo).resolve()
if (
    a.path.startswith(("/", "-"))
    or ".." in Path(a.path).parts
    or chr(92) in a.path
    or ":" in a.path
    or any(part.startswith(".env") for part in Path(a.path).parts)
):
    raise ValueError("Expected a repository-relative source path")


def git(*args):
    return subprocess.check_output(["git", "-C", str(root), *args]).decode("utf8")


if a.revision == "WORKTREE":
    git("ls-files", "--error-unmatch", "--", a.path)
    f = (root / a.path).resolve()
    if not f.is_relative_to(root):
        raise ValueError("Outside repository")
    src = f.read_text(encoding="utf8")
else:
    sha = git(
        "rev-parse", "--verify", "--end-of-options", a.revision + "^{commit}"
    ).strip()
    src = git("show", sha + ":" + a.path)
lo, hi = int(a.start), int(a.end)
lines = src.splitlines()
if not 1 <= lo <= hi <= len(lines) or hi - lo >= 36:
    raise ValueError("Invalid range or more than 36 lines")
d = {
    "id": a.id,
    "file": a.path,
    "start": lo,
    "language": a.language,
    "lines": textwrap.dedent(chr(10).join(lines[lo - 1 : hi])).split(chr(10)),
}
out = json.dumps(d, indent=2)
if a.out:
    Path(a.out).write_text(out, encoding="utf8")
else:
    print(out)
