extends Node3D
var root = OS.get_executable_path().get_base_dir()
var cam = Camera3D.new()
var content = Node3D.new()
var plates = []
var overview_title = ""
var overview_info = ""
const BoardLinks = preload("res://board_links.gd")
var library: bool:
	get:
		return flow.state == flow.State.OVERVIEW
var catalog = preload("res://project_catalog.gd").new()
var press_point = Vector2.ZERO
var pressed_id = ""
var heading = Label.new()
var help = Label.new()
var back
var actions = []


func make_notes():
	for i in 2:
		var note = Node3D.new()
		content.add_child(note)
		note.scale = Vector3.ONE * .56
		note.position = Vector3(-2.25 if i == 0 else 2.25, .04, .16)
		note.rotation.y = .097 if i == 0 else -.072
		part(note, Vector3.ZERO, Vector3(2.58, .075, 1.71), solid("ab8641" if i == 0 else "508c75"))
		var mesh = PlaneMesh.new()
		mesh.size = Vector2(2.58, 1.71)
		var m = solid("ffffff")
		m.albedo_texture = preload("res://previous.png") if i == 0 else preload("res://next.png")
		var face = instance(mesh, m, Vector3(0, .04, 0))
		face.reparent(note, false)
		actions.append({"id": "@previous" if i == 0 else "@next", "node": note})


var github
var feed = preload("res://pulls.gd").new()
var mode = "All"
var filters = HBoxContainer.new()
var entries = []
var piles = []
var hover = -1
var status = ""
var login_seen = ""
var rotations = {}
var mapping = {}

var tabs = {}


func spacer(row):
	var space = Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(space)


func configure_status_label(label):
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.draw.connect(
		func():
			if not browser.visible or browser.focused_slot < 0:
				label.tooltip_text = label.text
	)


func chrome_popup(menu):
	menu.add_theme_stylebox_override("panel", style("14272e", 9))
	menu.add_theme_stylebox_override("hover", style("284740", 5))
	menu.add_theme_color_override("font_color", Color("e7edeb"))
	menu.add_theme_color_override("font_hover_color", Color("f6dfaa"))
	menu.add_theme_constant_override("v_separation", 15)
	menu.add_theme_constant_override("h_separation", 10)
	menu.add_theme_font_size_override("font_size", 15)


func chrome_button(bt, active = false):
	bt.add_theme_font_size_override("font_size", 14)
	bt.add_theme_color_override("font_color", Color("172d2c" if active else "e3e5dc"))
	bt.add_theme_color_override("font_hover_color", Color("172d2c" if active else "ffffff"))
	bt.add_theme_stylebox_override("normal", style("efdbaf" if active else "00000000", 6))
	bt.add_theme_stylebox_override("hover", style("f8eaca" if active else "32484a", 6))
	bt.add_theme_stylebox_override("pressed", style("436562", 6))
	bt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


var repo_button: Button
var repo_panel = preload("res://search_picker.gd").new()
var selected_repo = ""
var preferences = ConfigFile.new()
var default_repo = ""
var inventory = []
var local_repos = {}


func setup_picker():
	var path = root.path_join("default-repo.txt")
	if FileAccess.file_exists(path):
		default_repo = FileAccess.get_file_as_string(path).strip_edges()
	preferences.load("user://repositories.cfg")
	restore_repo()
	repo_button = button(filters, "Repository", open_picker)
	repo_button.custom_minimum_size.x = 168
	repo_button.clip_text = true
	repo_button.add_theme_stylebox_override("normal", style("284340", 6))
	repo_panel.install(
		self,
		"Choose repository",
		"Find an owner or repository",
		"Counts include open PRs, review requests and their stack members.",
		fill_picker,
		choose_repo
	)


func restore_repo():
	selected_repo = preferences.get_value(
		"selection", login_seen if login_seen != "" else "local", default_repo
	)

	reviews.onboard(selected_repo)


func open_picker():
	repo_panel.open()


func fill_picker(term):
	var counts = {}
	for r in inventory:
		var name = r.repository.nameWithOwner
		counts[name] = counts.get(name, 0) + 1
	for name in local_repos:
		if not counts.has(name):
			counts[name] = 0
	for name in [default_repo, selected_repo]:
		if name != "" and not counts.has(name):
			counts[name] = 0
	var names = counts.keys()
	names.sort()
	names.push_front("")
	repo_panel.items.clear()
	for name in names:
		var title = "All repositories" if name == "" else name
		if term != "" and not title.to_lower().contains(term.to_lower()):
			continue
		var amount = inventory.size() if name == "" else counts[name]
		var idx = repo_panel.items.add_item(
			("✓  " if name == selected_repo else "     ") + title + "    ·    " + str(amount)
		)
		repo_panel.items.set_item_metadata(idx, name)
		if selected_repo == name:
			repo_panel.items.set_item_custom_fg_color(idx, Color("81decb"))


func choose_repo(idx):
	if idx < 0 or idx >= repo_panel.items.item_count:
		return
	selected_repo = repo_panel.items.get_item_metadata(idx)
	reviews.onboard(selected_repo)
	preferences.set_value("selection", login_seen if login_seen != "" else "local", selected_repo)
	preferences.save("user://repositories.cfg")
	repo_panel.hide()
	rotations.clear()
	save_view()
	apply_selection()


func apply_selection(background = false):
	var previous = entries
	entries = StackModel.select_rows(inventory, selected_repo, mode, login_seen)
	if library and (not background or (mode != "Local" and previous != entries)):
		var view = camera_pose()
		var previous_cards = {}
		var returning = []
		var next = {}
		if background:
			for row in entries:
				next[row.url] = true
			for pile in piles:
				for card in pile.cards:
					var url = card.get_meta("url")
					previous_cards[url] = card.global_transform
					if not next.has(url):
						card.reparent(archive, true)
						returning.append(card)
		show_folders()
		if background:
			restore_camera(view)
			motion.move_files(piles, previous_cards, returning)
	if repo_panel.visible:
		fill_picker(repo_panel.search.text)


const REFRESH_MS = 30000
var next_refresh = 0
var refresh_button: Button
var have_results = false


func refresh_feed():
	if github.account == "" or feed.active != 0 or feed.pending:
		return
	next_refresh = Time.get_ticks_msec() + REFRESH_MS
	refresh_button.disabled = true
	feed.fetch(github, "All")


# A public-only session must never restore a private CLI snapshot.
func cache_path():
	var scope = "public" if github.session_token != "" else "full"
	return "user://desk-" + (login_seen + scope).sha256_text() + ".json"


func save_view():
	if login_seen == "":
		return
	preferences.set_value(login_seen, "mode", mode)
	preferences.set_value(login_seen, "authors", by_author)
	preferences.set_value(login_seen, "tops", rotations.duplicate())
	preferences.save("user://repositories.cfg")


func save_inventory():
	if login_seen == "":
		return
	var path = cache_path()
	var f = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(inventory))
	f.flush()
	var ok = f.get_error() == OK
	f.close()
	if not ok or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		push_warning("Could not save the pull request list")


func restore_inventory():
	if login_seen == "":
		return
	mode = preferences.get_value(login_seen, "mode", "All")
	by_author = preferences.get_value(login_seen, "authors", false)
	rotations = preferences.get_value(login_seen, "tops", {}).duplicate()
	if not FileAccess.file_exists(cache_path()):
		return
	var rows = JSON.parse_string(FileAccess.get_file_as_string(cache_path()))
	if not rows is Array:
		return
	for row in rows:
		if (
			not row is Dictionary
			or not row.get("url", "").begins_with("https://github.com/")
			or not row.has_all(
				["repository", "createdAt", "updatedAt", "title", "number", "requested", "author", "isDraft"]
			)
		):
			return
	inventory = rows
	inventory.sort_custom(func(a, b): return a.createdAt > b.createdAt)
	have_results = true


func reset_feed():
	inventory = []
	entries = []
	rotations.clear()
	have_results = false
	by_author = false
	restore_inventory()
	status = "Loading…" if mode != "Local" else ""
	next_refresh = Time.get_ticks_msec() + REFRESH_MS
	refresh_button.disabled = github.account != ""
	feed.fetch(github, "All")
	apply_selection()


func select_view(value):
	mode = value
	rotations.clear()
	save_view()
	apply_selection()


func fetched(items, error):
	archive.startup_audio = false
	refresh_button.disabled = false
	refresh_button.text = "↻" if error == "" else "Retry"
	if error != "":
		status = "GitHub unavailable. Retrying automatically."
		if library and mode != "Local":
			info.text = status
		return
	var background = have_results
	have_results = true
	status = ""
	inventory = items
	inventory.sort_custom(func(a, b): return a.createdAt > b.createdAt)
	save_inventory()
	apply_selection(background)
	if not background and library and mode != "Local":
		motion.move_files(piles, {}, [])
	if library and mode != "Local" and background:
		info.text = (
			"  Newest first   /   " + str(entries.size()) + " open PRs"
			if not entries.is_empty()
			else "  No open PRs visible."
		)


const StackModel = preload("res://stack_model.gd")
var folder_art = preload("res://folder_art.gd").new()


func caption(node, txt, x, z, size_px, ink, width_px, lines = 1, hand = false):
	var label = Label3D.new()
	label.text = txt
	# Keep lettering just above the cover (.037) and below the next folder (.044).
	label.position = Vector3(x, .040, z)
	label.rotation.x = -PI / 2
	label.font_size = size_px
	label.pixel_size = .00085
	label.modulate = Color(ink)
	label.outline_size = 0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.width = width_px
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.line_spacing = 0
	if hand:
		label.font = handwriting
		label.rotation.y = .025
	var font = handwriting if hand else ThemeDB.fallback_font
	var t = txt
	while (
		t.length() > 1
		and (
			font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, width_px, size_px).y
			> font.get_height(size_px) * lines + 2
		)
	):
		t = t.left(-1)
		label.text = t + "…"
	node.add_child(label)


var handwriting = SystemFont.new()
const Clip = preload("res://github_clip.gd")
var pin_tip = Label.new()
var renderer = preload("res://page_renderer.gd").new()
var browser = preload("res://diff_browser.gd").new()
var reviews = preload("res://review_service.gd").new()
var flow = preload("res://desk_flow.gd").new()
var reader = preload("res://folder_reader.gd").new()
var agent_panel = preload("res://agent_panel.gd").new()
var by_author = false
var sort_button
var archive
var motion = preload("res://folder_motion.gd").new()


func sort_piles():
	var old = {}
	for p in piles:
		for obj in p.cards:
			old[obj.get_meta("url")] = obj.global_transform
	by_author = not by_author
	rotations.clear()
	save_view()
	var view = camera_pose()
	show_folders()
	restore_camera(view)
	motion.sort(piles, old)


func place(p, i):
	var depth = mini(i, 5)
	return Vector3(.047 * depth, .03 + (p.drawn - i) * p.step, -.037 * depth)


func settle_pile(p):
	if p.motion:
		p.motion.kill()
	for i in p.cards.size():
		p.cards[i].position = place(p, i)
		p.cards[i].rotation.y = -.018 + i * .009
	p.count.text = ("%d / %d" % [p.index + 1, p.rows.size()]) if p.rows.size() > 1 else ""
	p.count.position = Vector3(.28, place(p, 0).y + .068, .532)
	p.count.visible = true


func draw_pile(p):
	for card in p.cards:
		card.hide()
		card.queue_free()
	p.cards = []
	for i in p.drawn:
		p.cards.append(folder_art.folder_card(p, p.rows[(p.index + i) % p.rows.size()]))
	settle_pile(p)


func cycle(direction):
	pin_tip.hide()
	motion.settle()
	if hover < 0 or hover >= piles.size():
		return
	var p = piles[hover]
	if p.rows.size() < 2:
		return
	settle_pile(p)
	var forward = direction > 0
	p.index = posmod(p.index + direction, p.rows.size())
	for r in p.rows:
		rotations.erase(r.url)
	if p.index != 0:
		rotations[p.rows[p.index].url] = true
	save_view()
	if p.drawn < p.rows.size():
		var old = p.cards.pop_front() if forward else p.cards.pop_back()
		old.hide()
		old.queue_free()
		if forward:
			p.cards.append(folder_art.folder_card(p, p.rows[(p.index + p.drawn - 1) % p.rows.size()]))
		else:
			p.cards.push_front(folder_art.folder_card(p, p.rows[p.index]))
	elif forward:
		p.cards.push_back(p.cards.pop_front())
	else:
		p.cards.push_front(p.cards.pop_back())
	var last = p.drawn - 1 if forward else 0
	var node = p.cards[last]
	node.position = place(p, 0 if forward else p.drawn - 1)
	var out = Vector3(.09 * direction, node.position.y + .04, -1.37)
	var dest = place(p, last)
	var outer = Vector3(out.x, dest.y + .01, out.z)
	var tw = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	p.motion = tw
	p.count.hide()
	tw.tween_property(node, "position", out, .17)
	tw.tween_property(node, "rotation:y", direction * .08, .17)
	tw.tween_property(node, "position", outer, .09).set_delay(.17).from(out)
	tw.tween_property(node, "position", dest, .17).set_delay(.26).from(outer)
	tw.tween_property(node, "rotation:y", -.018 + last * .009, .17).set_delay(.26)
	for i in p.cards.size():
		if i != last:
			tw.tween_property(p.cards[i], "position", place(p, i), .10).set_delay(.16)
	tw.finished.connect(
		func():
			p.motion = null
			settle_pile(p)
	)


func pick_action(id):
	if agent_panel.job != null and (id.begins_with("https://") or id.begins_with("local:")):
		agent_panel.show()
		return
	if id == "@previous":
		cycle(-1)
	elif id == "@next":
		cycle(1)
	elif id.begins_with("local:"):
		enter_folder(id.trim_prefix("local:"))

	elif id.begins_with("@clip:https://github.com/"):
		pin_tip.hide()
		OS.shell_open(id.trim_prefix("@clip:"))
	elif id.begins_with("https://github.com/"):
		for pile in piles:
			if pile.rows[pile.index].url == id:
				reader.open(pile)
				return


func clear_layout():
	move_mode = false
	drag = false
	browser.clear()
	if reader.card:
		reader.clear()
	motion.cancel()
	pin_tip.hide()
	for p in piles:
		if p.motion:
			p.motion.kill()
	piles.clear()
	hover = -1
	actions.clear()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func solid(c):
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(c)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func part(parent, at, size, m):
	var o = box(at, size, m)
	o.reparent(parent, false)
	return o


var trace = []
var step_index = -1
var trace_btn
var trace_prev


func trace_reset():
	step_index = -1
	trace_prev.hide()
	trace_btn.visible = not trace.is_empty()
	trace_btn.text = "Follow flow"


func trace_to(n):
	if n < 0 or n >= trace.size():
		fit()
		camera()
		return
	for i in pages.size():
		if pages[i].id == trace[n]:
			step_index = n
			trace_prev.show()
			trace_btn.text = (
				("%d/%d  " % [n + 1, trace.size()]) + ("Next >" if n + 1 < trace.size() else "Overview")
			)
			focus(i)
			camera()
			return


func set_window_title(subject):
	get_window().title = subject + "   /   Papertrail"


func switch_view(next):
	flow.reset(next)
	filters.visible = library
	heading.visible = not library
	back.visible = not library


func show_folders():
	switch_view(flow.State.OVERVIEW)
	trace = []
	trace_reset()
	clear_layout()
	if not agent_panel.visible or not current.is_empty():
		agent_panel.context("")
	agent_panel.launch.hide()
	agent_panel.config.summary.show()
	help.hide()
	current = ""
	version = ""
	pages = []
	repo_button.text = ("All repos" if selected_repo == "" else selected_repo.get_slice("/", 1)) + "  ▾"
	repo_button.tooltip_text = reviews.describe(selected_repo)
	var local = catalog.local_folders(root, projects, selected_repo)
	local_repos = local.repos
	mapping = local.mapping
	for obj in content.get_children():
		obj.queue_free()
	var local_view = mode == "Local" or github.account == ""
	var searching = (
		mode != "Local"
		and (github.state == "checking" or (not local_view and not have_results and status == "Loading…"))
	)
	archive.visible = not local_view or searching
	var rows = [] if searching else (local.rows if local_view else entries)
	for name in tabs:
		var active_tab = name == ("Local" if local_view else mode)
		chrome_button(tabs[name], active_tab)
		tabs[name].text = name + ("  " + str(rows.size()) if active_tab else "")
	var view_status = status
	if not local_view and rows.is_empty() and status == "":
		view_status = (
			"No open PRs visible. Browser sign-in only covers public repositories."
			if github.session_token != ""
			else "No open pull requests here."
		)
	sort_button.visible = not local_view
	sort_button.text = "Newest" if by_author else "By author"
	var groups = StackModel.group_rows(rows, by_author and mode != "Local" and github.account != "")
	var overflow = groups.size() > 12
	if overflow:
		var extra = []
		for group in groups.slice(12):
			extra.append_array(group)
		extra.sort_custom(func(a, b): return a.get("createdAt", "") > b.get("createdAt", ""))
		groups.resize(12)
		groups.append(extra)
	heading.text = ("Local" if local_view else mode) + "  ·  " + str(rows.size())
	info.text = (
		"  "
		+ (
			"Local projects"
			if local_view
			else (
				view_status
				if view_status != ""
				else (
					"Newest first   /   "
					+ str(rows.size())
					+ " open PRs"
					+ ("   /   Public access only" if github.session_token != "" else "")
				)
			)
		)
	)
	if have_results and not local_view and status.begins_with("Loading"):
		info.text = "  Showing saved pull requests while GitHub refreshes"
	if searching:
		info.text = "  Looking for pull requests…"
	help.text = "" if searching else "Click to open    /    Scroll to zoom"
	set_window_title("Project folders")
	var cols = mini(groups.size(), 4)
	var num_rows = ceili(mini(groups.size(), 12) / 4.0)
	for i in groups.size():
		var items = groups[i]
		var key = items[0].url
		var first = 0
		for j in items.size():
			if rotations.has(items[j].url):
				first = j
				break
		var node = Node3D.new()
		content.add_child(node)
		var extra = i == 12
		var x = (
			4.88
			if extra
			else (i % 4 - (cols - 1) * .5) * (2.40 if overflow else 2.74) - (.99 if overflow else 0.0)
		)
		var z = .42 if extra else (floori(i / 4.0) - (num_rows - 1) * .5) * 2.29
		node.position = Vector3(x, .045, z)
		node.scale = Vector3.ONE * (1.31 if overflow else 1.42)
		node.rotation.y = sin(i * 4.3) * .075
		var drawn = mini(16, items.size())
		var p = {
			"node": node,
			"cards": [],
			"rows": items,
			"drawn": drawn,
			"key": key,
			"index": first,
			"motion": null,
			"step": (.055 if drawn < 7 else .044) if not extra else minf(.09, .95 / drawn),
			"extra": extra
		}
		piles.append(p)
		caption(node, "", .28, .535, 62, "28231b", 405)
		p.count = node.get_child(0)
		draw_pile(p)
		if extra:
			caption(node, "+" + str(items.size()) + " MORE", 0, .95, 81, "ffe4ac", 1500)
	make_notes()
	for a in actions:
		a.node.hide()
	fit()
	camera()


func over_clip(card, pt):
	var clip = card.get_node_or_null("Spine/GitHubClip")
	if not clip or not clip.is_visible_in_tree() or cam.is_position_behind(clip.global_position):
		return false
	var center = cam.unproject_position(clip.global_position)
	var edge = cam.unproject_position(
		clip.global_position + cam.global_basis.x * Clip.RADIUS * card.global_basis.x.length()
	)
	return pt.distance_to(center) <= maxf(10, center.distance_to(edge))


func under_mouse(pt):
	if motion.filing():
		return ""
	pin_tip.hide()
	for pile in piles:
		var card = pile.cards[0]
		if over_clip(card, pt):
			if hover != piles.find(pile):
				hover = -1
				for arrow in actions:
					arrow.node.hide()
			pin_tip.show()
			pin_tip.position = (pt + Vector2(14, 17)).min(
				get_viewport().get_visible_rect().size - pin_tip.size - Vector2(5, 5)
			)
			return "@clip:" + card.get_meta("github_url")
	var ray = cam.project_ray_normal(pt)
	var origin = cam.project_ray_origin(pt)
	for a in actions:
		if a.node.visible:
			var pt3 = Plane(Vector3.UP, a.node.position.y + .02).intersects_ray(origin, ray)
			if pt3 != null:
				var local = a.node.to_local(pt3)
				if abs(local.x) < 1.36 and abs(local.z) < .92:
					return a.id
	for i in piles.size():
		var p = piles[i]
		var v = Plane(Vector3.UP, p.node.position.y + (place(p, 0).y + .06) * p.node.scale.y).intersects_ray(
			origin, ray
		)
		if v == null:
			continue
		var q = p.node.to_local(v)
		if abs(q.x) < .58 and q.z > -.825 and q.z < .68:
			hover = i
			for j in actions.size():
				var note = actions[j].node
				note.visible = p.rows.size() > 1
				note.scale = Vector3.ONE * .215
				note.position = p.node.to_global(
					Vector3(-.704 if j == 0 else .704, place(p, 0).y + .12, -.04)
				)
			return p.rows[p.index].url
	hover = -1
	for a in actions:
		a.node.hide()
	return ""


func close_folder():
	if flow.active():
		agent_panel.hide()
		show_folders()
	elif reader.card:
		reader.close()
	else:
		show_folders()


func enter_folder(id, prepared = null):
	if not id in projects:
		return
	switch_view(flow.State.MAP)
	clear_layout()
	archive.hide()
	var pr_url = catalog.scene(root, id).get("pull_url", "")
	agent_panel.config.summary.visible = pr_url.begins_with("https://github.com/")
	help.visible = not agent_panel.config.summary.visible
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	help.text = "Drag to pan    /    Scroll to zoom    /    Double-click a sheet"
	load_project(id, true, prepared)
	agent_panel.context(pr_url)
	camera()


var info = Label.new()
var zoom_label = Label.new()
var projects = []
var current = ""
var version = ""
var pages = []
var environment = preload("res://desk_room.gd").new()


func desk_scale():
	return browser.table.scale_factor if browser.visible else 1.


var aim = Vector3.ZERO
var dist = 13.0
var angle = 0.56
var offset = 0.0
var drag = false
var move_mode = false
var prior_status = ""
const MOVE_HINT = "  Move    /    Click or press M to stop"
var tab_index = 0
var timer = 0.0
var plane = Plane(Vector3.UP, 0.07)
var bar = HBoxContainer.new()
var bottom = HBoxContainer.new()


func _ready():
	folder_art.desk = self
	add_child(folder_art)
	if OS.has_feature("editor"):
		root = ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	DisplayServer.window_set_min_size(Vector2i(850, 560))

	add_child(environment)
	environment.build(cam)
	add_child(content)
	archive = preload("res://archive.gd").new()
	add_child(archive)
	motion.archive = archive
	add_child(motion)

	add_child(cam)
	cam.current = true
	cam.fov = 43
	cam.near = 0.02
	var layer = CanvasLayer.new()
	add_child(layer)
	setup_bars(layer)
	setup_overview(layer)
	setup_footer(layer)
	if not "--requested" in OS.get_cmdline_user_args():
		catalog.skip_request(root)
	poll()
	camera()


func setup_bars(layer):
	pin_tip.text = "Open on GitHub"
	pin_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin_tip.add_theme_stylebox_override("normal", style("12232b", 6))
	pin_tip.add_theme_font_size_override("font_size", 14)
	pin_tip.z_index = 20
	layer.add_child(pin_tip)
	pin_tip.hide()
	for row in [bar, bottom]:
		var panel = PanelContainer.new()
		layer.add_child(panel)
		panel.add_theme_stylebox_override("panel", style("12232bf5", 0))
		panel.set_anchors_and_offsets_preset(
			Control.PRESET_TOP_WIDE if row == bar else Control.PRESET_BOTTOM_WIDE
		)
		panel.grow_vertical = Control.GROW_DIRECTION_END if row == bar else Control.GROW_DIRECTION_BEGIN
		panel.add_child(row)
		row.add_theme_constant_override("separation", 6)
	var logo = TextureRect.new()
	logo.texture = preload("res://icon.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(38, 32)
	bar.add_child(logo)


func setup_overview(layer):
	var title = Label.new()
	title.text = "Papertrail   "
	title.add_theme_font_size_override("font_size", 14)
	title.modulate = Color("f6e4be")
	bar.add_child(title)
	back = button(bar, "Close folder", close_folder)
	trace_prev = button(bar, "<", func(): trace_to(step_index - 1))
	trace_btn = button(bar, "Follow write", func(): trace_to(step_index + 1))
	trace_reset()
	configure_status_label(heading)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(heading)
	browser.install(self, bar)
	reviews.desk = self
	add_child(reviews)
	flow.install(self, bar)
	reviews.index_changed.connect(
		func(repo):
			if repo_button and repo == selected_repo:
				repo_button.tooltip_text = reviews.describe(repo)
	)
	agent_panel.install(self, layer, bar)
	filters.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(filters)
	setup_picker()
	spacer(filters)
	handwriting.font_names = ["Segoe Print", "Comic Sans MS"]
	handwriting.font_weight = 700
	archive.build(self)
	for option in ["All", "My PRs", "Reviews", "Local"]:
		tabs[option] = button(filters, option, select_view.bind(option))
	spacer(filters)
	sort_button = button(filters, "By author", sort_piles)
	refresh_button = button(filters, "↻", refresh_feed)
	refresh_button.tooltip_text = "Refresh now · Automatic every 30 seconds"
	var view = MenuButton.new()
	view.text = "View  ▾"
	bar.add_child(view)
	chrome_button(view)
	var menu = view.get_popup()
	chrome_popup(menu)
	for item in ["Fit to desk     F", "Overhead", "Room", "Open project files", "Refresh repository index"]:
		menu.add_item(item)
	menu.about_to_popup.connect(
		func(): menu.set_item_disabled(4, not library or selected_repo.is_empty() or login_seen.is_empty())
	)
	menu.id_pressed.connect(
		func(id):
			match id:
				0:
					fit()
				1:
					fit(false)
				2:
					room()
				3:
					OS.shell_open(root.path_join("projects"))
				4:
					reviews.onboard(selected_repo, true)
	)
	add_child(feed)
	feed.loaded.connect(fetched)
	github = preload("res://github_access.gd").new()
	github.name = "GitHubAccess"
	add_child(github)
	github.mount(layer, bar)
	chrome_button(github.badge)
	var controls = preload("res://window_controls.gd").new()
	controls.name = "WindowControls"
	add_child(controls)
	controls.install(layer, bar)
	var adapt = adapt_controls.bind(title)
	adapt.call()
	get_viewport().size_changed.connect(adapt)


func setup_footer(layer):
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	configure_status_label(info)
	info.add_theme_font_size_override("font_size", 14)
	bottom.add_child(info)
	add_child(reader)
	add_child(flow)
	reader.install(self, layer)
	help.text = "Drag to pan    /    Scroll to zoom    /    Double-click a sheet"
	help.clip_text = true
	help.custom_minimum_size.x = 315
	help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help.add_theme_font_size_override("font_size", 14)
	bottom.add_child(help)
	browser.install_review(bottom)
	agent_panel.config.footer(bottom)
	button(bottom, " - ", func(): zoom(1.2, get_viewport().size * 0.5))
	bottom.add_child(zoom_label)
	button(bottom, " + ", func(): zoom(0.82, get_viewport().size * 0.5))
	get_viewport().size_changed.connect(
		func():
			if library:
				fit()
	)


func adapt_controls(title):
	var width = get_viewport().get_visible_rect().size.x
	var narrow = width < 1020
	title.visible = width >= 1120
	repo_button.custom_minimum_size.x = 168 if title.visible else 116
	github.badge.clip_text = narrow
	github.badge.custom_minimum_size.x = 65 if narrow else 0
	browser.groups.custom_minimum_size.x = 98 if narrow else 152
	bar.add_theme_constant_override("separation", 2 if narrow else 6)
	filters.add_theme_constant_override("separation", 1 if narrow else 4)


func style(c, r):
	var st = StyleBoxFlat.new()
	st.bg_color = Color(c)
	st.set_corner_radius_all(r)
	st.set_content_margin_all(7)
	return st


func button(row, t, fn):
	var bt = Button.new()
	bt.text = t
	chrome_button(bt)
	bt.pressed.connect(fn)
	row.add_child(bt)
	return bt


func poll():
	catalog.scan(root)
	projects = catalog.ids
	var requested = catalog.take_request(root)
	if requested != "":
		if requested != current:
			enter_folder(requested)
		else:
			load_project(requested, false)
		ack()
		return
	if reader.card:
		return
	if not library and current in projects:
		load_project(current, false)
		return
	if catalog.consume_changes() or not library:
		show_folders()


func load_project(id, reset, prepared = null):
	var path = root.path_join("projects/" + id)
	var d = catalog.scene(root, id)
	if not d.has("version") or (current == id and version == d.version):
		return
	var reuse = prepared != null and prepared.get_meta("version") == d.version
	var base = path.path_join(d.version)
	current = id
	version = d.version
	overview_title = d.title
	heading.text = d.title
	set_window_title(d.title)
	trace = d.get("trace", [])
	trace_reset()
	if d.get("format", "") == "file-diff-v1":
		browser.open(d, base, prepared if reuse else null)
	else:
		browser.clear()
		show_curated(d, base, reset)
	ack()


func show_curated(d, base, reset):
	pages = d.pages
	overview_info = "  " + d.revision + "    /    Double-click a board to inspect"
	plates = d.get("boards", [])
	if plates.is_empty():
		overview_info = "  " + d.revision + "   /   Red = direct call"
	info.text = overview_info
	if not renderer.spread(content, plates, pages, base):
		info.text = "One or more project images are missing. Rebuild this project."
		return
	var anchors = {}
	for p in pages:
		for key in p.anchors:
			anchors[key] = Vector3(p.x, p.w * .5, p.z + (p.anchors[key] - .5) * p.h)
	BoardLinks.new().draw(self, anchors, d.calls)
	if reset:
		fit()


func ack():
	catalog.acknowledge(root, current, version, pages.size())


func instance(mesh, m, at):
	var o = MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = m
	content.add_child(o)
	o.position = at
	return o


func box(at, size, m):
	var mesh = BoxMesh.new()
	mesh.size = size
	return instance(mesh, m, at)


var camera_motion: Tween
var zoom_target = 0.
var panel_width = 0.


func stop_camera():
	if camera_motion and camera_motion.is_valid():
		camera_motion.kill()
	zoom_target = 0.


func pan_to(center, distance, tilt, rotation_y = 0.):
	stop_camera()
	var duration = .42
	if browser.visible and browser.pile.flying >= 0:
		duration = browser.pile.DURATION
	camera_motion = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	camera_motion.tween_property(self, "aim", center, duration)
	camera_motion.tween_property(self, "dist", distance, duration)
	camera_motion.tween_property(self, "angle", tilt, duration)
	camera_motion.tween_property(self, "offset", rotation_y, duration)


func fit(lean = true):
	if browser.visible:
		browser.highlight(-1)
	if reader.card:
		pan_to(reader.center(), reader.distance(), .16 if lean else 0., reader.card.global_rotation.y)
		return
	trace_reset()
	if not library:
		heading.text = overview_title
		info.text = overview_info
	var tilt = 0. if browser.visible or not lean else (.34 if library else .56)
	var center = Vector3(0, 0, .39 if tilt > 0 else 0)
	var distance = fit_distance()
	if library and archive.visible:
		center.x = 1.95
		distance = maxf(11.9, 22.1 / aspect() + 1.65)
	pan_to(center * desk_scale(), distance * desk_scale(), tilt)


func fit_distance():
	return maxf(11.45, 16.75 / aspect() + 1.57)


func aspect():
	var size = get_viewport().get_visible_rect().size
	return size.x / size.y


func room():
	pan_to(Vector3(0, 1, -1.25), 17.8 * desk_scale(), 1.15, -.29)


func focus(i):
	if i < 0:
		fit()
		return
	if browser.visible and i in browser.pile.order:
		if browser.pile.flying >= 0:
			return
		browser.pile.change(i, true)
	var p = pages[i]
	for q in plates:
		if q.id == p.get("environment", ""):
			heading.text = q.title + "    /    " + p.title
			info.text = "  " + q.host + "    /    " + q.entry
	if browser.visible:
		browser.highlight(i)
	var visible_height = minf(p.h, 1.39) if browser.visible else p.h
	var center = Vector3(p.x, 0, p.z + .05 - (p.h - visible_height) * .5)
	pan_to(center, max(visible_height * 1.65, p.w * 1.52 / aspect()), 0. if browser.visible else .24)


func inspect_board(q):
	if browser.visible:
		browser.highlight_group(q)
	pan_to(Vector3(q.x, 0, q.z), max(q.h * 1.65, q.w * 1.55 / aspect()), 0. if browser.visible else .14)
	if q.id != "@key":
		heading.text = q.title
		info.text = "  " + q.host + "    /    " + q.entry


func camera_pose():
	return {"dist": dist, "aim": aim, "angle": angle, "offset": offset}


func restore_camera(pose):
	pan_to(pose.aim, pose.dist, pose.angle, pose.offset)


func camera():
	var vp = get_viewport()
	var res = vp.get_visible_rect().size
	var scale_factor = clampf(sqrt(8500000.0 / (res.x * res.y)), 1.0, 2.0) if angle == 0.0 else 1.0
	if not is_equal_approx(vp.scaling_3d_scale, scale_factor):
		vp.scaling_3d_scale = scale_factor
	var aside = minf(panel_width, res.x * .8)
	var distance = dist * maxf(1., res.x / (res.x - aside) * .87) if aside else dist
	cam.position = aim + Vector3(sin(offset) * sin(angle), cos(angle), cos(offset) * sin(angle)) * distance
	cam.h_offset = distance * tan(deg_to_rad(cam.fov * .5)) * aside / res.y
	cam.rotation = Vector3(angle - PI / 2, offset, 0)
	if browser.visible:
		browser.table.update_detail(aim, distance, aspect())
	zoom_label.text = str(roundi(1145 * desk_scale() / dist)) + "%"


func hit(pt):
	return plane.intersects_ray(cam.project_ray_origin(pt), cam.project_ray_normal(pt))


func zoom(f, pt):
	var target = clampf((zoom_target if zoom_target > 0 else dist) * f, .45, 20 * desk_scale())
	stop_camera()
	zoom_target = target
	camera_motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	camera_motion.tween_method(zoom_frame.bind(pt), dist, target, .16)
	camera_motion.tween_callback(func(): zoom_target = 0.)


func zoom_frame(value, pt):
	var before = hit(pt)
	dist = value
	camera()
	var after = hit(pt)
	if before != null and after != null:
		aim += before - after
	camera()


func note_url(pos):
	var point = hit(pos)
	if point == null:
		return ""
	for p in pages:
		var x = (point.x - p.x) / p.w + .5
		if x < .11 or x > .96:
			continue
		var y = (point.z - p.z) / p.h + .5
		for i in p.get("links", []).size():
			if abs(y - p.anchors["@note" + str(i)]) <= p.anchors["@size" + str(i)] * .5:
				return p.links[i]
	return ""


var pressed_note = ""

const ARROW_DIRECTIONS = {
	KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT, KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN
}


func jump_to_sheet(direction):
	var center = get_viewport().get_visible_rect().get_center()
	var origin = hit(center)
	var ahead = hit(center + direction * 32.)
	if origin == null or ahead == null:
		return
	var ray = Vector2(ahead.x - origin.x, ahead.z - origin.z).normalized()
	var target = browser.table.neighbor(Vector2(origin.x, origin.z), ray, browser.pile.order)
	if target >= 0:
		focus(target)
		camera()


func _unhandled_input(e):
	if agent_panel.visible and e is InputEventKey:
		if e.pressed and e.keycode == KEY_ESCAPE:
			agent_panel.hide()
		return
	if browser.visible and e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_SPACE:
			move_mode = false
			var center = hit(get_viewport().get_visible_rect().get_center())
			if center != null:
				for i in pages.size():
					var file = pages[i]
					if abs(center.x - file.x) < file.w * .5 and abs(center.z - file.z) < file.h * .5:
						if i not in browser.pile.order and browser.pile.flying < 0:
							browser.highlight(i)
							browser.mark_current()
						break
			return
		if e.keycode == KEY_R and not e.ctrl_pressed:
			browser.mark_current()
			return
		if e.keycode == KEY_Z and e.ctrl_pressed:
			browser.undo_last()
			return
		if e.keycode == KEY_M or (move_mode and e.keycode == KEY_ESCAPE):
			move_mode = not move_mode
			return
		move_mode = false
	if (
		browser.visible
		and move_mode
		and e is InputEventMouseButton
		and e.pressed
		and e.button_index == MOUSE_BUTTON_LEFT
	):
		move_mode = false
		drag = false
		return
	if browser.visible and e is InputEventKey and e.pressed and e.ctrl_pressed and e.keycode == KEY_P:
		browser.open_files()
		return
	if browser.visible and e is InputEventKey and e.pressed and e.keycode in ARROW_DIRECTIONS:
		if not e.echo:
			jump_to_sheet(ARROW_DIRECTIONS[e.keycode])
		return
	if flow.active():
		if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
			close_folder()
		return
	if reader.pointer(e):
		return
	if browser.visible and e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		if e.pressed:
			press_point = e.position
		elif press_point.distance_to(e.position) < 5:
			drag = false
			var point = hit(e.position)
			if point != null:
				for i in pages.size():
					var file = pages[i]
					if abs(point.x - file.x) < file.w * .5 and abs(point.z - file.z) < file.h * .5:
						browser.pile.change(i)
						return
	if not library and e is InputEventMouseButton and e.button_index == 1:
		if (
			browser.visible
			and not e.pressed
			and press_point.distance_to(e.position) < 5
			and browser.pile.contains_point(hit(e.position))
		):
			drag = false
			browser.undo_last()
			return
		var url = note_url(e.position)
		if e.pressed:
			pressed_note = url
			press_point = e.position
		elif url != "" and url == pressed_note and press_point.distance_to(e.position) < 5:
			drag = false
			pressed_note = ""
			if url.begins_with("https://github.com/"):
				OS.shell_open(url)
			return
	if library:
		if e is InputEventMouseMotion:
			var id = under_mouse(e.position)
			Input.set_default_cursor_shape(
				Input.CURSOR_POINTING_HAND if id.begins_with("@") else Input.CURSOR_ARROW
			)

		if e is InputEventMouseButton and e.button_index == 1:
			if e.pressed:
				press_point = e.position
				pressed_id = under_mouse(e.position)
			elif (
				pressed_id != ""
				and pressed_id == under_mouse(e.position)
				and press_point.distance_to(e.position) < 6
			):
				drag = false
				pick_action(pressed_id)
				return
	if e is InputEventMouseButton:
		if e.button_index in [1, 2, 3]:
			drag = e.pressed
			if e.double_click and e.pressed:
				var p = hit(e.position)
				if p != null:
					for i in pages.size():
						if browser.visible and i in browser.pile.order:
							continue
						var q = pages[i]
						if abs(p.x - q.x) < q.w * .5 and abs(p.z - q.z) < q.h * .5:
							focus(i)
							camera()
							return
					if not library:
						for q in plates:
							if abs(p.x - q.x) < q.w * .5 and abs(p.z - q.z) < q.h * .5:
								inspect_board(q)
								break
		elif e.pressed and e.button_index in [4, 5]:
			zoom(pow(.84, e.factor if e.button_index == 4 else -e.factor), e.position)
	if e is InputEventMouseMotion and (move_mode or (drag and e.button_mask != 0)):
		stop_camera()
		var a = hit(e.position - e.relative)
		var b = hit(e.position)
		if a != null and b != null:
			aim += a - b
	if e is InputEventKey and e.pressed:
		if e.keycode == KEY_F:
			fit()
		if e.keycode == KEY_ESCAPE and not library:
			close_folder()
		if library and not e.echo:
			if e.keycode == KEY_LEFT:
				cycle(-1)
			if e.keycode == KEY_RIGHT:
				cycle(1)
		if e.keycode == KEY_TAB and pages.size() > 0:
			if browser.visible:
				browser.step(1)
				return
			focus(tab_index % pages.size())
			tab_index += 1
	camera()


func pan_with_keys(delta):
	var owner = get_viewport().gui_get_focus_owner()
	if (
		not get_window().has_focus()
		or browser.picker.visible
		or agent_panel.visible
		or owner is LineEdit
		or owner is TextEdit
	):
		return
	if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_ALT) or Input.is_key_pressed(KEY_META):
		return
	var direction = Vector3(
		int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)),
		0,
		int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W))
	)
	if direction.is_zero_approx():
		return
	stop_camera()
	aim += direction.normalized().rotated(Vector3.UP, offset) * dist * .65 * delta


func _process(delta):
	var panel_target = agent_panel.size.x + 24. if agent_panel.visible and not library else 0.
	panel_width = move_toward(panel_width, panel_target, delta * 2000.)
	if browser.visible:
		pan_with_keys(delta)
		if not get_window().has_focus() or browser.picker.visible:
			move_mode = false
		if Input.get_mouse_button_mask() == 0:
			drag = false
		var moving = move_mode or drag
		Input.set_default_cursor_shape(Input.CURSOR_MOVE if moving else Input.CURSOR_DRAG)
		if move_mode and info.text != MOVE_HINT:
			prior_status = info.text
			info.text = MOVE_HINT
		elif not move_mode and info.text == MOVE_HINT:
			info.text = prior_status
	if pin_tip.visible and (get_viewport().gui_get_hovered_control() != null or not get_window().has_focus()):
		pin_tip.hide()
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	archive.searching = github.state == "checking" or feed.active != 0 or feed.pending
	if (
		library
		and archive.visible
		and github.state != "checking"
		and github.account == ""
		and login_seen == ""
	):
		show_folders()
	if github.account != login_seen:
		if flow.active():
			show_folders()
		elif reader.card:
			reader.close(true)
		login_seen = github.account
		restore_repo()
		reset_feed()
	elif library and mode != "Local" and login_seen != "" and Time.get_ticks_msec() >= next_refresh:
		refresh_feed()
	timer += delta
	if timer > .6:
		timer = 0
		poll()
	if not camera_motion or not camera_motion.is_running():
		aim.x = clamp(aim.x, -6 * desk_scale(), 6 * desk_scale())
		aim.z = clamp(aim.z, -4 * desk_scale(), 4 * desk_scale())
	camera()


func _exit_tree():
	if FileAccess.file_exists(root.path_join("alive")):
		DirAccess.remove_absolute(root.path_join("alive"))
