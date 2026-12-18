<p align="center"><img src="icon.png" width="124" alt="A detective connecting notes with red thread"></p>
<h1 align="center">Papertrail</h1>
<p align="center">Follow the code. Connect the dots.</p>

Explore every changed file on a 3D desk. Open a PR folder for the description, checks and review threads. Turn the page for a diff grouped by component. You can also build a curated map with explicit connections between snippets.

See the [architecture guide](ARCHITECTURE.md) for a code map, a worked example and offline tests.

## Run on Windows

Use Python 3.12 and Godot 4.8 with its matching Windows export templates. Extract the official windows_release_x86_64.exe template into tools/ at the repository root. The card renderer uses Windows fonts.

~~~powershell
python -m pip install -r requirements.txt
./build.ps1 -Godot "godot"
python desk.py apply demo demo.json
~~~

Pass the path to the Godot console executable if it is outside PATH. The demo opens Papertrail.exe and traces the call that draws a folder cover. Drag to pan, scroll to zoom, double-click a card to focus, press F to fit, and Escape to return to the folders.

## Review a PR

Keep the Python files and the `review/` package beside Papertrail.exe. Make sure `pythonw.exe` is on PATH. For private PRs, use GitHub CLI with the same account as Papertrail. A browser-only session reads public patches without forwarding the login token.

1. Select the repository. Papertrail indexes committed Markdown, MDX and package boundaries once. It looks for a matching checkout in the home directory, current directory and sibling directories. Otherwise it reads GitHub. Hover over the repository button for the index revision and counts. Use **View → Refresh repository index** after moving packages.
2. Open a folder and choose **View diff**. The silver clip opens GitHub. No AI account is needed for the diff.
3. Pick a component or press **Ctrl+P** to find a file. Each file has one continuous sheet sized to its diff. Reviews open overhead at the first unread sheet from the top left. Hold **WASD** to pan. Drag with the left mouse button or tap **M** to pan with mouse movement alone. Click or tap **M** again to stop. Double-click to read from the top. The arrow keys jump from the camera center to the next unread sheet in that direction and focus its header. Tab follows column order. **F** fits all components. Right-click a sheet to file it face down. **Space** marks the sheet under the camera center reviewed and **R** marks the focused file reviewed. Either action files the sheet and advances to the next unread file. Click the pile or press **Ctrl+Z** to undo. Opening a checked file via **Ctrl+P** returns it to the desk. Progress stays local to the account, PR and base/head revisions. No GitHub review is submitted. Large reviews expand the virtual desk while keeping the same 14-point print scale. Zoom in to read the code. **Escape** closes the review.
4. Open **Local** to revisit saved projects. Projects contain source code. Keep them private.

The file list comes from GitHub, which limits a PR to 3,000 returned files. Papertrail rejects incomplete file lists. A warning marks a missing or incomplete patch, including binary or oversized changes. A package label or dependency is evidence about code ownership and possible use. It does not establish a deployed endpoint.

## Optional chat

Install Node.js 22 or newer and run `npm ci --ignore-scripts` beside the executable.
Keep node_modules there. Sign in to Codex through its CLI. When you select Claude, Papertrail checks Claude Code locally and offers browser sign-in if needed.

Click **ACP** in the desk footer to see provider availability and select a model,
reasoning effort and Fast mode when offered. Papertrail requests session options
without creating a conversation. Use **Refresh** after changing logins. Settings
can apply to this PR alone or also become the default for future folders. Existing folders retain their settings. Close the clipboard to discard edits. The adapter must confirm your selection
before Papertrail sends a prompt, including when you resume an existing chat.
A model switch may change which combinations the provider accepts.

Use **Ask about PR** on an open map. Only an explicit question sends the PR title, description, file list, patch evidence, visible paths, optional curated board outline and question to the selected provider. The 62,000-character patch budget applies only to chat. A changed revision requires reopening the diff.

Review repository and provider policies first. Local provider configuration still applies. The bridge declines ACP permission prompts and supplies an empty working directory. It does not provide an OS sandbox.

Papertrail keeps chat history and an ACP session ID under Godot's user data folder
per GitHub account, access scope, PR and provider. Each subsequent turn reopens that
session. A failed resume never falls back to a new one. **Reset conversation** forgets
the local ID and messages. It leaves the board and provider history intact.

## Create a curated overview

Start with demo.json and overview.schema.json. Keep your own inputs under projects/ or outside this repository. Generated projects include actual source code. Review them before sharing.

~~~powershell
python desk.py check my-overview.json
python desk.py apply my-project my-overview.json
python desk.py list
python desk.py boards my-project
python desk.py pages my-project
python desk.py open my-project
~~~

Point your coding agent at skills/architecture-desk/SKILL.md for general maps or skills/pr-architecture-desk/SKILL.md for paired PR comparisons. The audit script compares excerpts against local Git revisions and flags lost coverage.

## Curated runtime boards

Group pages by execution environment. Use a comparison board in column 0 with matching before and after cards in lanes 1 and 2. Use columns 1 through 3 for runtime boards. Each connection anchors to a specific excerpt ID and original line number.

Red represents a direct call, blue an RPC, green a subscription, orange an event, purple storage and grey a shared dependency. Label cross-runtime links. Check the actual implementation before drawing an edge. An optional trace array of page IDs enables the guided Follow write camera.
