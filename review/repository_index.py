"""Build a local path index from committed docs and package boundaries."""

import hashlib
import json
import re
from pathlib import Path

from project_store import save
from review.github_source import github, verify_account
from review.repository_rules import VERSION, discover
from review.repository_sources import local_sources, remote_sources


def cached_profile(path, repo):
    try:
        data = json.loads(path.read_text("utf8"))
        if (
            not isinstance(data, dict)
            or data.get("version") != VERSION
            or data.get("repository") != repo
        ):
            return None
        if not isinstance(data.get("revision"), str) or not isinstance(
            data.get("markdown"), int
        ):
            return None
        rules = data.get("rules")
        if not isinstance(rules, dict):
            return None
        for rule in rules.values():
            if not isinstance(rule, dict) or not isinstance(
                rule.get("consumers"), list
            ):
                return None
            if not all(
                isinstance(rule.get(key), str)
                for key in ("component", "context", "evidence")
            ):
                return None
        return data
    except (FileNotFoundError, ValueError):
        return None


def profile(repo, directory, remote=None, *, refresh=False):
    repo = repo.lower()
    if not re.fullmatch(r"[\w-]+/[\w.-]+", repo) or repo.split("/")[1] in (".", ".."):
        raise ValueError("Invalid repository")
    path = directory / (hashlib.sha256(repo.encode()).hexdigest() + ".json")
    if not refresh and (cached := cached_profile(path, repo)):
        return cached
    source = local_sources(repo)
    if not source:
        if not remote:
            return None
        source = remote()
    data = discover(repo, *source)
    path.parent.mkdir(parents=True, exist_ok=True)
    save(path, data)
    return data


def onboard(repo, root, request, base=None):
    """Prefer a matching local checkout. Only fetch remote metadata on a cache miss."""

    def fetch():
        if base is None:
            verify_account(request)
        revision = (
            base or github(f"repos/{repo}/commits/HEAD", request["public"])["sha"]
        )
        return remote_sources(repo, revision, request["public"])

    return profile(repo, root / ".rules", fetch, refresh=request.get("refresh", False))


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repository")
    parser.add_argument("--refresh", action="store_true")
    args = parser.parse_args()
    result = profile(
        args.repository,
        Path(__file__).parents[1] / "projects" / ".rules",
        refresh=args.refresh,
    )
    if result:
        print(
            f"{result['repository']} @ {result['revision'][:8]} / {result['markdown']} docs / {len(result['rules'])} roots"
        )
