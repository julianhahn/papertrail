extends Control
## Prints one visible diff page or board into its own one-shot viewport.
## All strings use draw_string. Repository text never becomes GUI markup.

const PAPER = Color("fff9ed")
const INK = Color("182c34")
const QUIET = Color("546765")
const ACCENTS = ["186b58", "235b7e", "78456b", "965020", "465a93"]
const STOCK = ["bad0be", "bacedb", "d5c2d0", "e5c592", "c6cbe2"]
const PALETTE = {
	"add": ["d8f3df", "155734"],
	"remove": ["ffdfd6", "952d24"],
	"hunk": ["e3ebf2", "315878"],
	"info": ["ede9dc", "65522e"],
	"warning": ["ffe0ad", "863d0d"],
	"context": ["fff9ed", "182c34"]
}
var data: Dictionary
var mono = SystemFont.new()
var hand = SystemFont.new()


func _ready():
	mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Courier New"])
	hand.font_names = PackedStringArray(["Segoe Print", "Comic Sans MS"])
	hand.font_weight = 700


func text(at, value, font, px, color, width):
	var span = font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if span > width:
		px = maxi(12, floori(px * width / span))
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)


func _draw():
	if data.has("batch"):
		var atlas = data
		for i in atlas.batch.size():
			data = atlas.batch[i]
			draw_set_transform(
				Vector2((i % atlas.columns) * 320, floorf(float(i) / atlas.columns) * 176),
				0,
				Vector2(320. / 1920., 176. / data.pixels)
			)
			print_diff()
		data = atlas
		draw_set_transform(Vector2.ZERO, 0)
	elif data.has("rows"):
		print_diff()
	else:
		print_board()


func print_board():
	var group = int(data.group)
	draw_rect(Rect2(Vector2.ZERO, size), Color(STOCK[group % STOCK.size()]))
	draw_rect(Rect2(10, 10, size.x - 20, size.y - 20), Color("977f58"), false, 2)
	draw_line(Vector2(24, 16), Vector2(24, size.y - 16), Color("977f58"), 2)
	draw_rect(Rect2(50, 22, 1010, 91), Color("fff3d4"))
	text(Vector2(79, 89), data.title, hand, 55, INK, 955)
	text(Vector2(1110, 81), data.host, ThemeDB.fallback_font, 34, INK, 1060)
	var count = "1 file" if data.files == 1 else "%d files" % data.files
	text(Vector2(2220, 81), "%s   •   Sheet %d / %d" % [count, data.part, data.parts], mono, 36, INK, 488)


static func tile_height(tile):
	return (153 if tile.part == 1 else 0) + 36 * tile.rows.size() + (77 if tile.part == tile.parts else 0)


func print_diff():
	var accent = Color(ACCENTS[int(data.environment.get_slice("-", 1)) % ACCENTS.size()])
	draw_rect(Rect2(0, 0, 1920, data.pixels), PAPER)
	if data.part == 1:
		draw_rect(Rect2(0, 0, 1920, 13), accent)
		text(Vector2(36, 67), "%03d   %s" % [data.ordinal, data.title], mono, 39, accent, 1390)
		text(
			Vector2(1450, 66),
			"%s    +%d   −%d" % [data.status, data.additions, data.deletions],
			mono,
			31,
			INK,
			430
		)
		text(Vector2(36, 114), data.path, mono, 28, QUIET, 1848)
		draw_line(Vector2(35, 137), Vector2(1885, 137), accent, 2)
	var y = 153 if data.part == 1 else 0
	for line in data.rows:
		var colors = PALETTE[line[2]]
		draw_rect(Rect2(24, y, 1872, 36), Color(colors[0]))
		var numbers = "%5s  %5s" % [line[0], line[1]]
		draw_string(mono, Vector2(34, y + 26), numbers, HORIZONTAL_ALIGNMENT_LEFT, 199, 24, QUIET)
		text(Vector2(237, y + 27), line[3], mono, 29, Color(colors[1]), 1642)
		y += 36
	if data.part != data.parts:
		return
	draw_line(Vector2(35, y + 15), Vector2(1885, y + 15), Color("dacfb4"), 2)
	var consumers = data.get("consumers", [])
	var detail = data.context
	if not consumers.is_empty():
		detail += "    ·    Package used by " + ", ".join(consumers.slice(0, 3))
		if consumers.size() > 3:
			detail += " +%d more" % (consumers.size() - 3)
	text(Vector2(36, y + 55), detail, mono, 27, QUIET, 1848)
