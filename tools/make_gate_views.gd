extends SceneTree
## Takes the pictures seen through the gates: demo/gate_views/ring_way.webp is the Ringworld all round from its first gate to the Way, and so
## on for each world and the two it has gates to, as six square views in one picture (see way_gate_views.gdshaderinc). Run it again after changing the look of a world, its seed or size. Needs a display:
## godot --path . -s tools/make_gate_views.gd
## Options, after --: --only=way, --only=ring or --only=wheel, --size=2048 for sharper pictures (1024 is usual).

const _FOLDER: String = "res://demo/gate_views"
# The way each view looks, and what is up in it.
const _VIEWS: Array[Array] = [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.UP, Vector3.BACK],
		[Vector3.DOWN, Vector3.FORWARD], [Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP]]


func _init() -> void:
	_run()


func _run() -> void:
	var size: int = 1024
	var worlds: Dictionary[String, String] = {"way": "res://demo/demo.tscn", "ring": "res://demo/ring.tscn", "wheel": "res://demo/wheel.tscn"}
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--size="):
			size = maxi(int(a.trim_prefix("--size=")), 64)
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	await process_frame
	DirAccess.make_dir_recursive_absolute(_FOLDER)
	for world: String in worlds:
		if only == "" or only == world:
			await _take(world, worlds[world], size)
	quit()


func _take(world: String, path: String, size: int) -> void:
	var scene: Node = load(path).instantiate()
	for child: String in ["Loading", "Autoplay", "GateTravel", "HUD"]:
		if scene.has_node(child):
			scene.get_node(child).free()
	var way: WayWorld = scene.get_node("Way")
	var gates: WayGates = way.get_node("Gates")
	gates.settings = gates.settings.duplicate()
	gates.settings.enabled = true
	gates.has_views = false # The plinth and the ring belong in the picture.
	way.target_fps = 0
	# In a window of its own size, whatever the screen's is.
	var frame: SubViewport = SubViewport.new()
	frame.size = Vector2i(size, size)
	frame.msaa_3d = root.msaa_3d
	frame.own_world_3d = true
	frame.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(frame)
	frame.add_child(scene)
	var camera: Camera3D = scene.get_node("FlyCamera")
	camera.set_process(false)
	camera.set_process_unhandled_input(false)
	camera.fov = 90.0
	gates.set_process(false)
	for number: int in gates.leads_to.size():
		var picture: Image = Image.create_empty(size * 3, size * 2, false, Image.FORMAT_RGB8)
		for i: int in _VIEWS.size():
			var turn: Basis = Basis.looking_at(_VIEWS[i][0], _VIEWS[i][1])
			camera.global_transform = gates.get_gate_transform(number) * Transform3D(turn, Vector3.ZERO)
			camera.fit_near()
			RenderingServer.render_loop_enabled = way.trees == null or not way.trees.is_ready # Only the trees need it, until all is built.
			await _wait_for(way)
			RenderingServer.render_loop_enabled = true
			camera.global_transform = gates.get_gate_transform(number) * Transform3D(turn, Vector3.ZERO) # The world may have moved.
			for k: int in 20: # The clouds smooth out.
				await process_frame
			var image: Image = frame.get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			picture.blit_rect(image, Rect2i(0, 0, size, size), Vector2i(i % 3, floori(float(i) / 3.0)) * size)
			print("%s to %s: view %d of 6" % [world, gates.where_to(number), i + 1])
		var file: String = "%s/%s_%s.webp" % [_FOLDER, world, gates.where_to(number)]
		print("saved %s: %s" % [file, error_string(picture.save_webp(file, true, 0.9))])
	frame.queue_free()
	await process_frame


func _wait_for(way: WayWorld) -> void:
	for i: int in 4:
		await process_frame
	while way.is_loading() or (way.trees != null and not way.trees.is_ready) or _is_building(way):
		await process_frame
		if way.trees != null and way.trees.is_ready:
			RenderingServer.render_loop_enabled = false


func _is_building(way: WayWorld) -> bool:
	for child: Node in way.get_children():
		if (child is WayTowns or child is WayWheelHomes) and child.is_loading():
			return true
	return false
