"""Read GitHub pull requests at a consistent pair of revisions."""

import json
import re
import subprocess
import urllib.request

URL = re.compile(
    r"https://github[.]com/([\w-]+)/([\w.-]+)/pull/([1-9][0-9]*)", re.ASCII
)


def github(path, public):
    if public:
        with urllib.request.urlopen(
            "https://api.github.com/" + path, timeout=30
        ) as resp:
            return json.load(resp)
    return gh_api(path)


def gh_api(*args):
    result = subprocess.run(
        ["gh", "api", "--hostname", "github.com", *args],
        capture_output=True,
        check=False,
        timeout=40,
        creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
    )
    if result.returncode:
        raise RuntimeError(
            "Cannot read GitHub data. Check gh auth status and repository access."
        )
    return json.loads(result.stdout)


def verify_account(req):
    if (
        not req["public"]
        and github("user", False)["login"].lower() != req["account"].lower()
    ):
        raise RuntimeError("The GitHub CLI account differs from the signed-in account.")


def parse_url(url):
    match = URL.fullmatch(url)
    if not match or match[2] in (".", ".."):
        raise ValueError("Invalid pull request URL")
    return match.groups()


def evidence(req):
    owner, repo, number = parse_url(req["url"])
    public = req["public"]
    verify_account(req)
    path = f"repos/{owner}/{repo}/pulls/{number}"
    pr = github(path, public)
    files = []
    for page in range(1, min(30, (pr["changed_files"] + 99) // 100) + 1):
        files.extend(github(f"{path}/files?per_page=100&page={page}", public))
    latest = github(path, public)
    if any(pr[k]["sha"] != latest[k]["sha"] for k in ("head", "base")):
        raise RuntimeError("The PR changed while loading. Please retry.")
    return pr, files
