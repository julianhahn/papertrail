"""Deterministic component rules. Repository content is data, never code."""

import json
import re
from collections import defaultdict
from pathlib import PurePosixPath

VERSION = 4
ROLES = {
    "frontend-web": ("Web app", "Browser · web UI and client logic"),
    "frontend-mobile": ("Mobile app", "Native mobile client"),
    "backend-service": ("API services", "Server · API handlers and business logic"),
    "backend-functions": ("Cloud Functions", "Function entry points"),
    "backend-cli": ("CLI", "Command-line entry points"),
    "backend-shared": ("Backend libraries", "Shared by server processes"),
    "frontend-shared": ("Client libraries", "Reusable across client apps"),
    "shared": ("Shared libraries", "Portable code · clients and servers"),
    "universal": ("Shared libraries", "Multi-runtime code · check individual imports"),
}
ROOTS = {"apps", "packages", "pkgs", "services", "libs", "modules", "crates"}
MANIFESTS = {"package.json", "Cargo.toml", "pyproject.toml", "go.mod", "project.json"}
SUPPORT = {
    "docs": "Documentation",
    "tools": "Developer tools",
    ".github": "GitHub automation",
    ".agents": "Agent instructions",
    "scripts": "Repository scripts",
}
APP_ROLES = {
    "mobile": "frontend-mobile",
    "api": "backend-service",
    "cli": "backend-cli",
    "web": "frontend-web",
    "frontend": "frontend-web",
}


def package_roots(paths):
    for path in paths:
        parts = path.split("/")
        if parts[-1] in MANIFESTS and len(parts) > 1:
            yield "/".join(parts[:-1])
        if len(parts) > 2 and parts[0] in ROOTS:
            yield "/".join(parts[:2])
        if len(parts) > 1:
            yield parts[0]


def manifest(raw):
    try:
        value = json.loads(raw)
    except ValueError:
        return {}
    return value if isinstance(value, dict) else {}


def runtime_role(package, name, conventions):
    nx = package.get("nx")
    tags = nx.get("tags", []) if isinstance(nx, dict) else []
    if isinstance(tags, list):
        for role in ROLES:
            if f"type:{role}" in tags or f"type:{role}-entrypoint" in tags:
                return role, "package.json"
    for role, document in conventions.items():
        if document and name.endswith("-" + role):
            return role, document
    return "", ""


def service_entry(package):
    scripts = package.get("scripts")
    return isinstance(scripts, dict) and bool(scripts.get("start"))


def app_consumers(packages):
    """Only direct dependencies count. A dependency is not a deployment claim."""
    result = defaultdict(list)
    for root, package in sorted(packages.items()):
        if not (root.startswith("apps/") or service_entry(package)):
            continue
        deps = package.get("dependencies")
        if isinstance(deps, dict):
            for dependency in deps:
                result[dependency].append(root)
    return result


def display_name(name):
    acronyms = {"api", "ai", "cli", "sdk", "ui", "http", "rpc"}
    return " ".join(
        part.upper() if part.lower() in acronyms else part.capitalize()
        for part in re.split("[-_]+", name)
    )


def describe(root, package, readme, conventions):
    name = root.split("/")[-1]
    title = display_name(name)
    role, source = runtime_role(package, name, conventions)
    if source == "package.json":
        source = root + "/package.json"
    if root in SUPPORT:
        return SUPPORT[root], "Repository tooling and documentation", root + "/"
    if root.startswith("apps/") and root.count("/") == 1:
        shell = role or APP_ROLES.get(name)
        evidence = source or root + "/"
        if not shell and re.search(
            r"\b(PWA|web app|browser application)\b", readme[:500], re.IGNORECASE
        ):
            shell = "frontend-web"
            evidence = root + "/README.md"
        if shell:
            label, context = ROLES[shell]
            if name not in APP_ROLES and name != "app":
                label = title
            return label, context, evidence
        if re.search(r"\bMastra\b", readme[:500]) and name.endswith("-service"):
            return title, "Mastra service · agent runtime", root + "/README.md"
        return title, "Application entry point", root + "/"
    if role == "backend-service" and service_entry(package):
        label = display_name(name.removesuffix("-backend-service"))
        return (
            label,
            "Separate service entry point · start script",
            root + "/package.json",
        )
    if role:
        label, context = ROLES[role]
        return label, context, source
    heading = re.search(r"^#\s+(.+)", readme, re.MULTILINE)
    if heading:
        title = heading[1].strip(" \x60")[:60]
    kind = "Package" if package else "Directory"
    return title, kind + " · " + root, root + ("/README.md" if heading else "/")


def discover(repo, revision, paths, docs):
    markdown = {k: v for k, v in docs.items() if k.lower().endswith((".md", ".mdx"))}
    conventions = {
        role: next(
            (
                k
                for k, v in sorted(markdown.items())
                if re.search(r"[*]-" + re.escape(role) + r"(?![\w-])", v)
            ),
            "",
        )
        for role in ROLES
    }
    packages = {
        path.removesuffix("/package.json"): manifest(raw)
        for path, raw in docs.items()
        if path.endswith("/package.json")
    }
    root_package = manifest(docs.get("package.json", "{}"))
    root_role, _ = runtime_role(root_package, "", {})
    consumers = app_consumers(packages)
    rules = {}
    for root in sorted(set(package_roots(paths))):
        package = packages.get(root, {})
        readme = markdown.get(root + "/README.md", "")
        component, context, evidence = describe(root, package, readme, conventions)
        if root_role and root in {"src", "test", "tests"} and root not in packages:
            component, context = ROLES[root_role]
            evidence = "package.json"
        name = package.get("name")
        rules[root + "/"] = {
            "web": context == ROLES["frontend-web"][1],
            "component": component,
            "context": context,
            "evidence": evidence,
            "consumers": consumers.get(name, []) if isinstance(name, str) else [],
        }
    return {
        "repository": repo,
        "revision": revision,
        "version": VERSION,
        "markdown": len(markdown),
        "rules": rules,
    }


def classify(index, path):
    parts = PurePosixPath(path).parts
    for i in range(len(parts) - 1, 0, -1):
        prefix = "/".join(parts[:i]) + "/"
        if prefix in index["rules"]:
            rule = index["rules"][prefix]
            if rule.get("web"):
                if re.search(r"\.worker\.[jt]sx?$", path):
                    return prefix, dict(
                        rule,
                        component="Web workers",
                        context="Browser · worker entry point",
                    )
                if re.search(r"/service[-_]?worker\.[jt]s$", path, re.IGNORECASE):
                    return prefix, dict(
                        rule,
                        component="Service workers",
                        context="Browser · service worker",
                    )
            return prefix, rule
    if len(parts) > 1:
        return parts[0] + "/", {
            "component": parts[0],
            "context": "New top-level directory",
            "evidence": parts[0] + "/",
            "consumers": [],
        }
    return "./", {
        "component": "Repository root",
        "context": "Top-level files",
        "evidence": "./",
        "consumers": [],
    }
