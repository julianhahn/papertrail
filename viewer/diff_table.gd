extends RefCounted
## A spread is a storage chunk. A table combines all chunks into component boards.
const Print = preload("res://diff_print.gd")
# Same physical baseline as boards.py. The original desk is 2 metres wide.
const POINTS = 14.0
const WIDTH = POINTS * 25.4 / 72.0 * 15.4 / 2000.0 * 1920.0 / 29.0
const HEIGHT = WIDTH * 1058.0 / 1920.0
const GAP = .084
const HEADER = .59
const PAD = .12
const ATLAS_COLUMNS = 8
const ATLAS_COUNT = 64
const DETAIL_LIMIT = 16

var pages = []
var boards = []
var offsets = []
var scale_factor = 1.0
var nodes = []
var details = {}
var layer
var renderer


func load_pages(catalog, base, index):
	if index.get("spreads", []).is_empty():
		return false
	for i in index.spreads.size():
		var chunk = catalog.read_json(base.path_join("spread-%d.json" % i))
		if chunk.get("pages", []).is_empty() or chunk.get("boards", []).is_empty():
			return false
		offsets.append(pages.size())
		if index.spreads[i].part == 1:
			var board = chunk.boards[0]
			board.first = pages.size()
			board.count = 0
			board.id = chunk.pages[0].environment
			board.entry = "1 file" if board.files == 1 else "%d files" % board.files
			boards.append(board)
		if boards.is_empty():
			return false
		for page in chunk.pages:
			page.spread = i
			page.board = boards.size() - 1
			page.w = WIDTH
			page.h = HEIGHT
			pages.append(page)
			boards.back().count += 1
	arrange()
	return true


func arrange():
	# Try row widths, then choose the smallest desk that contains all groups.
	var best = INF
	var best_cols = 1
	for cols in range(1, ceili(sqrt(pages.size()) * 2) + 3):
		var bounds = pack(cols, false)
		var cost = maxf(bounds.x / 11.6, bounds.y / 6.35)
		if cost < best:
			best = cost
			best_cols = cols
	var extent = pack(best_cols, true)
	scale_factor = maxf(1., best)
	for board in boards:
		board.x -= extent.x * .5
		board.z -= extent.y * .5
		for i in board.count:
			var page = pages[board.first + i]
			page.x = board.x - board.w * .5 + PAD + WIDTH * .5 + (i % board.cols) * (WIDTH + GAP)
			page.z = (
				board.z - board.h * .5 + HEADER + HEIGHT * .5 + floorf(float(i) / board.cols) * (HEIGHT + GAP)
			)


func pack(cols, apply):
	var x = 0.
	var y = 0.
	var row = 0.
	var width = 0.
	var left = cols
	for board in boards:
		var n = mini(cols, board.count)
		if n > left:
			x = 0.
			y += row + .16
			row = 0.
			left = cols
		var w = n * (WIDTH + GAP) - GAP + 2 * PAD
		var h = ceilf(float(board.count) / n) * (HEIGHT + GAP) - GAP + HEADER + PAD
		if apply:
			board.cols = n
			board.w = w
			board.h = h
			board.x = x + w * .5
			board.z = y + h * .5
		width = maxf(width, x + w)
		x += w + .16
		row = maxf(row, h)
		left -= n
	return Vector2(width, y + row)


func draw_board(board):
	var mesh = BoxMesh.new()
	mesh.size = Vector3(board.w, .034, board.h)
	var stock = StandardMaterial3D.new()
	stock.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stock.albedo_color = Color(Print.STOCK[int(board.group) % Print.STOCK.size()])
	var node = Node3D.new()
	layer.add_child(node)
	node.position = Vector3(board.x, 0, board.z)
	renderer.piece(node, mesh, stock, .023)
	var label = Label3D.new()
	label.text = board.title + "   /   " + str(int(board.files))
	label.font_size = 72
	label.outline_size = 0
	label.modulate = Color("152f33")
	label.pixel_size = minf(
		.0051,
		(
			(board.w - .3)
			/ maxf(1., ThemeDB.fallback_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x)
		)
	)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.rotation.x = -PI / 2
	label.position = Vector3(-board.w * .5 + PAD, .045, -board.h * .5 + HEADER * .5)
	node.add_child(label)


func mount(parent, printer):
	renderer = printer
	layer = Node3D.new()
	parent.add_child(layer)
	for board in boards:
		draw_board(board)
	# One small thumbnail per real card. Only close cards get a full-size viewport.
	for start in range(0, pages.size(), ATLAS_COUNT):
		var batch = pages.slice(start, start + ATLAS_COUNT)
		var columns = mini(batch.size(), ATLAS_COLUMNS)
		var rows = ceili(float(batch.size()) / columns)
		var atlas = renderer.surface(
			layer, {"batch": batch, "columns": columns}, "", Vector2i(columns * 320, rows * 176)
		)
		for j in batch.size():
			var page = batch[j]
			var mat = atlas.duplicate()
			mat.uv1_scale = Vector3(1. / columns, 1. / rows, 1.)
			mat.uv1_offset = Vector3(float(j % columns) / columns, floorf(float(j) / columns) / rows, 0.)
			var holder = Node3D.new()
			holder.position = Vector3(page.x, 0, page.z)
			layer.add_child(holder)
			var face = PlaneMesh.new()
			face.size = Vector2(WIDTH, HEIGHT)
			renderer.piece(holder, face, mat, .07)
			nodes.append(holder)
	return layer


var last_view = []


func update_detail(aim, dist, aspect):
	if not is_instance_valid(layer):
		return
	if last_view == [aim, dist, aspect]:
		return
	last_view = [aim, dist, aspect]
	var candidates = []
	if dist < 12.:
		for i in pages.size():
			var page = pages[i]
			var delta = Vector2(page.x - aim.x, page.z - aim.z)
			if abs(delta.x) < dist * .52 * aspect + WIDTH * .5 and abs(delta.y) < dist * .62 + HEIGHT * .5:
				candidates.append([delta.length_squared(), i])
		candidates.sort_custom(func(a, b): return a[0] < b[0])
	var wanted = {}
	for i in mini(DETAIL_LIMIT, candidates.size()):
		wanted[candidates[i][1]] = true
	for i in details.keys():
		if not wanted.has(i):
			details[i].queue_free()
			nodes[i].show()
			details.erase(i)
	for i in wanted:
		if details.has(i):
			continue
		details[i] = renderer.card(layer, pages[i], "")
		nodes[i].hide()
