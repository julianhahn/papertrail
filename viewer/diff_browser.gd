extends HBoxContainer
## Navigation for one immutable diff revision. Storage chunks share a single desk.

const SearchPicker = preload("res://search_picker.gd")
const Table = preload("res://diff_table.gd")
var pile
var controls = HBoxContainer.new()
var mark
var undo
var table
var desk
var picker = SearchPicker.new()
var groups = MenuButton.new()
var files
var added = Label.new()
var removed = Label.new()
var previous
var next
var counter = Label.new()
var index = {}
var position_index = 0
var base = ""
var revision = ""
var snapshot = {}
var warnings = []
var group_start = 0
var focused_slot = -1
var profile_revision = ""


func install(owner_desk, bar):
	desk = owner_desk
	bar.add_child(self)
	hide()
	add_child(groups)
	desk.chrome_button(groups)
	groups.clip_text = true
	groups.custom_minimum_size.x = 152
	desk.chrome_popup(groups.get_popup())
	groups.get_popup().id_pressed.connect(go)
	files = desk.button(self, "Files", open_files)
	for label in [added, removed]:
		add_child(label)
		label.add_theme_font_size_override("font_size", 14)
	added.add_theme_color_override("font_color", Color("8bdfaa"))
	removed.add_theme_color_override("font_color", Color("ff988d"))
	previous = desk.button(self, "‹", step.bind(-1))
	previous.tooltip_text = "Previous unread file"
	add_child(counter)
	counter.add_theme_font_size_override("font_size", 14)
	next = desk.button(self, "›", step.bind(1))
	next.tooltip_text = "Next unread file"
	picker.install(
		desk,
		"Changed files",
		"Search by component, filename or path",
		"Select a file to focus its page.",
		fill_files,
		choose_file,
		720
	)


func install_review(bar):
	bar.add_child(controls)
	controls.hide()
	mark = desk.button(controls, "Reviewed  Space", mark_current)
	mark.tooltip_text = "Mark this file reviewed locally and move to the next unread file"
	undo = desk.button(controls, "Undo", undo_last)
	undo.tooltip_text = "Return the last sheet to its original place   Ctrl+Z"


func update_controls():
	if not mark or not pile:
		return
	mark.disabled = pile.flying >= 0 or pile.order.size() == desk.pages.size()
	mark.text = "Reviewed  Space" if focused_slot >= 0 else "Start review"
	undo.text = "↶  %d / %d reviewed" % [pile.order.size(), desk.pages.size()]
	undo.disabled = pile.flying >= 0 or pile.order.is_empty()
	previous.disabled = unread(focused_slot - 1 if focused_slot >= 0 else group_start - 1, -1) < 0
	next.disabled = unread(focused_slot + 1 if focused_slot >= 0 else group_start, 1) < 0


func unread(start, direction, wrap = false):
	for offset in desk.pages.size():
		var i = start + offset * direction
		if wrap:
			i = posmod(i, desk.pages.size())
		elif i < 0 or i >= desk.pages.size():
			return -1
		if i not in pile.order and i != pile.flying:
			return i
	return -1


func mark_current():
	if not pile or pile.flying >= 0:
		return
	if focused_slot < 0:
		var i = unread(group_start, 1, true)
		if i >= 0:
			desk.focus(i)
		return
	pile.change(focused_slot)


func advance(i):
	if focused_slot != i:
		return
	var target = unread(i + 1, 1, true)
	if target >= 0:
		desk.focus(target)
	else:
		desk.fit()


func undo_last():
	if pile and pile.flying < 0 and not pile.order.is_empty():
		desk.focus(pile.order.back())


func clear():
	controls.hide()
	pile = null
	table = null
	desk.environment.scale = Vector3.ONE
	hide()
	picker.hide()
	index = {}
	snapshot = {}
	base = ""
	position_index = 0


func open(scene, path, prepared):
	clear()
	base = path
	profile_revision = scene.get("profile_revision", "").left(8)
	revision = scene.revision
	snapshot = {"head": scene.head, "base": scene.base}
	warnings = scene.warnings
	index = desk.catalog.read_json(base.path_join("navigation.json"))
	if not index.has("spreads") or index.spreads.is_empty():
		desk.info.text = "Cannot load the file list. Reopen this PR to rebuild."
		return
	files.text = "1 file" if index.paths.size() == 1 else "%d files" % index.paths.size()
	files.tooltip_text = "Search changed files   Ctrl+P"
	if not warnings.is_empty():
		files.text += "  ⚠ %d" % warnings.size()
	var popup = groups.get_popup()
	popup.clear()
	for i in index.spreads.size():
		var item = index.spreads[i]
		if item.part == 1:
			popup.add_radio_check_item("%s    ·    %d" % [item.group, item.files], i)
	for child in desk.content.get_children():
		if child != prepared:
			child.queue_free()
	if prepared and prepared.has_meta("table"):
		table = prepared.get_meta("table")
		prepared.remove_meta("table")
		for node in table.nodes:
			node.show()
	else:
		table = Table.new()
		if not table.load_pages(desk.catalog, base, index):
			desk.info.text = "Incomplete review. Reopen this PR to rebuild."
			return
		table.mount(desk.content, desk.renderer)
	# Each sheet holds the GitHub totals once, even for multi-strip diffs.
	var additions = 0
	var deletions = 0
	for page in table.pages:
		additions += int(page.additions)
		deletions += int(page.deletions)
	added.text = "+%d" % additions
	removed.text = "−%d" % deletions
	desk.pages = table.pages
	desk.plates = table.boards
	pile = preload("res://review_pile.gd").new()
	table.layer.add_child(pile)
	var key = ""
	if scene.has("pull_url"):
		key = JSON.stringify([desk.github.account, scene.pull_url, scene.base, scene.head])
	pile.setup(table, key)
	pile.changed.connect(update_controls)
	pile.departing.connect(advance)
	if mark:
		controls.show()
	desk.environment.scale = Vector3(table.scale_factor, 1, table.scale_factor)
	show()
	desk.overview_info = "  " + revision + "    /    Right-click to review    /    M to move"
	if not warnings.is_empty():
		desk.overview_info += "    /    %d incomplete patches" % warnings.size()
	desk.fit()
	var first = unread(0, 1)
	if first >= 0:
		desk.focus(first)
	desk.camera()


func open_files():
	picker.open()


func fill_files(term):
	picker.items.clear()
	for entry in index.paths:
		var group = index.spreads[entry.spread].group
		var path = entry.path
		if not term.is_empty() and not (group + " " + path).containsn(term):
			continue
		var label = "%s   ·   %s" % [path.get_file(), group]
		if table.by_path[path] in pile.order:
			label = "✓  " + label
		if path in warnings:
			label = "⚠ " + label
		var i = picker.items.add_item(label + "    /    " + path.get_base_dir())
		picker.items.set_item_tooltip(i, path)
		picker.items.set_item_metadata(i, entry)


func choose_file(i):
	var entry = picker.items.get_item_metadata(i)
	picker.hide()
	desk.focus(table.by_path[entry.path])


func highlight(slot):
	group_start = 0
	focused_slot = slot
	update_controls()
	previous.disabled = unread(slot - 1, -1) < 0
	next.disabled = unread(slot + 1, 1) < 0
	counter.text = "%d / %d" % [slot + 1, desk.pages.size()] if slot >= 0 else ""
	var menu = groups.get_popup()
	for i in menu.item_count:
		menu.set_item_checked(i, slot >= 0 and desk.pages[slot].board == i)
	if slot < 0:
		groups.text = "All components  ▾"
		groups.tooltip_text = "Jump to component"
		desk.heading.tooltip_text = ""
		desk.info.tooltip_text = ""
		return
	position_index = desk.pages[slot].spread
	var item = index.spreads[position_index]
	groups.text = item.group + "  ▾"
	groups.tooltip_text = item.group + " / %d files" % item.files
	var page = desk.pages[slot]
	desk.heading.text = page.title
	var folder = page.get("root", "").trim_suffix("/")
	desk.info.text = "  " + folder.get_file() + "    /    " + page.context
	desk.info.tooltip_text = "Matched " + page.evidence + " @ " + profile_revision
	if not page.get("consumers", []).is_empty():
		desk.info.tooltip_text += "\nPackage used by " + ", ".join(page.consumers)
	desk.heading.tooltip_text = page.path


func highlight_group(board):
	highlight(-1)
	groups.text = board.title + "  ▾"
	groups.get_popup().set_item_checked(desk.plates.find(board), true)
	group_start = board.first
	previous.disabled = unread(group_start - 1, -1) < 0
	next.disabled = unread(group_start, 1) < 0


func step(direction):
	var slot = focused_slot + direction if focused_slot >= 0 else group_start + mini(0, direction)
	slot = unread(slot, direction)
	if slot >= 0 and slot < desk.pages.size():
		desk.focus(slot)


func go(number):
	desk.inspect_board(table.components[number])


func visible_paths():
	var paths = {}
	for i in table.details:
		paths[table.tiles[i].path] = true
	return paths.keys()
