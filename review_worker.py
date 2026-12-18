"""Local worker for deterministic reviews. No model or provider dependencies."""

from pathlib import Path

from project_store import read, run_job, save
from review.diff_project import prepare
from review.repository_index import onboard


def run(job: Path):
    request = read(job / "request.json")
    root = Path(__file__).parent / "projects"
    if "repository" in request:
        index = onboard(request["repository"], root, request)
        return {
            "revision": index["revision"],
            "markdown": index["markdown"],
            "roots": len(index["rules"]),
        }
    project = prepare(
        request, root, lambda text: save(job / "progress.json", {"text": text})
    )
    return {"project": project}


if __name__ == "__main__":
    run_job(run)
