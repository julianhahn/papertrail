# How Papertrail works

Start at the action you want to change. The Godot application owns interaction and rendering. Python workers fetch data and produce files. Opening a diff does not require a model.

```text
GitHub feed → StackModel → FolderArt → FolderReader
                                            │ View diff
                                       DeskFlow
                                      /        \
                         FolderMotion          ReviewService
                                                  │ PythonJob
                                           review_worker.py
                                          /               \
                               repository_index         github_source
                               sources → rules           PR + patches
                                          \               /
                                          diff_project
                                      patches → diff_layout
                                                  │ ProjectStore
                                       projects/<id>/scene.json
                                                  │
                              ProjectCatalog → DiffBrowser → PageRenderer
                                                               └─ DiffPrint

Ask about PR → AgentPanel → PythonJob → pr_agent.py → acp_client.py
```

## Where to make a change

| Change | Owner | Reuse |
| --- | --- | --- |
| Discover new kinds of packages | [repository_sources](review/repository_sources.py), [repository_rules](review/repository_rules.py) | Select tracked metadata, then classify paths without I/O. |
| Change repository setup or refresh | [repository_index](review/repository_index.py) | A profile is shared by all PRs in one repository. |
| Change GitHub reads | [github_source](review/github_source.py) | Both chat and diff use the same account and revision checks. |
| Interpret a changed line | [patches](review/patches.py) | Preserve original line numbers before wrapping. |
| Group files or split cards | [diff_layout](review/diff_layout.py) | Preserve path order and storage chunk offsets. |
| Change print scale or desk packing | [diff_table](viewer/diff_table.gd) | Use the same positions for the opening animation and final view. |
| Change the stored review format | [diff_project](review/diff_project.py) | Publish through [project_store](project_store.py) and update the browser and tests. |
| Change the overview | [stack_model](viewer/stack_model.gd), [folder_art](viewer/folder_art.gd), [folder_motion](viewer/folder_motion.gd) | Selection, appearance and animation have separate owners. |
| Change a folder or its page turn | [folder_reader](viewer/folder_reader.gd), [desk_flow](viewer/desk_flow.gd) | The reader owns cover motion. The flow coordinates the desk. |
| Change navigation | [diff_browser](viewer/diff_browser.gd) | The file and repository pickers share [search_picker](viewer/search_picker.gd). |
| Draw a card | [diff_print](viewer/diff_print.gd), [page_renderer](viewer/page_renderer.gd) | Literal text in one-shot viewports. Both project formats share paper geometry. |
| Add a worker action | [review_service](viewer/review_service.gd), [review_worker](review_worker.py) | Use [python_job](viewer/python_job.gd) and `run_job` for progress, results and errors. |
| Change chat | [agent_panel](viewer/agent_panel.gd), [pr_agent](pr_agent.py) | Session handling stays in [acp_client](acp_client.py). |
| Change the manually authored map format | [curated_schema](curated_schema.py), [boards](boards.py), [sheets](sheets.py) | Keep the demo, schema and [explicit connections](viewer/board_links.gd) in sync. |

[main.gd](viewer/main.gd) wires up components, camera and user input. [desk_room.gd](viewer/desk_room.gd) sets up the room and lighting. Keep repository knowledge out of both.

[desk.py](desk.py) opens projects and builds manual maps. The Python renderers use [print_assets](print_assets.py) for cached font loading. [folders.py](folders.py) prints covers for both project types.

## A file's journey

1. On first selection, the viewer starts repository indexing. A matching local Git remote takes priority. The reader lists the committed tree and reads Markdown, MDX and package manifests by blob ID. It ignores uncommitted changes and symlinks. Otherwise it reads the GitHub tree at a pinned commit. Only derived rules are cached.
2. A package manifest or a conventional application directory defines a boundary. Explicit package tags outrank documented suffixes. The longest matching path prefix wins. Browser workers can refine a web package. Tests and translations stay with the component they cover. A directory label means the runtime could not be established. Package dependencies show direct consumers, not proof that a particular function runs there.
3. View diff fetches every file page, verifies both revisions again and checks the number of unique paths. Rules assign each file to exactly one component. The patch parser keeps removed and added lines on the same card. The layout sorts by component and path and never mixes components on a spread.
4. The builder writes a new version directory with `navigation.json`, `spread-N.json` and a cover. It replaces `scene.json` last. File search uses one entry per path pointing at its first card. Godot joins the strips of each file into a continuous sheet, ignoring legacy coordinates. Each component board packs taller sheets first. File navigation retains path order. Each atlas holds up to 64 thumbnails. Up to 16 nearby strips use full-resolution surfaces at reading zoom. A warning card records a missing patch. The app rejects an incomplete file inventory.
5. The viewer can reopen a saved project locally. An explicit chat request fetches current evidence and rejects a different head or base. Chat budgets never limit printed cards.

## State and recovery

```text
OVERVIEW → READING → FILING → SEARCHING → DEALING → FINISHING → MAP
                         ↘        ↓          ↙
                                 FAILED → Retry diff → SEARCHING
```

Filing the other folders and moving the open one happen together. Shuffling waits for both. Results may arrive early and wait until the animation is ready. Leaving a review detaches its job. A late reply cannot put the old PR on the new desk. Closing a reading folder restores the existing overview. A local project can enter MAP directly.

## Worked extension

To recognize a new library role such as `backend-jobs`, add a label and evidence-based context to `ROLES` in [repository_rules.py](review/repository_rules.py). A manifest tag such as `type:backend-jobs` then works through the existing matcher. Add a fixture for the role and an ambiguous neighboring path in [test_diff_review.py](test_diff_review.py). Bump `VERSION` when derived rules change. Bump `LAYOUT_VERSION` when a stored layout changes. Reserve a new format identifier for incompatible reader changes.

## Review checklist

- Give each decision one owner. Share transport, persistence and visual primitives.
- Keep parsing and layout pure. Isolate network, process and disk access.
- Name functions after user actions or transformations. Split functions that combine unrelated work.
- Preserve evidence, use deterministic ordering and distinguish inferred context from verified facts.
- Treat repository text as data. Never execute it or render it as UI markup.
- Keep old projects readable. Publish a complete revision before replacing the active one.
- Test success, missing data, cancellation, retries and navigation. Check the actual render after changing fonts or dimensions.

## Verification on Windows

Run these commands from the repository root with Python dependencies and Godot 4.8 available.

```powershell
python -m unittest
python desk.py check demo.json
godot --headless --path viewer --import
godot --headless --path viewer --script "$PWD/tests/viewer.gd"
```

The Python tests create temporary Git repositories and simulate GitHub and ACP. The Godot tests use a temporary project and exercise real navigation and scene cleanup. Neither suite needs an account. For visual verification open a multi-file PR, search for a file, cross a spread boundary while focused, press F, switch components and close the folder. Check the demo separately for pins and strings.
