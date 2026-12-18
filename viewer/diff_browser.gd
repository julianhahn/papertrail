extends HBoxContainer
## Navigation for one immutable diff revision. Only the displayed spread is drawn.

const SearchPicker = preload("res://search_picker.gd")
var desk
var picker = SearchPicker.new()
var groups = MenuButton.new()
var files
var previous
var next
var counter = Label.new()
var index = {}
var position_index = 0
var base = ""
var revision = ""
var snapshot = {}
var warnings = []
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
	previous = desk.button(self, "‹", step.bind(-1))
	previous.tooltip_text = "Previous spread  ←"
	add_child(counter)
	counter.add_theme_font_size_override("font_size", 14)
	next = desk.button(self, "›", step.bind(1))
	next.tooltip_text = "Next spread  →"
	picker.install(
		desk,
		"Changed files",
		"Search by component, filename or path",
		"Select a file to focus its first diff card.",
		fill_files,
		choose_file,
		720
	)


func clear():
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
	show()
	go(0, prepared)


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
		if path in warnings:
			label = "⚠ " + label
		var i = picker.items.add_item(label + "    /    " + path.get_base_dir())
		picker.items.set_item_tooltip(i, path)
		picker.items.set_item_metadata(i, entry)


func choose_file(i):
	var entry = picker.items.get_item_metadata(i)
	picker.hide()
	if go(int(entry.spread)):
		desk.focus(int(entry.slot))


func highlight(slot):
	focused_slot = slot
	var focused = slot >= 0
	var first = position_index == 0
	var last = position_index + 1 == index.spreads.size()
	previous.disabled = first and slot <= 0
	next.disabled = last and (not focused or slot == desk.pages.size() - 1)
	var unit = "card" if focused else "spread"
	previous.tooltip_text = "Previous " + unit + "  ←"
	next.tooltip_text = "Next " + unit + "  →"
	if not focused:
		return
	var page = desk.pages[slot]
	desk.heading.text = page.title
	var folder = page.get("root", "").trim_suffix("/")
	desk.info.text = "  " + folder.get_file() + "    /    " + page.context
	desk.info.tooltip_text = "Matched " + page.evidence + " @ " + profile_revision
	if not page.get("consumers", []).is_empty():
		desk.info.tooltip_text += "\nPackage used by " + ", ".join(page.consumers)
	desk.heading.tooltip_text = page.path


func step(direction):
	var focused = focused_slot >= 0
	if focused:
		var slot = focused_slot + direction
		if slot >= 0 and slot < desk.pages.size():
			desk.focus(slot)
			return
	var target = position_index + direction
	if target < 0 or target >= index.spreads.size():
		return
	if go(target) and focused:
		desk.focus(0 if direction > 0 else desk.pages.size() - 1)


func go(number, prepared = null):
	var data = desk.catalog.read_json(base.path_join("spread-%d.json" % number))
	if not data.has("boards") or not data.has("pages"):
		desk.info.text = "Could not read this spread. Reopen the PR to rebuild."
		return false
	position_index = number
	desk.pages = data.pages
	desk.plates = data.boards
	if not desk.renderer.spread(desk.content, desk.plates, desk.pages, base, prepared):
		desk.info.text = "Could not display this spread."
		return false
	var item = index.spreads[number]
	var menu = groups.get_popup()
	for i in menu.item_count:
		menu.set_item_checked(i, menu.get_item_id(i) == number - int(item.part) + 1)
	groups.text = item.group + "  ▾"
	groups.tooltip_text = item.group + "   /   " + str(int(item.files)) + " files"
	counter.text = "%d / %d" % [number + 1, index.spreads.size()]
	desk.overview_info = "  " + revision + "    /    Double-click to read    /    ← → to browse"
	if not warnings.is_empty():
		desk.overview_info += "    /    %d incomplete patches" % warnings.size()
	desk.fit()
	desk.camera()
	return true
