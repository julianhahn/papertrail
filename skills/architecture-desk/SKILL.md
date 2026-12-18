---
name: architecture-desk
description: Create, update, and open architecture overviews on the local Papertrail 3D desk. Use when asked to show code on the desk, visualize a call path as connected code cards, or manage Architecture Desk projects or sheets.
---

Use the existing installation at the Papertrail repository root. Read README.md there and inspect the target project's overview.json and overview.schema.json. Keep working files outside the source repository. Use python with absolute script paths or run from the installation directory.

Identify the requested branch or worktree. Read real implementations and trace service bindings before drawing connections. Extract snippets with excerpt.py, keeping stable excerpt and page IDs on updates. Place several related snippets on a sheet where helpful. Red arrows only link confirmed call sites to the corresponding implementation. Leave unrelated snippets disconnected. Never include secrets, customer data or environment files.

Use desk.py list before choosing a project ID. For an update, preserve unrelated sheets and links. Stage a candidate JSON outside projects, validate with desk.py check then use desk.py apply with the intended slug. It opens the overview or refreshes the running window. Confirm the Open acknowledgement includes the expected ID and version. Report any unresolved source links or omitted scope. Do not rebuild Godot to change the content.

For new overviews, create environments and assign every page to one. Each board represents a verified execution context or resource. Show the real deployment name, provider, region where known, ingress path or trigger. Check route precedence and distinguish separate deployments using the same framework. Use demo.json as an example. Read the Runtime boards section of README.md for connection semantics. Preserve endpoint casing and call out inferred or unverified deployment details. Use compact excerpts for the fixed 14 pt print layout.
For PR folders or stack comparisons use pr-architecture-desk to preserve paired code and trace runtime boundaries.
