extends Control

var panel
var desk
var summary
var badges = {}
var providers = {}
var fields = {}
var catalogs = {}
var pending = {}
var note = Label.new()
var clock = 0.
var board = Control.new()
var col = VBoxContainer.new()
var apply_pr
var apply_default
var draft = {}
var selected_agent = ""
var scope = ""
var title = Label.new()
const INK = "273c34"
const GREEN = "205849"


func paper_button(b, active = false):
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var bg = GREEN if active else "eae0ca"
		if state in ["hover", "pressed"]:
			bg = "35775f" if active else "ded0af"
		if state == "focus":
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
			continue
		b.add_theme_stylebox_override(state, desk.style(bg, 6))
		b.add_theme_color_override(
			"font_" + ("" if state == "normal" else state + "_") + "color", Color("fff9e6" if active else INK)
		)
	b.add_theme_color_override("font_focus_color", Color("fff9e6" if active else INK))
	b.add_theme_color_override("font_disabled_color", Color("908777"))
	if b is OptionButton:
		b.add_theme_color_override("font_color", Color(INK))
		b.add_theme_color_override("font_hover_color", Color(INK))


func install(owner_panel, d):
	panel = owner_panel
	desk = d
	hide()
	panel.get_parent().add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(board)
	board.rotation = .014
	board.draw.connect(draw_board)
	board.add_child(col)
	col.position = Vector2(35, 40)
	col.add_theme_constant_override("separation", 10)
	var top = HBoxContainer.new()
	col.add_child(top)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", desk.handwriting)
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(INK))
	top.add_child(title)
	paper_button(d.button(top, "Refresh", discover))
	paper_button(d.button(top, "×", hide))
	var row = HBoxContainer.new()
	col.add_child(row)
	for name_ in ["Codex", "Claude"]:
		var b = d.button(row, name_, choose.bind(name_))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		providers[name_] = b
	for key in ["model", "effort", "fast"]:
		var line = HBoxContainer.new()
		col.add_child(line)
		var label = Label.new()
		label.custom_minimum_size.x = 124
		label.text = {"model": "Model", "effort": "Reasoning", "fast": "Fast mode"}[key]
		label.add_theme_color_override("font_color", Color(INK))
		line.add_child(label)
		var menu = OptionButton.new()
		menu.fit_to_longest_item = false
		menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.chrome_button(menu)
		paper_button(menu)
		line.add_child(menu)
		fields[key] = menu
		menu.item_selected.connect(changed.bind(key))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(370, 43)
	note.add_theme_font_size_override("font_size", 14)
	note.add_theme_color_override("font_color", Color("71553b"))
	col.add_child(note)
	var actions = HBoxContainer.new()
	col.add_child(actions)
	apply_default = d.button(actions, "Apply & set default", apply.bind(true))
	apply_pr = d.button(actions, "Apply to this PR", apply.bind(false))
	for b in [apply_default, apply_pr]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 41
	resized.connect(layout)
	gui_input.connect(
		func(e):
			if (
				e is InputEventMouseButton
				and e.pressed
				and not Rect2(Vector2.ZERO, board.size).has_point(board.get_local_mouse_position())
			):
				hide()
	)
	discover()


func layout():
	if not visible:
		return
	col.size = Vector2(380, col.get_combined_minimum_size().y)
	board.size = col.size + Vector2(70, 80)
	var space = size.x - (panel.size.x + 25 if panel.visible else 0.)
	var factor = clampf(minf((space - 28.) / board.size.x, (size.y - 135.) / board.size.y), .79, 1.)
	board.scale = Vector2.ONE * factor
	board.position = Vector2(
		maxf(15, minf(size.x * .59 - board.size.x * .5, space - board.size.x * factor - 12)),
		size.y - board.size.y * factor - 74
	)
	board.queue_redraw()


func draw_board():
	var w = board.size.x
	var h = board.size.y
	var back = desk.style("b68a55", 10)
	back.shadow_color = Color("00000065")
	back.shadow_size = 15
	back.shadow_offset = Vector2(3, 8)
	board.draw_style_box(back, Rect2(0, 0, w, h))
	for i in [2, 1, 0]:
		board.draw_rect(
			Rect2(15 + i * 3, 14 + i * 4, w - 35, h - 36), Color(["fff5db", "e7d8b7", "ceba95"][i])
		)
	for y in range(71, int(h - 23), 30):
		board.draw_line(Vector2(17, y), Vector2(w - 21, y), Color("ae945125"))
	var x = w * .5 - 64
	board.draw_style_box(desk.style("33261b66", 5), Rect2(x + 2, -5, 128, 35))
	var metal = Gradient.new()
	metal.offsets = PackedFloat32Array([0., .16, .52, .76, .9, 1.])
	metal.colors = PackedColorArray(
		[Color("666354"), Color("eae8d9"), Color("a4a294"), Color("7e7b6e"), Color("e0dece"), Color("655f52")]
	)
	for i in 34:
		var inset = maxi(0, 3 - mini(i, 33 - i))
		board.draw_rect(Rect2(x + inset, i - 10, 128 - 2 * inset, 1.25), metal.sample(i / 33.))


func _input(e):
	if visible and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()


func discover():
	if not pending.is_empty() or panel.job != null:
		return
	var dir = ProjectSettings.globalize_path("user://agents/discovery")
	DirAccess.make_dir_recursive_absolute(dir)
	for name_ in providers:
		var path = dir.path_join(
			name_ + "-" + str(OS.get_process_id()) + "-" + str(Time.get_ticks_usec()) + ".json"
		)
		var pid = OS.create_process("pythonw.exe", [desk.root.path_join("acp_client.py"), name_, path], false)
		pending[name_] = {"pid": pid, "path": path}
		catalogs[name_] = {"status": "Checking"}
	redraw()


func _process(delta):
	if pending.is_empty():
		return
	clock += delta
	if clock < .2:
		return
	clock = 0.
	for name_ in pending.keys():
		var task = pending[name_]
		if not FileAccess.file_exists(task.path) and task.pid > 0 and OS.is_process_running(task.pid):
			continue
		var result = desk.catalog.read_json(task.path)
		catalogs[name_] = result if result.has("status") else {"status": "Unavailable"}
		DirAccess.remove_absolute(task.path)
		pending.erase(name_)
		redraw()
		if panel.visible and panel.job == null:
			panel.refresh()


func set_scope(url):
	var key = "" if url == "" else (desk.login_seen.to_lower() + "|" + url.to_lower()).sha256_text()
	if key != scope:
		hide()
	scope = key
	var fallback = ["Codex", "Claude"][clampi(panel.prefs.get_value("agent", "index", 0), 0, 1)]
	panel.provider = panel.prefs.get_value(scope, "provider", fallback) if scope != "" else fallback
	if scope != "" and not panel.prefs.has_section(scope):
		panel.prefs.set_value(scope, "provider", panel.provider)
		for agent in providers:
			panel.prefs.set_value(scope, agent, defaults(agent))
		panel.prefs.save("user://agents.cfg")
	redraw()


func defaults(agent):
	var values = {}
	for key in fields:
		if panel.prefs.has_section_key(agent, key):
			values[key] = panel.prefs.get_value(agent, key)
	return values


func stored(agent):
	return panel.prefs.get_value(scope, agent, {}) if scope != "" else defaults(agent)


func choose(agent):
	selected_agent = agent
	redraw()


func changed(idx, key):
	draft[selected_agent][key] = fields[key].get_item_metadata(idx)
	redraw()


func resolved(agent, values):
	var result = {}
	for key in catalogs.get(agent, {}).get("menus", {}):
		var spec = catalogs[agent].menus[key]
		var value = values.get(key, spec.current)
		result[key] = value if spec.values.has(value) else spec.current
	return result


func settings():
	return resolved(panel.provider, stored(panel.provider))


func ready_to_send():
	return settings().has("model")


func show_options():
	if panel.job != null:
		return
	selected_agent = panel.provider
	for agent in providers:
		draft[agent] = stored(agent).duplicate()
	show()
	redraw()


func apply(make_default):
	var values = resolved(selected_agent, draft[selected_agent])
	if not values.has("model") or panel.job != null:
		return
	if scope != "":
		panel.prefs.set_value(scope, "provider", selected_agent)
		panel.prefs.set_value(scope, selected_agent, values)
	if make_default:
		panel.prefs.set_value("agent", "index", 0 if selected_agent == "Codex" else 1)
		for key in values:
			panel.prefs.set_value(selected_agent, key, values[key])
	panel.prefs.save("user://agents.cfg")
	panel.provider = selected_agent
	hide()
	redraw()
	if panel.visible:
		panel.check_login()
		panel.refresh()


func redraw():
	var hint = ""
	for item in providers:
		var state = catalogs[item].status
		providers[item].text = ("●   " + item) if state == "Ready" else item + " · " + state
		paper_button(providers[item], item == selected_agent)
		if badges.has(item):
			badges[item].text = "●  " + item
			badges[item].modulate = Color({"Ready": "94d9b8", "Checking": "c2cacc"}.get(state, "f1b58b"))
			badges[item].tooltip_text = item + " · " + state
		hint += item + "  " + state + "\n"
	if summary:
		var labels = []
		var active = settings()
		var catalog = catalogs[panel.provider]
		for key in fields:
			if active.has(key):
				var spec = catalog.menus[key]
				labels.append(("Fast " if key == "fast" else "") + spec.values.get(active[key], active[key]))
		var detail = "   ·   ".join(labels) if not labels.is_empty() else catalog.status
		summary.text = "ACP    " + panel.provider + "   ·   " + detail + "   ▾"
		summary.tooltip_text = hint + "Choose provider and chat settings"
	if not visible:
		return
	var chosen = resolved(selected_agent, draft[selected_agent])
	var state = catalogs[selected_agent].status
	for key in fields:
		var menu = fields[key]
		menu.clear()
		menu.get_parent().visible = chosen.has(key)
		if not chosen.has(key):
			continue
		var spec = catalogs[selected_agent].menus[key]
		for value in spec.values:
			menu.add_item(spec.values[value])
			menu.set_item_metadata(menu.item_count - 1, value)
			if value == chosen[key]:
				menu.select(menu.item_count - 1)
	title.text = "Chat settings" if scope == "" else "Settings  /  #" + panel.url.get_file()
	apply_pr.visible = scope != ""
	apply_default.text = "Set as default" if scope == "" else "Apply & set default"
	paper_button(apply_default, scope == "")
	paper_button(apply_pr, true)
	apply_default.disabled = not chosen.has("model")
	apply_pr.disabled = apply_default.disabled
	note.text = "New defaults apply to future PRs. Existing folders keep their settings."
	if state != "Ready":
		note.text = (
			"Checking available options…"
			if state == "Checking"
			else "Check your " + selected_agent + " installation and sign-in, then refresh."
		)
	layout()
	layout.call_deferred()


func footer(bottom):
	var row = HBoxContainer.new()
	bottom.add_child(row)
	for item in providers:
		badges[item] = desk.button(row, item, show_options)
	var resize = func(): row.visible = desk.get_viewport().get_visible_rect().size.x >= 990
	desk.get_viewport().size_changed.connect(resize)
	summary = desk.button(bottom, "ACP", show_options)
	summary.visibility_changed.connect(resize)
	resize.call()
	summary.clip_text = true
	summary.custom_minimum_size.x = 370
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	redraw()
