<p align="center"><img src="icon.png" width="124" alt="A detective connecting notes with red thread"></p>
<h1 align="center">Papertrail</h1>
<p align="center">Follow the code. Connect the dots.</p>

Explore a pull request on a 3D desk. Open a folder, compare the old and new code side by side, then follow a request from the browser to the service that handles it. Each card shows real source lines. The connections are curated by a person or coding agent.

## Run on Windows

Use Python 3.12 and Godot 4.8 with its matching Windows export templates. Extract the official windows_release_x86_64.exe template into tools/ at the repository root. The card renderer uses Windows fonts.

~~~powershell
python -m pip install -r requirements.txt
./build.ps1 -Godot "godot"
python desk.py apply demo demo.json
~~~

Pass the path to the Godot console executable if it is outside PATH. The demo opens Papertrail.exe and traces the call that draws a folder cover. Drag to pan, scroll to zoom, double-click a card to focus, press F to fit, and Escape to return to the folders.

## Explain a GitHub PR in the app

Install Node.js 22 or newer and run `npm ci --ignore-scripts` beside the executable.
Keep the Python files, renderer dependencies and node_modules there. The bridge
uses pythonw.exe from PATH. Sign in to Codex through its CLI. When you select Claude, Papertrail checks Claude Code locally and offers browser sign-in if needed.
For private PRs, sign in to gh with the same account as Papertrail. A browser-only
session reads public patches from GitHub without forwarding its login token.

Click **ACP** in the desk footer to see provider availability and select a model,
reasoning effort and Fast mode when offered. Papertrail requests session options
without creating a conversation. Use **Refresh** after changing logins. Settings
can apply to this PR alone or also become the default for future folders. Existing folders retain their settings. Close the clipboard to discard edits. The adapter must confirm your selection
before Papertrail sends a prompt, including when you resume an existing chat.
A model switch may change which combinations the provider accepts.

Open a PR folder, choose Codex or Claude and click **Create overview**.
Saved folders open locally. Use **Ask about PR** to bring back the conversation.
**Ask** only adds a reply. **Update overview** rebuilds the generated board from the
current patch. The Local tab retains separately authored projects for the same PR.
The silver clip still opens GitHub.

Only an explicit request sends the PR title, description, file list, patch evidence,
current board outline and question to the selected provider. Review your repository
and provider policies first. Local provider configuration still applies. The bridge
declines ACP permission prompts and supplies an empty working directory. This is
not an OS sandbox. Generated explanations and links require review. The bridge
checks source ranges against GitHub hunks and never executes the PR's code.
Unavailable patches and the 62,000-character patch limit can leave gaps.

Papertrail keeps chat history and an ACP session ID under Godot's user data folder
per GitHub account, access scope, PR and provider. Each subsequent turn reopens that
session. A failed resume never falls back to a new one. **Reset conversation** forgets
the local ID and messages. It leaves the board and provider history intact.
Generated boards under projects/ contain source code. Keep them private.

Run `python test_pr_agent.py` for offline tests on Windows.

## Create an overview

Start with demo.json and overview.schema.json. Keep your own inputs under projects/ or outside this repository. Generated projects include actual source code. Review them before sharing.

~~~powershell
python desk.py check my-overview.json
python desk.py apply my-project my-overview.json
python desk.py list
python desk.py open my-project
~~~

Point your coding agent at skills/architecture-desk/SKILL.md for general maps or skills/pr-architecture-desk/SKILL.md for paired PR comparisons. The audit script compares excerpts against local Git revisions and flags lost coverage.

## Runtime boards

Group pages by execution environment. Use a comparison board in column 0 with matching before and after cards in lanes 1 and 2. Use columns 1 through 3 for runtime boards. Each connection anchors to a specific excerpt ID and original line number.

Red represents a direct call, blue an RPC, green a subscription, orange an event, purple storage and grey a shared dependency. Label cross-runtime links. Check the actual implementation before drawing an edge. An optional trace array of page IDs enables the guided Follow write camera.
