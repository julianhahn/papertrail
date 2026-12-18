"""Read only tracked documentation and package metadata from a pinned Git tree."""

import subprocess
from pathlib import Path

from review.github_source import gh_api, github


def metadata_paths(entries):
    return [
        k
        for k in entries
        if k.lower().endswith((".md", ".mdx"))
        or k == "package.json"
        or k.endswith("/package.json")
    ]


def git(root, *args, data=None):
    return subprocess.run(
        ["git", "-C", str(root), *args],
        input=data,
        capture_output=True,
        timeout=60,
        check=True,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    ).stdout


def local_sources(repo):
    for root in [
        Path.home() / repo.split("/")[1],
        Path.cwd(),
        Path.cwd().parent / repo.split("/")[1],
    ]:
        if not (root / ".git").exists():
            continue
        try:
            origin = (
                git(root, "remote", "get-url", "origin")
                .decode()
                .strip()
                .removesuffix(".git")
            )
            if origin.lower() not in (
                "https://github.com/" + repo,
                "git@github.com:" + repo,
                "ssh://git@github.com/" + repo,
            ):
                continue
            rev = git(root, "rev-parse", "HEAD").decode().strip()
            entries = {}
            for line in git(root, "ls-tree", "-rz", rev).split(b"\0"):
                if not line.startswith(b"100"):
                    continue
                meta, name = line.split(b"\t", 1)
                entries[name.decode("utf8", "replace")] = meta.split()[-1]
            paths = metadata_paths(entries)
            raw = git(
                root,
                "cat-file",
                "--batch",
                data=b"".join(entries[k] + b"\n" for k in paths),
            )
            docs = {}
            pos = 0
            for key in paths:
                end = raw.index(b"\n", pos)
                size = int(raw[pos:end].split()[-1])
                docs[key] = raw[end + 1 : end + 1 + size].decode("utf8", "replace")
                pos = end + size + 2
            return rev, list(entries), docs
        except (OSError, subprocess.SubprocessError):
            continue


def remote_sources(repo, base, public):
    from urllib.parse import quote
    from urllib.request import urlopen

    tree = github(f"repos/{repo}/git/trees/{base}?recursive=1", public)
    if tree.get("truncated"):
        raise RuntimeError(
            "GitHub truncated the repository tree. Use a local checkout for indexing."
        )
    entries = {
        e["path"]: e["sha"]
        for e in tree["tree"]
        if e["type"] == "blob" and e["mode"].startswith("100")
    }
    docs = {}
    paths = metadata_paths(entries)
    if public:
        # Raw content avoids a separate REST quota charge per document.
        from concurrent.futures import ThreadPoolExecutor

        def fetch(path):
            with urlopen(
                f"https://raw.githubusercontent.com/{repo}/{base}/{quote(path)}",
                timeout=30,
            ) as response:
                return response.read().decode("utf8", "replace")

        with ThreadPoolExecutor(max_workers=4) as pool:
            docs.update(zip(paths, pool.map(fetch, paths)))
    else:
        owner, name = repo.split("/")
        for start in range(0, len(paths), 25):
            batch = paths[start : start + 25]
            fields = " ".join(
                f'p{i}:object(oid:"{entries[k]}"){{... on Blob{{text}}}}'
                for i, k in enumerate(batch)
            )
            query = f'query{{repository(owner:"{owner}",name:"{name}"){{{fields}}}}}'
            data = gh_api("graphql", "-f", "query=" + query)["data"]["repository"]
            for i, k in enumerate(batch):
                docs[k] = (data.get(f"p{i}") or {}).get("text") or ""
    return base, list(entries), docs
