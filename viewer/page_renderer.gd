extends RefCounted
## The two project formats share the same 3D geometry and material settings.
const Print = preload("res://diff_print.gd")


func surface(parent, data, path, dimensions):
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if path.is_empty():
		var viewport = SubViewport.new()
		viewport.size = dimensions
		viewport.disable_3d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		parent.add_child(viewport)
		var page = Print.new()
		page.data = data
		page.size = dimensions
		viewport.add_child(page)
		mat.albedo_texture = viewport.get_texture()
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	else:
		var img = Image.load_from_file(path)
		if img == null:
			return null
		img.generate_mipmaps()
		mat.albedo_texture = ImageTexture.create_from_image(img)
	return mat


func piece(parent, mesh, material, height):
	var item = MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = material
	item.position.y = height
	parent.add_child(item)


func mount(parent, data, path, board):
	var node = Node3D.new()
	parent.add_child(node)
	node.position = Vector3(data.x, 0, data.z)
	var material = surface(node, data, path, Vector2i(2784, 1740) if board else Vector2i(1920, 1058))
	if material == null:
		node.queue_free()
		return null
	var backing = BoxMesh.new()
	backing.size = Vector3(data.w, .034 if board else .026, data.h)
	var edge = StandardMaterial3D.new()
	edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge.albedo_color = Color("91643d" if board else "e5d8bd")
	piece(node, backing, edge, .023 if board else .056)
	var face = PlaneMesh.new()
	face.size = Vector2(data.w, data.h)
	piece(node, face, material, .042 if board else .07)
	return node


func boards(parent, plates, base):
	for plate in plates:
		var path = base.path_join(plate.texture) if plate.has("texture") else ""
		if mount(parent, plate, path, true) == null:
			return false
	return true


func card(parent, page, base):
	var path = "" if page.has("rows") else base.path_join(page.id + ".png")
	return mount(parent, page, path, false)


## Replace only the printed content. A dealt spread is already on the desk.
func spread(parent, plates, pages, base, prepared = null):
	for child in parent.get_children():
		if child != prepared:
			child.queue_free()
	if prepared != null:
		return true
	if not boards(parent, plates, base):
		return false
	for page in pages:
		if card(parent, page, base) == null:
			return false
	return true
