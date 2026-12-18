extends Node3D
## Progress belongs to one local user and one immutable PR comparison.
signal changed
signal departing(slot)
const DURATION = .72
var table
var order = []
var store_path = ""
var stock
var stack
var count_label
var flying = -1


func setup(layout, key):
	table = layout
	stock = preload("res://desk_stationery.gd").new()
	position = table.tray
	stock.slab(self, 3., 2.55, .05, .014, .06, Color("14100c88"))
	stock.slab(self, 3., 2.55, 0, .03, 0, Color("be9560"), true)
	stock.slab(self, 2.77, 1.66, 0, .043, .31, Color("80613e"), true)
	stock.slab(self, 2.64, .52, 0, .047, -.85, Color("fff0c9"))
	count_label = Label3D.new()
	count_label.font = stock.hand
	count_label.font_size = 68
	count_label.pixel_size = .0033
	count_label.outline_size = 0
	count_label.rotation.x = -PI / 2
	count_label.position = Vector3(0, .06, -.85)
	count_label.modulate = Color("20533e")
	add_child(count_label)
	if key != "":
		store_path = "user://review-" + key.sha256_text() + ".json"
		if FileAccess.file_exists(store_path):
			var saved = JSON.parse_string(FileAccess.get_file_as_string(store_path))
			if saved is Array:
				for path in saved:
					if table.by_path.has(path):
						var i = table.by_path[path]
						if i not in order:
							order.append(i)
							table.nodes[i].hide()
	redraw()


func redraw():
	if stack:
		stack.queue_free()
	stack = Node3D.new()
	add_child(stack)
	count_label.text = "Reviewed  %d / %d" % [order.size(), table.pages.size()]
	var settled = order.size() - int(flying in order)
	for i in range(maxi(0, settled - 12), settled):
		var y = .065 + .018 * (i - maxi(0, settled - 12))
		var page = table.pages[order[i]]
		var h = minf(page.h, 1.4)
		var edge = stock.slab(stack, page.w, h, .035 * sin(i), y, .31 + .045 * cos(i), Color("ad976e"))
		edge.rotation.y = .035 * sin(i * 3.)
		var back = stock.slab(stack, page.w, h, edge.position.x, y + .006, edge.position.z, Color("fff9e9"))
		back.rotation.y = edge.rotation.y
	changed.emit()


func save():
	if store_path.is_empty():
		return
	var file = FileAccess.open(store_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(order.map(func(i): return table.pages[i].path)))
		file.close()
	else:
		push_warning("Could not save local review progress")


func contains_point(point):
	return point != null and abs(point.x - position.x) < 1.5 and abs(point.z - position.z) < 1.28


func change(i, restore = false):
	if flying >= 0 or i < 0 or i >= table.pages.size() or (i in order) != restore:
		return
	flying = i
	var page = table.pages[i]
	if restore:
		order.erase(i)
	else:
		order.append(i)
	save()
	redraw()
	table.nodes[i].hide()
	table.last_view = []
	var paper = Node3D.new()
	add_child(paper)
	var strips = []
	for j in table.tiles.size():
		var tile = table.tiles[j]
		if tile.file_index != i:
			continue
		var panel = Node3D.new()
		paper.add_child(panel)
		var face = table.previews[j].get_child(0).duplicate()
		face.position.y = .003
		panel.add_child(face)
		stock.slab(panel, page.w, tile.h, 0, 0, 0, Color("fff9e9"))
		strips.append(panel)
	var start = Vector3(page.x, .08, page.z - page.h * .5) - position
	var end = Vector3(0, .1 + min(12, order.size()) * .018, .31 - minf(page.h, 1.4) * .5)
	var pose = func(t):
		var lift = sin(t * PI)
		var fold = smoothstep(.22, .49, t)
		var travel = smoothstep(0., 1., t)
		var flip = PI * smoothstep(.5, .88, travel)
		var radius = strips[0].get_child(0).mesh.size.y * .5
		paper.rotation.x = flip
		paper.position = (
			start.lerp(end, travel)
			+ Vector3.UP * (lift * .10)
			+ Vector3.BACK * radius
			- paper.transform.basis.z * radius
		)
		paper.position.y += radius * sin(flip)
		var hinge = Vector3.ZERO
		for k in strips.size():
			var panel = strips[k]
			var half = panel.get_child(0).mesh.size.y * .5
			panel.rotation.x = -PI * fold if k % 2 else 0.
			panel.visible = k == 0 or fold < 1.
			var axis = panel.transform.basis.z * half
			panel.position = hinge + axis
			hinge += axis * 2 + Vector3.UP * .004 * fold
	pose.call(1. if restore else 0.)
	var tween = create_tween()
	tween.tween_method(pose, 1. if restore else 0., 0. if restore else 1., DURATION)
	tween.tween_callback(
		func():
			paper.queue_free()
			if restore:
				table.nodes[i].show()

			flying = -1
			table.last_view = []
			redraw()
	)
	if not restore:
		departing.emit(i)
