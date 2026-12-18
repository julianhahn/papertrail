extends RefCounted
## Physical pins and strings only exist for explicitly linked excerpts on curated boards.

var desk
var legend_colors = {
	"call": "e6372c",
	"rpc": "1679ed",
	"subscription": "07955d",
	"event": "f58918",
	"storage": "9847d0",
	"shared": "78818c"
}
var thread_mat
var dashed = false


func draw(target, anchors, edges):
	desk = target
	pin_sites.clear()
	for edge in edges:
		var a = anchors[edge.source.excerpt + ":" + str(int(edge.source.line))]
		var b = anchors[edge.target.excerpt + ":" + str(int(edge.target.line))]
		var kind = edge.get("kind", "call")
		thread_mat = desk.solid(legend_colors[kind])
		dashed = kind == "shared"
		link(a, b, edge.get("label", ""))


func line(a, b, split = false):
	var l = a.distance_to(b)
	if l < .001:
		return
	if split and dashed:
		var n = maxi(1, ceili(l / .11))
		for j in n:
			line(a.lerp(b, float(j) / n), a.lerp(b, (j + .62) / n))
		return
	var o = desk.box((a + b) * .5, Vector3(.015, .014, l), thread_mat)
	o.look_at(b)


var pin_sites = {}


func pushpin(pt):
	if pin_sites.has(pt):
		return
	pin_sites[pt] = true
	var plastic = StandardMaterial3D.new()
	plastic.albedo_color = thread_mat.albedo_color.darkened(.22)
	plastic.roughness = .32
	plastic.metallic = .08
	var steel = StandardMaterial3D.new()
	steel.albedo_color = Color("a4b4bf")
	steel.metallic = .58
	steel.roughness = .21
	var shaft = CylinderMesh.new()
	shaft.top_radius = .0046
	shaft.bottom_radius = .003
	shaft.height = .054
	desk.instance(shaft, steel, pt + Vector3.DOWN * .013)
	var profile = [
		Vector2(.001, -.012),
		Vector2(.026, -.012),
		Vector2(.032, -.01),
		Vector2(.034, -.007),
		Vector2(.034, -.004),
		Vector2(.032, -.002),
		Vector2(.017, .002),
		Vector2(.014, .006),
		Vector2(.014, .026),
		Vector2(.016, .03),
		Vector2(.024, .033),
		Vector2(.027, .036),
		Vector2(.027, .043),
		Vector2(.025, .046),
		Vector2(.02, .048),
		Vector2(.001, .049)
	]
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in profile.size() - 1:
		for i in 48:
			for idx in [0, 1, 2, 2, 1, 3]:
				var k = j + (idx >> 1)
				var a = TAU * (i + (idx % 2)) / 48.0
				var delta = profile[mini(k + 1, profile.size() - 1)] - profile[maxi(k - 1, 0)]
				var radial = Vector3(cos(a), 0, sin(a))
				st.set_normal((radial * delta.y - Vector3.UP * delta.x).normalized())
				st.add_vertex(radial * profile[k].x + Vector3.UP * profile[k].y)
	desk.instance(st.commit(), plastic, pt)
	var shade = ShaderMaterial.new()
	var shader = Shader.new()
	shader.code = "shader_type spatial; render_mode unshaded, shadows_disabled; void fragment(){vec2 p=UV*2.0-1.0; ALBEDO=vec3(0.06,0.027,0.01); ALPHA=.36*(1.0-smoothstep(.15,1.,length(p)));}"
	shade.shader = shader
	var shadow = PlaneMesh.new()
	shadow.size = Vector2(.114, .09)
	desk.instance(shadow, shade, Vector3(pt.x + .011, .071, pt.z + .002))


func link(a, b, caption):
	var same = abs(a.x - b.x) < .01
	var side = (1 if a.x >= 0 else -1) if same else sign(b.x - a.x)
	var start = Vector3(a.x + side * (a.y - .056), .108, a.z)
	var end = Vector3(b.x + (side if same else -side) * (b.y - .056), .108, b.z)
	for pt in [start, end]:
		pushpin(pt)
	var first = start + Vector3.RIGHT * side * .118
	var last = end + Vector3.RIGHT * (side if same else -side) * .118
	line(start, first, true)
	var segment = last - first
	var mid = (first + last) * .5
	if not same and abs(a.x - b.x) > 4.4:
		var left = Vector3(first.x, .108, -3.73)
		var right = Vector3(last.x, .108, -3.73)
		line(first, left, true)
		line(left, right, true)
		line(right, last, true)
		segment = right - left
		mid = (left + right) * .5
	else:
		line(first, last, true)
	line(last, end, true)
	if not dashed:
		var dir = (end - last).normalized()
		for k in [-1, 1]:
			line(end - dir * .038, end - dir * .099 + Vector3.BACK * k * .036)
	if caption != "":
		if segment.x < 0 or (is_zero_approx(segment.x) and segment.z > 0):
			segment = -segment
		var yaw = atan2(-segment.z, segment.x)
		var tag = Label3D.new()
		tag.name = "ThreadLabel"
		tag.text = caption
		tag.font_size = 80
		tag.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		tag.outline_size = 0
		tag.modulate = Color("192936")
		tag.shaded = false
		var font = ThemeDB.fallback_font
		tag.font = font
		var units = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 80).x
		tag.pixel_size = min(.00089, max(.12, min(.61, segment.length() - .09)) / units)
		var width = units * tag.pixel_size + .076
		var height = tag.pixel_size * 123 + .018
		var slip = desk.box(mid + Vector3.UP * .016, Vector3(width, .009, height), desk.solid("ffefc3"))
		slip.rotation.y = yaw
		var stripe = desk.box(
			slip.position + slip.basis.z * (height * .5 - .005) + Vector3.UP * .005,
			Vector3(width, .002, .009),
			thread_mat
		)
		stripe.rotation.y = yaw
		tag.rotation = Vector3(-PI / 2, yaw, 0)
		tag.position = mid + Vector3.UP * .023
		desk.content.add_child(tag)
