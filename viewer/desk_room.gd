extends Node3D
## Room geometry and lighting. Interactive objects belong to the desk, outside this node.


func build(cam):
	var room_model = load("res://room.glb").instantiate()
	add_child(room_model)
	# Keep the window clear of the archive even in the overhead perspective.
	for part_mesh in room_model.find_children("*", "MeshInstance3D", true, false):
		if (
			part_mesh.name in ["Side_001", "Window_001"]
			or (part_mesh.name.begins_with("Slats") and part_mesh.global_position.x > 9.)
		):
			part_mesh.global_position.x += 3.8
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("14232a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("eee6dc")
	env.ambient_light_energy = 0.53
	cam.environment = env
	var sun = DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-58, -30, 0)
	sun.light_energy = .78
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30
	for x in [-6, 6]:
		var light = OmniLight3D.new()
		add_child(light)
		light.position = Vector3(x, 1.42, -3.47)
		light.light_color = Color("ffcc83")
		light.light_energy = 1.3
		light.omni_range = 4
