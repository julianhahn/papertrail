extends RefCounted
## Physical layers under diff sheets. All measurements use desk units.
const Print = preload("res://diff_print.gd")
var grain = NoiseTexture2D.new()
var hand = SystemFont.new()


func _init():
	hand.font_names = PackedStringArray(["Segoe Print", "Comic Sans MS"])
	hand.font_weight = 700
	var noise = FastNoiseLite.new()
	noise.frequency = .39
	grain.noise = noise
	grain.seamless = true
	var ramp = Gradient.new()
	ramp.colors = PackedColorArray([Color("cec5b6"), Color.WHITE])
	grain.color_ramp = ramp


func slab(parent, width, depth, x, y, z, tint, textured = false):
	var mesh = BoxMesh.new()
	mesh.size = Vector3(width, .004, depth)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = tint
	if tint.a < 1:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if textured:
		mat.albedo_texture = grain
		mat.uv1_scale = Vector3(width / 3., depth / 3., 1.)
	var piece = MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = mat
	piece.position = Vector3(x, y, z)
	parent.add_child(piece)
	return piece


func board(parent, b, header, pad):
	var base = Node3D.new()
	parent.add_child(base)
	base.position = Vector3(b.x, 0, b.z)
	var color = Color(Print.STOCK[int(b.group) % Print.STOCK.size()])
	slab(base, b.w, b.h, .045, .009, .065, Color("090e10a0"))
	slab(base, b.w, b.h, .022, .018, .028, Color("916642"))
	slab(base, b.w, b.h, 0, .03, 0, color, true)
	var left = -b.w * .5
	var top = -b.h * .5
	for edge in [.043, .076]:
		slab(base, .009, b.h - .04, left + edge, .035, 0, color.darkened(.29))
	var title = b.title + "   /   " + str(int(b.files))
	var width = hand.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 80).x
	var px = minf(.0048, (b.w - 2 * pad - .26) / maxf(1., width))
	var w = width * px + .24
	var x = left + pad + w * .5
	var z = top + header * .5
	slab(base, w, .52, x + .018, .038, z + .022, Color("55341c66"))
	slab(base, w, .52, x, .045, z, Color("fff5d8"))
	var label = Label3D.new()
	label.text = title
	label.font = hand
	label.font_size = 80
	label.outline_size = 0
	label.modulate = Color("202e32")
	label.pixel_size = px
	label.rotation.x = -PI / 2
	label.position = Vector3(x, .052, z)
	base.add_child(label)
	for side in [-1, 1]:
		var tape = slab(base, .41, .13, x + side * (w * .5 - .07), .059, z - side * .217, Color("f8df98b5"))
		tape.rotation.y = .39


func sheet(parent, file):
	slab(parent, file.w + .022, file.h + .022, .033, .039, .045, Color("33211548"))
	slab(parent, file.w, file.h, .017, .047, .021, Color("704c3085"))
	slab(parent, file.w, file.h, 0, .057, 0, Color("e5d7ba"))
	# A bent staple through the empty header margin.
	var x = -file.w * .5 + .022
	var z = -file.h * .5 + .063
	slab(parent, .012, .082, x + .004, .075, z + .005, Color("644833"))
	slab(parent, .009, .078, x, .081, z, Color("a4adae"))
	slab(parent, .003, .069, x - .002, .086, z, Color("f5f6ef"))
