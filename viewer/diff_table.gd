extends RefCounted
## A spread is a storage chunk. A table combines all chunks into component boards.
const Print = preload("res://diff_print.gd")
# Same physical baseline as boards.py. The original desk is 2 metres wide.
const POINTS = 14.0
const WIDTH = POINTS * 25.4 / 72.0 * 15.4 / 2000.0 * 1920.0 / 29.0
const UNIT = WIDTH / 1920.0
const GAP = .125
const HEADER = .78
const PAD = .16
const ATLAS_COLUMNS = 8
const ATLAS_COUNT = 64
const DETAIL_LIMIT = 16

var tray
var pages = []
var boards = []
var tiles = []
var by_path = {}
var components = {}
var scale_factor = 1.0
var nodes = []
var previews = []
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

		if index.spreads[i].part == 1:
			var board = chunk.boards[0]
			board.first = pages.size()
			board.count = 0
			board.id = chunk.pages[0].environment
			board.entry = "1 file" if board.files == 1 else "%d files" % board.files
			components[i] = board
			boards.append(board)
		if boards.is_empty():
			return false
		for tile in chunk.pages:
			if tile.part == 1:
				var page = tile.duplicate()
				page.spread = i
				page.board = boards.size() - 1
				page.w = WIDTH
				page.h = 0.
				page.rows = []
				pages.append(page)
				boards.back().count += 1
			if pages.is_empty() or pages.back().path != tile.path:
				return false
			var file = pages.back()
			tile.pixels = Print.tile_height(tile)
			tile.h = tile.pixels * UNIT
			tile.w = WIDTH
			tile.top = file.h
			file.h += tile.h
			file.rows.append_array(tile.rows)
			tiles.append(tile)
	arrange()
	index_sheets()
	return true


func index_sheets():
	# Follow physical columns within each component. Saved progress uses paths.
	pages.sort_custom(
		func(a, b):
			if a.board != b.board:
				return a.board < b.board
			if a.x != b.x:
				return a.x < b.x
			return a.z < b.z
	)
	for i in pages.size():
		var page = pages[i]
		by_path[page.path] = i
		page.ordinal = i + 1
	for tile in tiles:
		tile.file_index = by_path[tile.path]
		tile.ordinal = tile.file_index + 1


## Cast across sheet rectangles in desk coordinates, ignoring the sheet under the camera.
## A narrow tolerance bridges the gutters between sheets of different heights.
func neighbor(origin: Vector2, direction: Vector2, reviewed: Array):
	var best = -1
	var distance = INF
	var normal = direction.orthogonal()
	for i in pages.size():
		if i in reviewed:
			continue
		var page = pages[i]
		var delta = Vector2(page.x, page.z) - origin
		var half = Vector2(page.w, page.h) * .5
		var forward = delta.dot(direction) - half.dot(direction.abs())
		if forward <= 0.:
			continue
		var gap = maxf(0., absf(delta.dot(normal)) - half.dot(normal.abs()))
		if gap > GAP * 2:
			continue
		var score = forward + gap * 2
		if score < distance:
			distance = score
			best = i
	return best


func arrange():
	var area = 0.
	for board in boards:
		board.sheets = pages.slice(board.first, board.first + board.count)
		board.sheets.sort_custom(func(a, b): return a.h > b.h)
		for p in board.sheets:
			area += (p.h + GAP) * (WIDTH + GAP)
	var best = INF
	var extent
	var winning = 0.
	# Try different column heights. A long file always stays intact.
	for i in range(1, 33):
		var target = sqrt(area) * i / 16.
		var bounds = pack(target, false)
		var cost = maxf(bounds.x / 11.6, bounds.y / 6.35) + .001 * (bounds.x + bounds.y)
		if cost < best:
			best = cost
			winning = target
	extent = pack(winning, true)
	extent.x += 3.35
	tray = Vector3(extent.x * .5 - 1.55, 0, -maxf(0., extent.y * .5 - 1.3))
	scale_factor = maxf(1., maxf(extent.x / 11.6, extent.y / 6.35))
	for board in boards:
		board.x -= extent.x * .5
		board.z -= extent.y * .5
		for p in board.sheets:
			p.x += board.x - board.w * .5
			p.z += board.z - board.h * .5


func pack(target, apply):
	var width = 0.
	var height = 0.
	var x = 0.
	var y = 0.
	var row = 0.
	for board in boards:
		var bottoms = []
		for p in board.sheets:
			var col = 0
			for i in bottoms.size():
				if bottoms[i] < bottoms[col]:
					col = i
			if bottoms.is_empty() or bottoms[col] + p.h > target:
				col = bottoms.size()
				bottoms.append(0.)
			if apply:
				p.x = PAD + WIDTH * .5 + col * (WIDTH + GAP)
				p.z = HEADER + bottoms[col] + p.h * .5
			bottoms[col] += p.h + GAP
		var w = bottoms.size() * (WIDTH + GAP) - GAP + 2 * PAD
		var h = bottoms.max() - GAP + HEADER + PAD
		if x > 0 and x + w > target * 2.6:
			x = 0.
			y += row + .16
			row = 0.
		if apply:
			board.cols = bottoms.size()
			board.w = w
			board.h = h
			board.x = x + w * .5
			board.z = y + h * .5
		width = maxf(width, x + w)
		height = maxf(height, y + h)
		x += w + .16
		row = maxf(row, h)
	return Vector2(width, height)


func mount(parent, printer):
	renderer = printer
	layer = Node3D.new()
	parent.add_child(layer)
	var stock = preload("res://desk_stationery.gd").new()
	for board in boards:
		stock.board(layer, board, HEADER, PAD)
	# A single sheet can exceed the GPU texture limit. Join the strips without margins.
	for file in pages:
		var sheet = Node3D.new()
		sheet.position = Vector3(file.x, 0, file.z)
		layer.add_child(sheet)
		stock.sheet(sheet, file)
		nodes.append(sheet)
	for start in range(0, tiles.size(), ATLAS_COUNT):
		var batch = tiles.slice(start, start + ATLAS_COUNT)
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
			var file = pages[page.file_index]
			holder.position.z = page.top + (page.h - file.h) * .5
			nodes[page.file_index].add_child(holder)
			page.x = file.x
			page.z = file.z + holder.position.z
			var face = PlaneMesh.new()
			face.size = Vector2(WIDTH, page.h)
			renderer.piece(holder, face, mat, .07)
			previews.append(holder)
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
		for i in tiles.size():
			var page = tiles[i]
			if not nodes[page.file_index].visible:
				continue
			var delta = Vector2(page.x - aim.x, page.z - aim.z)
			if abs(delta.x) < dist * .52 * aspect + WIDTH * .5 and abs(delta.y) < dist * .62 + page.h * .5:
				candidates.append([delta.length_squared(), i])
		candidates.sort_custom(func(a, b): return a[0] < b[0])
	var wanted = {}
	for i in mini(DETAIL_LIMIT, candidates.size()):
		wanted[candidates[i][1]] = true
	for i in details.keys():
		if not wanted.has(i):
			details[i].queue_free()
			previews[i].show()
			details.erase(i)
	for i in wanted:
		if details.has(i):
			continue
		details[i] = render_tile(tiles[i])
		previews[i].hide()


func render_tile(tile):
	var node = Node3D.new()
	layer.add_child(node)
	node.position = Vector3(tile.x, 0, tile.z)
	var material = renderer.surface(node, tile, "", Vector2i(1920, tile.pixels))
	var plane = PlaneMesh.new()
	plane.size = Vector2(WIDTH, tile.h)
	renderer.piece(node, plane, material, .07)
	return node
