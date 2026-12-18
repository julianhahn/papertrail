extends SceneTree
## Offline integration tests. No account, external worker, or running desktop app needed.
const Stacks = preload("res://stack_model.gd")
const Browser = preload("res://diff_browser.gd")
const Catalog = preload("res://project_catalog.gd")

var failures = []
var working = "user://test-" + Crypto.new().generate_random_bytes(8).hex_encode()


class Desk:
	extends Control
	var catalog = Catalog.new()
	var renderer = preload("res://page_renderer.gd").new()
	var environment = Node3D.new()
	var content = Node3D.new()
	var heading = Label.new()
	var info = Label.new()
	var overview_info = ""
	var pages = []
	var plates = []
	var browser = Browser.new()

	func _ready():
		add_child(heading)
		add_child(info)
		add_child(environment)
		add_child(content)
		var bar = HBoxContainer.new()
		add_child(bar)
		browser.install(self, bar)
		browser.install_review(bar)

	func chrome_popup(_menu):
		pass

	func chrome_button(_item):
		pass

	func style(_color, _radius):
		return StyleBoxFlat.new()

	func button(row, label, callback):
		var item = Button.new()
		row.add_child(item)
		item.text = label
		item.pressed.connect(callback)
		return item

	func fit():
		browser.highlight(-1)

	func camera():
		pass

	func focus(slot):
		browser.highlight(slot)


func check(ok, label):
	if not ok:
		failures.append(label)
		push_error(label)


func _initialize():
	call_deferred("run")


func put(path, value):
	var file = FileAccess.open(working.path_join(path), FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()


func fixture(slot):
	var path = "src/file%d.ts" % slot
	var page = {
		"id": "f%d" % slot,
		"title": path.get_file(),
		"path": path,
		"environment": "group-0",
		"part": 1,
		"parts": 1,
		"ordinal": slot + 1,
		"status": "modified",
		"additions": 1,
		"deletions": 0,
		"context": "Browser",
		"evidence": "src/",
		"rows": [["", "1", "add", "+change"]],
		"x": 0,
		"z": 0,
		"w": 5.52,
		"h": 3.04
	}
	var board = {
		"title": "Web",
		"group": 0,
		"host": "Browser",
		"files": 2,
		"part": slot + 1,
		"parts": 2,
		"x": 0,
		"z": 0,
		"w": 11.6,
		"h": 7.25
	}
	put("spread-%d.json" % slot, {"pages": [page], "boards": [board]})
	return {"path": path, "spread": slot, "slot": 0}


func check_reading_order():
	var layout = Browser.Table.new()
	layout.pages = [
		{"x": 0, "z": 0, "w": 2, "h": 8},
		{"x": 3, "z": -2, "w": 2, "h": 3.9},
		{"x": 3, "z": 2, "w": 2, "h": 3.9},
		{"x": 6, "z": 0, "w": 2, "h": 8}
	]
	check(layout.neighbor(Vector2(0, -2), Vector2.RIGHT, []) == 1, "right at the header")
	check(layout.neighbor(Vector2(0, 2), Vector2.RIGHT, []) == 2, "right after panning down")
	check(layout.neighbor(Vector2(0, 2), Vector2.RIGHT, [2]) == 3, "skip reviewed sheets")
	check(layout.neighbor(Vector2(3, 2), Vector2.UP, []) == 1, "up")
	check(layout.neighbor(Vector2(3, -2), Vector2.DOWN, []) == 2, "down")
	check(layout.neighbor(Vector2(0, 0), Vector2.LEFT, []) == -1, "stop at desk edge")
	var table = Browser.Table.new()
	for p in [["right", 1, 0], ["bottom", 0, 2], ["top", 0, 0]]:
		table.pages.append({"board": 0, "path": p[0], "x": p[1], "z": p[2]})
		table.tiles.append({"path": p[0]})
	table.index_sheets()
	check(table.by_path == {"top": 0, "bottom": 1, "right": 2}, "read down columns from top left")
	check(
		table.tiles[0].file_index == 2 and table.tiles[0].ordinal == 3, "printed sheet matches reading order"
	)


func check_large_table():
	var table = Browser.Table.new()
	for count in [1, 716]:
		table.boards.append({"first": table.pages.size(), "count": count})
		for i in count:
			table.pages.append({"h": 1.0 + i % 4})
	table.arrange()
	var points = table.WIDTH * 29. / 1920. * 2000. / 15.4 * 72. / 25.4
	check(is_equal_approx(points, 14.), "physical print scale")
	check(table.scale_factor > 1., "large table expands")
	var seen = {}
	for board in table.boards:
		check(abs(board.x) + board.w * .5 <= 5.8 * table.scale_factor + .001, "board horizontal bounds")
		check(abs(board.z) + board.h * .5 <= 3.175 * table.scale_factor + .001, "board vertical bounds")
		for i in board.count:
			var page = table.pages[board.first + i]
			var key = Vector2(page.x, page.z)
			seen[key] = true
			check(abs(page.x - board.x) + table.WIDTH * .5 <= board.w * .5, "card inside board width")
			check(abs(page.z - board.z) + page.h * .5 <= board.h * .5, "card inside board height")
	check(seen.size() == 717, "distinct positions")


func run():
	check_reading_order()
	check_large_table()
	var repo = {"nameWithOwner": "org/repo"}
	var a = {
		"url": "one",
		"author": {"login": "a"},
		"repository": repo,
		"headRepository": repo,
		"headRefName": "feature",
		"baseRefName": "main"
	}
	var b = {
		"url": "two",
		"author": {"login": "b"},
		"repository": repo,
		"headRepository": repo,
		"headRefName": "next",
		"baseRefName": "feature"
	}
	check(Stacks.group_rows([a, b], false).size() == 1, "group based branches")
	check(Stacks.group_rows([a, b], true).size() == 2, "group by author")
	var local = [
		{"url": "local:2", "stack_id": "stack", "position": 2},
		{"url": "local:1", "stack_id": "stack", "position": 1}
	]
	check(Stacks.group_rows(local, false)[0][0].position == 1, "explicit stack order")
	var first = {
		"stack_id": "one", "author": {"login": "dev"}, "repository": repo, "requested": true, "url": "1"
	}
	var second = {"stack_id": "one", "context_only": true, "url": "2"}
	check(
		Stacks.select_rows([first, second], "org/repo", "Reviews", "dev").size() == 2, "include related PRs"
	)
	check(
		Stacks.select_rows([first, second], "org/repo", "My PRs", "else").is_empty(), "ignore unrelated stack"
	)
	var blank = Catalog.new()
	blank.scan(working)
	check(blank.ids.is_empty(), "fresh installation before first project")
	var absolute = ProjectSettings.globalize_path(working)
	DirAccess.make_dir_recursive_absolute(absolute.path_join("projects/item"))
	var catalog = Catalog.new()
	put("projects/item/scene.json", {"title": "Project", "version": "abc"})
	put("open.json", {"id": "item", "nonce": "xyz"})
	catalog.scan(working)
	check(catalog.consume_changes(), "new project")
	catalog.scan(working)
	check(not catalog.consume_changes(), "unchanged project")
	check(
		catalog.take_request(working) == "item" and catalog.take_request(working) == "", "open exactly once"
	)
	var desk = Desk.new()
	root.add_child(desk)
	var browser = desk.browser
	put(
		"navigation.json",
		{
			"paths": [fixture(0), fixture(1)],
			"spreads": [{"group": "Web", "part": 1, "files": 2}, {"group": "Web", "part": 2, "files": 2}]
		}
	)
	browser.open(
		{"revision": "before → after", "head": "after", "base": "before", "warnings": []}, working, null
	)
	check(browser.focused_slot == 0, "start at top left")
	check(desk.pages.size() == 2 and desk.plates.size() == 1, "single continuous table")
	check(browser.added.text == "+2" and browser.removed.text == "−0", "PR totals")
	browser.fill_files("")
	check(browser.picker.items.item_count == 2, "all files on open")
	browser.fill_files("FILE1")
	check(browser.picker.items.item_count == 1, "case-insensitive file search")
	browser.choose_file(0)
	check(browser.focused_slot == 1 and browser.position_index == 1, "focus selected result")
	browser.step(-1)
	check(browser.focused_slot == 0 and browser.position_index == 0, "keep focus across spreads")
	browser.step(-1)
	check(browser.position_index == 0 and browser.previous.disabled, "first spread boundary")
	desk.fit()
	browser.step(1)
	browser.step(1)
	check(browser.focused_slot == 1 and browser.next.disabled, "last spread boundary")
	await process_frame
	await process_frame
	check(desk.content.get_child_count() == 1, "same table retained")
	var pile = browser.pile
	pile.store_path = working.path_join("progress.json")
	browser.mark_current()
	check(pile.order == [1] and not desk.browser.table.nodes[1].visible, "review hides the original")
	var restored = preload("res://review_pile.gd").new()
	root.add_child(restored)
	var key = working.sha256_text()
	var saved = "user://review-" + key.sha256_text() + ".json"
	DirAccess.rename_absolute(pile.store_path, saved)
	restored.setup(browser.table, key)
	check(restored.order == [1], "local progress restored")
	DirAccess.remove_absolute(saved)
	restored.queue_free()
	# A 24-line diff crosses both a texture and a storage chunk boundary.
	var chunk_a = catalog.read_json(working.path_join("spread-0.json"))
	var chunk_b = catalog.read_json(working.path_join("spread-1.json"))
	var sheet = chunk_a.pages[0]
	sheet.parts = 2
	chunk_b.pages[0] = sheet.duplicate(true)
	chunk_b.pages[0].part = 2
	for i in 22:
		sheet.rows.append(sheet.rows[0])
	put("spread-0.json", chunk_a)
	put("spread-1.json", chunk_b)
	var table = Browser.Table.new()
	check(table.load_pages(catalog, working, browser.index), "read split file")
	check(table.pages.size() == 1 and table.pages[0].rows.size() == 24, "one page per file")
	check(is_equal_approx(table.pages[0].h, (230. + 24 * 36) * table.UNIT), "one header and footer")
	check(is_equal_approx(table.tiles[1].top, table.tiles[0].h), "no gap between strips")
	browser.clear()
	check(not browser.visible and browser.snapshot.is_empty(), "close clears revision and navigation")
	desk.queue_free()
	await process_frame
	for file in [
		"projects/item/scene.json",
		"open.json",
		"alive",
		"navigation.json",
		"spread-0.json",
		"spread-1.json",
		"projects/item",
		"projects",
		""
	]:
		DirAccess.remove_absolute(absolute.path_join(file))
	print("Viewer checks finished. Failures = ", failures.size())
	quit(0 if failures.is_empty() else 1)
