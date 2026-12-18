extends Node
## Owns closed folder geometry, stamps and avatar textures. One cache per desk.

var desk
var cover_cache = {}

var kraft = [
	preload("res://kraft0.jpg"),
	preload("res://kraft1.jpg"),
	preload("res://kraft2.jpg"),
	preload("res://kraft3.jpg")
]
const Clip = preload("res://github_clip.gd")
var stamp_cache = {}


func stamp_texture(word):
	if stamp_cache.has(word):
		return stamp_cache[word]
	var surface = SubViewport.new()
	surface.size = Vector2i(640, 190)
	surface.transparent_bg = true
	surface.disable_3d = true
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(surface)
	var print_layer = Control.new()
	surface.add_child(print_layer)
	var typeface = SystemFont.new()
	typeface.font_names = ["Bahnschrift", "Arial"]
	typeface.font_weight = 900
	print_layer.draw.connect(
		func():
			print_layer.draw_rect(Rect2(12, 12, 616, 166), Color.WHITE, false, 9, true)
			print_layer.draw_rect(Rect2(24, 24, 592, 142), Color.WHITE, false, 3, true)
			var size = 106
			while typeface.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 551:
				size -= 2
			var baseline = 95 + (typeface.get_ascent(size) - typeface.get_descent(size)) * .5
			print_layer.draw_string(
				typeface, Vector2(30, baseline), word, HORIZONTAL_ALIGNMENT_CENTER, 580, size
			)
	)
	var ink = ShaderMaterial.new()
	var shader = Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D imprint : filter_linear;
uniform vec3 pigment : source_color;
float grit(vec2 p) {
 return fract(sin(dot(p, vec2(41.37, 83.19))) * 13817.13);
}
void fragment(){
 vec2 xy=UV*vec2(640.,190.);
 float wear=grit(floor(xy/3.));
 float pressure=grit(floor(xy/13.));
 float alpha=texture(imprint, UV+vec2(wear-.5,pressure-.5)*.003).a;
 ALBEDO=pigment;
 ALPHA=alpha*(.78+.22*pressure)*(wear<.12 ? .22 : 1.);
}"""
	ink.shader = shader
	ink.set_shader_parameter("imprint", surface.get_texture())
	stamp_cache[word] = ink
	return ink


func stamp(obj, ci, seed_id):
	var word = {"116447": "CI PASSED", "ba352d": "CI FAILED", "96520d": "PENDING", "626971": "NO CI"}[ci[1]]
	var mat = stamp_texture(word)
	mat.set_shader_parameter(
		"pigment",
		Color({"116447": "005637", "ba352d": "991b14", "96520d": "814009", "626971": "414340"}[ci[1]])
	)
	var face = PlaneMesh.new()
	face.size = Vector2(.382, .128)
	var print_node = desk.instance(face, mat, Vector3(.072, .042, -.518))
	print_node.reparent(obj, false)
	print_node.rotation.y = .065 + .009 * (seed_id % 8)


func archive_tab(obj, r):
	var strip = Node3D.new()
	obj.add_child(strip)
	strip.position = Vector3(-.21, .021, -.731)
	strip.rotation.y = .017 - .006 * (int(r.number) % 7)
	desk.part(strip, Vector3(.004, 0, .005), Vector3(.506, .003, .132), desk.solid("9a8159"))
	desk.part(strip, Vector3(0, .003, 0), Vector3(.502, .003, .131), desk.solid("f7ebc8"))
	desk.part(strip, Vector3(.216, .006, -.003), Vector3(.027, .001, .12), desk.solid("e7cc90")).rotation.y = -.09
	desk.caption(strip, "#" + str(int(r.number)), .037, 0, 78, "23303a", 364, 1, true)
	strip.get_child(-1).position.y = .008
	if r.author != null:
		portrait(strip, r.author.avatarUrl)


var portraits = {}


func portrait(obj, url):
	if not url.begins_with("https://avatars.githubusercontent.com/"):
		return
	if not portraits.has(url):
		var blank = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		blank.fill(Color.TRANSPARENT)
		var tex = ImageTexture.create_from_image(blank)
		portraits[url] = tex
		var request = HTTPRequest.new()
		request.timeout = 10
		request.max_redirects = 0
		request.body_size_limit = 2000000
		add_child(request)
		request.request_completed.connect(
			func(result, code, _headers, data):
				request.queue_free()
				if result != HTTPRequest.RESULT_SUCCESS or code != 200:
					return
				var img = Image.new()
				if data.size() > 2 and data[0] == 255:
					img.load_jpg_from_buffer(data)
				else:
					img.load_png_from_buffer(data)
				if not img.is_empty():
					img.convert(Image.FORMAT_RGBA8)
					img.resize(96, 96, Image.INTERPOLATE_LANCZOS)
					for y in 96:
						for x in 96:
							var dist_px = Vector2(x - 47.5, y - 47.5).length()
							if dist_px > 47:
								img.set_pixel(x, y, Color.TRANSPARENT)
							elif dist_px > 41:
								img.set_pixel(x, y, Color("fff8e4"))
							else:
								var dye = img.get_pixel(x, y)
								img.set_pixel(x, y, dye.lerp(Color("dec593"), .16))
					img.generate_mipmaps()
					tex.set_image(img)
		)
		if request.request(url) != OK:
			request.queue_free()
	var m = desk.solid("ffffff")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = portraits[url]
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var face = PlaneMesh.new()
	face.size = Vector2(.112, .112)
	var pic = desk.instance(face, m, Vector3(-.18, .011, 0))
	pic.reparent(obj, false)
	pic.rotation.y = .11


func health(r):
	var ci = null
	if r.has("commits") and not r.commits.nodes.is_empty():
		ci = r.commits.nodes[0].commit.statusCheckRollup
	var errors = []
	if ci == null:
		return ["NO CI", "626971", "No checks reported"]
	for check_run in ci.contexts.nodes:
		if check_run == null:
			continue
		if (
			check_run.get("conclusion", check_run.get("state", ""))
			in ["FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "ACTION_REQUIRED", "STARTUP_FAILURE", "STALE"]
		):
			errors.append(check_run.get("name", check_run.get("context", "Check")))
	var more = "  ·  More on GitHub" if ci.contexts.pageInfo.hasNextPage else ""
	if not errors.is_empty():
		return [
			errors[0] + (" +" + str(errors.size() - 1) if errors.size() > 1 else ""),
			"ba352d",
			"Failed: " + ", ".join(errors) + more
		]
	if ci.state in ["ERROR", "FAILURE"]:
		return ["CI FAILED", "ba352d", "See GitHub checks" + more]
	if ci.state == "SUCCESS":
		return ["CI PASSED", "116447", "Checks passed"]
	return ["PENDING", "96520d", "Checks pending" + more]


func folder_card(pile, r):
	var obj = Node3D.new()
	obj.set_meta("url", r.url)
	pile.node.add_child(obj)
	var color_index = int(r.url.hash() % 4)
	var stock = desk.solid(["cda471", "a8b699", "dcbb86", "bd9871"][color_index])
	desk.part(obj, Vector3(0, 0, 0), Vector3(1, .009, 1.31), stock)
	desk.part(obj, Vector3(-.21, .01, -.71), Vector3(.55, .015, .21), stock)
	for j in 3:
		var leaf = desk.part(
			obj,
			Vector3(.026, .00565 + j * .00185, -.013),
			Vector3(.971, .00165, 1.27),
			desk.solid(["d6c6a9", "f7f1dc", "e5d8bd"][j])
		)
		leaf.rotation.y = .009 * (j - 1)
	var first_front = obj.get_child_count()
	desk.part(obj, Vector3(0, .032, 0), Vector3(1, .008, 1.284), stock)
	var mesh = PlaneMesh.new()
	mesh.size = Vector2(1, 1.284)
	var m = desk.solid("ffffff")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if not r.has("number"):
		var dir = desk.root.path_join("projects/" + desk.mapping[r.url])
		var d = desk.catalog.scene(desk.root, desk.mapping[r.url])
		var path = dir.path_join(d.version + "/cover.jpg")
		if not cover_cache.has(path):
			var img = Image.load_from_file(path)
			img.generate_mipmaps()
			cover_cache[path] = ImageTexture.create_from_image(img)
		m.albedo_texture = cover_cache[path]
	else:
		var texkey = "kraft" + str(color_index)
		if not cover_cache.has(texkey):
			var image = kraft[color_index].get_image()
			if image.is_compressed():
				image.decompress()
			image.generate_mipmaps()
			cover_cache[texkey] = ImageTexture.create_from_image(image)
		m.albedo_texture = cover_cache[texkey]
		var ci = health(r)
		var who = r.author.login if r.author != null else "deleted"
		var tag = "REVIEW" if r.get("requested", false) else ("DRAFT" if r.isDraft else "OPEN")
		stamp(obj, ci, int(r.number))
		archive_tab(obj, r)
		obj.get_child(-1).name = "FileTab"
		desk.caption(obj, tag, -.302, -.518, 59, "332719", 367, 1, true)
		if ci[1] == "ba352d":
			desk.caption(
				obj,
				ci[0] if ci[0] != "CI FAILED" else "See GitHub checks",
				.02,
				-.37,
				53,
				"791e15",
				940,
				1,
				true
			)
		else:
			desk.caption(obj, r.repository.nameWithOwner, .02, -.373, 55, "382c1b", 960)
		desk.caption(obj, r.title, .017, -.052, 75, "192329", 878, 4, true)
		desk.caption(obj, "@" + who, 0, .274, 64, "192b30", 919)
		desk.caption(obj, "Created " + r.createdAt.left(10), -.118, .356, 50, "332719", 694)
		desk.caption(obj, "Updated " + r.updatedAt.left(10), -.118, .428, 50, "332719", 694)
		if desk.mapping.has(r.url):
			desk.caption(obj, "ON DESK", -.24, .536, 49, "164332", 434)
	var github_url = r.get("pull_url", r.url)
	if github_url.begins_with("https://github.com/"):
		obj.set_meta("github_url", github_url)
		Clip.attach(obj)
	var cover = desk.instance(mesh, m, Vector3(0, .037, 0))
	cover.reparent(obj, false)
	if r.has("number"):
		var front = obj.get_children().slice(first_front)
		var spine = Node3D.new()
		spine.name = "Spine"
		obj.add_child(spine)
		spine.position = Vector3(-.5, .032, 0)
		for piece in front:
			if piece.name != "FileTab":
				piece.reparent(spine, true)
	return obj
