extends Node

enum State { OVERVIEW, READING, FILING, SEARCHING, DEALING, FINISHING, FAILED, MAP }
var state = State.OVERVIEW
var goal = State.OVERVIEW
var desk
var motion
var folder
var leaves = []
var elapsed = 0.0
var preview = {}
var project = ""
var dealt = 0
var delay = 0.0
var stage
var retry_button
var arrived = false


func install(parent, bar):
	desk = parent
	retry_button = desk.button(bar, "Retry diff", retry)
	retry_button.hide()
	desk.reviews.ready_for_desk.connect(project_ready)
	desk.reviews.problem.connect(failed)


func active():
	return goal == State.MAP and state != State.MAP


func reset(next):
	retry_button.hide()
	arrived = false
	desk.reviews.detach()
	desk.info.tooltip_text = ""
	if motion:
		motion.kill()
	if is_instance_valid(stage):
		stage.queue_free()
	stage = null
	state = next
	goal = next
	leaves.clear()
	folder = null
	reset_deal()


func reset_deal():
	elapsed = 0.0
	preview = {}
	project = ""
	dealt = 0
	delay = 0.0


func begin():
	desk.stop_camera()
	if state != State.READING:
		return
	goal = State.MAP
	state = State.FILING
	var reader = desk.reader
	reader.controls.hide()
	reader.feed.dismiss()
	folder = reader.card
	var others = []
	for pile in desk.piles:
		desk.settle_pile(pile)
		pile.count.hide()
		for card in pile.cards:
			if card != folder:
				card.reparent(desk.archive)
				others.append(card)
		pile.node.hide()
	folder.reparent(desk.content)
	desk.piles.clear()
	desk.archive.show()
	desk.motion.move_files(desk.piles, {}, others)
	# Uncover the working sheets under the turned review page.
	reader.sheet.hide()
	for i in 4:
		var leaf = reader.sheet.duplicate()
		leaf.material_override = reader.sheet.material_override.duplicate()
		leaf.material_override.set_shader_parameter("working", true)
		folder.add_child(leaf)
		leaf.position = Vector3(.013, .031 + .005 * (3 - i), -.006 + .009 * i)
		leaf.material_override.set_shader_parameter("flip", 0.)
		leaf.material_override.set_shader_parameter("lift", .22 + .24 * i)
		leaf.show()
		leaves.append(leaf)
	stage = Node3D.new()
	desk.content.add_child(stage)
	motion = desk.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(desk, "aim", Vector3(1.7, 0, .39), .86)
	motion.tween_property(desk, "dist", maxf(12., 22. / desk.aspect() + 1.65), .86)
	motion.tween_property(desk, "offset", 0., .86)
	motion.tween_property(desk, "angle", .34, .86)
	# Keep the open folder above the stack as the other files travel to the drawer.
	var target = Transform3D(Basis(Vector3.UP, .055).scaled(Vector3.ONE * 1.42), Vector3(-4.28, .23, -2.54))
	motion.tween_method(glide.bind(folder.global_transform, target), 0., 1., 1.30).set_delay(.30)
	motion.chain().tween_callback(folder_landed)
	desk.info.text = "  Clearing the desk…"
	var url = reader.row.url
	desk.reviews.load_diff(url)


func glide(t, start, target):
	var pose = start.interpolate_with(target, t)
	pose.origin.y += sin(t * PI) * .74
	folder.global_transform = pose


func folder_landed():
	desk.motion.when_filed(ready_to_deal)


func ready_to_deal():
	if not active():
		return
	motion = desk.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_property(desk, "aim", Vector3(0, 0, .39), .93)
	motion.tween_property(desk, "dist", desk.fit_distance(), .93)
	motion.tween_property(desk, "angle", .56, .93)
	motion.chain().tween_callback(desk.archive.hide)
	arrived = true
	if state == State.FAILED:
		retry_button.show()
		desk.info.text = "  " + desk.reviews.status
		return
	state = State.SEARCHING
	elapsed = 0.
	delay = 1.15
	desk.info.text = "  Looking through the folder…"


func project_ready(id):
	if not active():
		return
	var root = desk.root.path_join("projects/" + id)
	var data = desk.catalog.scene(desk.root, id)
	if not data.has("version"):
		failed("Missing review files. Close and reopen the folder.")
		return
	var base = root.path_join(data.version)
	var navigation = desk.catalog.read_json(base.path_join("navigation.json"))
	var table = preload("res://diff_table.gd").new()
	if not table.load_pages(desk.catalog, base, navigation):
		failed("This review is incomplete. Close and reopen the folder.")
		return
	project = id
	if not id in desk.projects:
		desk.projects.append(id)
	desk.mapping[desk.reader.row.url] = id
	preview = {"pages": table.pages.slice(0, 4), "total": table.pages.size(), "table": table}
	preview.version = data.version
	stage.set_meta("table", table)


func failed(message):
	if not active():
		return
	state = State.FAILED
	retry_button.visible = arrived
	desk.reviews.status = message
	desk.info.text = "  " + message
	desk.info.tooltip_text = message


func retry():
	if state != State.FAILED or not arrived:
		return
	retry_button.hide()
	for child in stage.get_children():
		child.queue_free()
	reset_deal()
	state = State.SEARCHING
	desk.reviews.load_diff(desk.reader.row.url)


func shuffle():
	for i in leaves.size():
		var leaf = leaves[i]
		var t = fposmod(maxf(0., elapsed - i * .18), 2.4)
		var turn = smoothstep(0., .70, t) - smoothstep(1.15, 1.91, t)
		leaf.material_override.set_shader_parameter("flip", turn)


func _process(delta):
	if state not in [State.SEARCHING, State.DEALING]:
		return
	elapsed += delta
	shuffle()
	delay -= delta
	if preview.is_empty():
		desk.info.text = "  " + desk.reviews.status
		return
	if delay > 0:
		return
	if dealt < preview.pages.size():
		var table = preview.table
		if state == State.SEARCHING:
			state = State.DEALING
			table.mount(stage, desk.renderer)
			for card in table.nodes:
				card.hide()
			var factor = table.scale_factor
			motion = desk.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(
				Tween.EASE_IN_OUT
			)
			motion.tween_property(desk.environment, "scale", Vector3(factor, 1, factor), .7)
			motion.tween_property(desk, "dist", desk.fit_distance() * factor, .7)
			motion.tween_property(desk, "aim", Vector3.ZERO, .7)
			motion.tween_property(desk, "angle", 0., .7)
			motion.tween_property(folder, "position", folder.position * Vector3(factor, 1, factor), .7)
			motion.tween_property(folder, "scale", folder.scale * factor, .7)
			delay = .72
			return
		var page = preview.pages[dealt]
		var node = table.nodes[dealt]
		node.show()
		var dest = node.position
		var start = folder.to_global(Vector3(0, .25, 0))
		node.position = start
		node.scale = Vector3.ONE * minf(.58, 1. / maxf(page.w, page.h))
		node.rotation.y = -.12
		var tw = node.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_method(fly.bind(node, start, dest), 0., 1., .68)
		tw.tween_property(node, "scale", Vector3.ONE, .68)
		tw.tween_property(node, "rotation:y", 0., .68)
		dealt += 1
		desk.info.text = "  %d / %d    %s" % [dealt, preview.get("total", preview.pages.size()), page.title]
		delay = .74
	elif project != "":
		state = State.FINISHING
		motion = desk.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		motion.tween_property(folder, "position", Vector3(-11, 1, -5) * preview.table.scale_factor, .55)
		motion.tween_callback(finish)


func fly(t, node, start, dest):
	node.position = start.lerp(dest, t) + Vector3(0, sin(t * PI) * .88, 0)


func finish():
	var id = project
	motion = null
	var prepared = stage
	prepared.set_meta("version", preview.version)
	stage = null
	desk.enter_folder(id, prepared)
