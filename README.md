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
