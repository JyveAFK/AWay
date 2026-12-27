extends SceneTree
## Checks your own models (ModelOverride): makes a throwaway models folder in user:// with simple
## stand-ins, and checks that each takes the placeholder's place at the right size, with its textures in
## the Way's shader. Puts this machine's ModelOverride settings back afterwards.
## Run: godot --headless --path . -s tools/models_test.gd
## Add "-- --keep" to leave the stand-ins in use, to look at them in the demo. Run it again without to go back.

const _FOLDER: String = "user://way_models_test"

var _failed: bool = false
var _way: WayWorld


func _init() -> void:
	_run.call_deferred()


func _check(what: String, passed: bool) -> void:
	print("%s: %s" % ["ok" if passed else "WRONG", what])
	_failed = _failed or not passed


func _run() -> void:
	var was_on: bool = ModelOverride.is_enabled()
	var was_other: bool = ModelOverride.is_using_other_folder()
	var was_folder: String = ModelOverride.get_other_folder()
	if was_folder == _FOLDER: # Left by --keep.
		was_other = false
		was_folder = ""
	_clear(_FOLDER)
	ModelOverride.set_enabled(true)
	ModelOverride.set_other_folder(true, _FOLDER)
	ModelOverride.make_folders()

	_test_ids()
	_check("no models: the placeholders stay", WayModels.new().buildings("town/cottage", true).is_empty() and WayModels.mesh("tree/palm") == null)
	_make_models()
	ModelOverride.reload()
	_test_join()
	_test_materials()
	await _test_world()
	await _test_wheel()
	await _test_gate()

	if OS.get_cmdline_user_args().has("--keep"):
		print("The stand-ins stay in use, from ", ProjectSettings.globalize_path(_FOLDER))
	else:
		ModelOverride.set_enabled(was_on)
		ModelOverride.set_other_folder(was_other, was_folder)
		_clear(_FOLDER)
	print("MODELS TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


# ---------------------------------------------------------------- checks

func _test_ids() -> void:
	var listed: Dictionary = ModelOverride.get_registered_placeholders()
	listed.merge(ModelSlotScanner.scan())
	var missing: Array[String] = []
	for id: String in WayModels.TOWN_IDS + WayModels.TREE_IDS + WayWheelShapes.IDS + (["glider", "city", "end_cap", "gate"] as Array[String]):
		if not listed.has(id):
			missing.append(id)
	_check("the Models dock lists every id %s" % [missing], missing.is_empty())


func _test_join() -> void:
	var cottage: ArrayMesh = WayModels.mesh("town/cottage")
	var room: AABB = cottage.get_aabb()
	_check("the cottage's three parts are one mesh, %s m" % room.size, cottage.get_surface_count() == 2
			and room.position.is_equal_approx(Vector3(-4.5, 0.0, -3.5)) and is_equal_approx(room.end.y, 6.0))
	var inside_out: int = 0
	for i: int in cottage.get_surface_count():
		var arrays: Array = cottage.surface_get_arrays(i)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t: int in range(0, index.size(), 3):
			var face: Vector3 = (points[index[t + 2]] - points[index[t]]).cross(points[index[t + 1]] - points[index[t]])
			if face.dot(arrays[Mesh.ARRAY_NORMAL][index[t]]) < 0.0:
				inside_out += 1
	_check("no triangle is inside out, mirrored parts too (%d)" % inside_out, inside_out == 0)


func _test_materials() -> void:
	var models: WayModels = WayModels.new()
	models.use_spare(null)
	var made: Array[Mesh] = models.buildings("town/cottage", true)
	_check("two cottages found, and the gap in the numbers skipped", made.size() == 2)
	var walls: ShaderMaterial = made[0].surface_get_material(0)
	_check("textures are carried over", walls != null and walls.get_shader_parameter("albedo_texture") is Texture2D
			and walls.get_shader_parameter("normal_texture") is Texture2D and walls.get_shader_parameter("roughness_texture") is Texture2D
			and walls.get_shader_parameter("emission_texture") is Texture2D and walls.get_shader_parameter("emission_color") == Color.WHITE)
	_check("roughness is read from the green channel, as glTF has it", walls.get_shader_parameter("roughness_channel") == Vector4(0, 1, 0, 0))
	var roof: ShaderMaterial = made[0].surface_get_material(1)
	_check("a plain surface keeps its colour", roof.get_shader_parameter("albedo_texture") == null
			and (roof.get_shader_parameter("albedo_color") as Color).is_equal_approx(Color(0.6, 0.2, 0.15)))

	var ready_made: ShaderMaterial = (load("res://addons/way/materials/way_building.tres") as ShaderMaterial).duplicate()
	ready_made.set_shader_parameter("albedo_texture", _picture(Color.WHITE, Color.BLACK))
	DirAccess.make_dir_recursive_absolute(_FOLDER + "/materials")
	ResourceSaver.save(ready_made, _FOLDER + "/materials/building.tres")
	models = WayModels.new()
	models.use_spare(null)
	made = models.buildings("town/cottage", false)
	_check("your building material goes on plain surfaces only", made[0].surface_get_material(1).resource_path.ends_with("building.tres")
			and made[0].surface_get_material(0).resource_path == "")
	DirAccess.remove_absolute(_FOLDER + "/materials/building.tres")


## In the smallest Halcyon, where even a large opening is less than the 300 m that a gate is made for.
func _test_gate() -> void:
	var settings: WayGateSettings = load("res://demo/gates.tres")
	settings.enabled = true
	settings.opening = 300.0
	var scene: Node = load("res://demo/wheel.tscn").instantiate()
	scene.get_node("Loading").free()
	var way: WayWorld = scene.get_node("Way")
	way.settings = way.settings.duplicate()
	way.settings.width = 4000.0
	root.add_child(scene)
	await process_frame
	var own: Node3D = way.gates._gates[0].get_child(0)
	var parts: Array[Node] = own.find_children("*", "MeshInstance3D", true, false)
	_check("your gate stands there, scaled to the opening (%.2f)" % own.scale.x, parts.size() == 2 and is_equal_approx(own.scale.x, way.gates.get_opening() / 300.0) and own.scale.x < 0.9)
	_check("with the Way's light and haze", parts[0].get_surface_override_material(0) in way.get_materials())
	_check("and it is solid", not way.gates._solid.is_empty())
	scene.free()
	settings.enabled = false
	settings.opening = 30.0
	await process_frame


func _test_world() -> void:
	var scene: Node = load("res://demo/demo.tscn").instantiate()
	scene.get_node("Loading").free()
	scene.get_node("Autoplay").free()
	_way = scene.get_node("Way")
	_way.max_lod = 0
	_way.view_distance = 8000.0
	scene.get_node("Way/Clouds").free()
	root.add_child(scene)
	while not _way.trees.is_ready:
		await process_frame

	var towns: WayTowns = _way.towns
	var library: Array[Array] = towns.get_library()
	_check("towns have your 2 cottages, and the built-in houses", library[0].size() == 2 and library[1].size() == 4)
	var end: int = Time.get_ticks_msec() + 60000
	while towns.is_loading() and Time.get_ticks_msec() < end:
		await process_frame
	var yours: int = 0
	var wrong: int = 0
	for thing: MultiMeshInstance3D in towns.find_children("*", "MultiMeshInstance3D", true, false):
		if thing.multimesh.mesh in library[0]:
			yours += 1
			wrong += 1 if thing.material_override != null else 0
		elif thing.material_override == null:
			wrong += 1
	_check("%d groups of your cottages, each kind with its own materials" % yours, wrong == 0)
	var lit: ShaderMaterial = (library[0][0] as Mesh).surface_get_material(0)
	_check("they get the Way's light and haze", lit.get_shader_parameter("way_radius") == _way.get_radius())

	var conifer: Mesh = _way.trees._models[WayTreePlacer.Kind.CONIFER]
	_check("your 12 m conifer is 1 unit tall, on the ground", is_equal_approx(conifer.get_aabb().size.y, 1.0) and absf(conifer.get_aabb().position.y) < 0.001)

	var city: WayCity = _way.city
	for size: float in [1000.0, 2500.0]:
		city.size = size
		var widest: float = 0.0
		for p: Vector3 in city.get_solid_faces():
			widest = maxf(widest, 2.0 * maxf(absf(p.x), absf(p.y)))
		_check("your city is %.0f m across at size %.0f, and solid" % [widest, size], absf(widest - size) < 1.0)
	var part: MeshInstance3D = city.find_children("*", "MeshInstance3D", true, false)[0]
	var skin: ShaderMaterial = part.get_surface_override_material(0) as ShaderMaterial
	_check("the city's materials get the Way's light and haze", skin != null and skin.get_shader_parameter("way_radius") == _way.get_radius())

	var cap: WayEndCap = scene.get_node("Way/EndCap")
	var ring: Node3D = cap._cap
	_check("your end cap is in place of the built-in one, scaled to the Way", ring != null and not cap.is_loading()
			and absf(WayModels.reach(ring) - _way.get_radius()) < 1.0)

	var glider: Node = scene.get_node("Glider")
	_check("your glider, with the turn from the Models dock", glider._looks.get_meta("model_override_id") == "glider"
			and is_equal_approx(absf(glider._looks.rotation_degrees.y), 180.0))
	scene.free()


func _test_wheel() -> void:
	var scene: Node = load("res://demo/wheel.tscn").instantiate()
	scene.get_node("Loading").free()
	var homes: WayWheelHomes = scene.get_node("Way/Homes")
	for part: String in ["Trees", "Clouds"]:
		scene.get_node("Way").get_node(part).free()
	root.add_child(scene)
	var end: int = Time.get_ticks_msec() + 60000
	while homes.is_loading() and Time.get_ticks_msec() < end:
		await process_frame
	var villas: Array = homes.get_library()[WayWheelShapes.Kind.VILLA]
	var bridge: Mesh = homes.get_library()[WayWheelShapes.Kind.BRIDGE][0].mesh
	var yours: int = 0
	var wrong: int = 0
	for thing: MultiMeshInstance3D in homes.find_children("*", "MultiMeshInstance3D", true, false):
		var is_yours: bool = thing.multimesh.mesh == villas[0].mesh or thing.multimesh.mesh == bridge
		yours += int(is_yours)
		wrong += int(is_yours == (thing.material_override != null))
	_check("%d groups of your villas and bridges in the wheel station, with their own materials" % yours, villas.size() == 1 and yours > 10 and wrong == 0)
	var lit: ShaderMaterial = bridge.surface_get_material(0)
	_check("a bridge of yours is stretched to reach both banks, and gets the light there", homes._find_bridge(200.0) == 0 and is_equal_approx(homes._bridges[0], 30.0)
			and lit.get_shader_parameter("way_radius") == homes._wheel.get_radius())
	scene.free()


# ---------------------------------------------------------------- stand-ins

func _make_models() -> void:
	var walls: StandardMaterial3D = StandardMaterial3D.new()
	walls.albedo_texture = _bricks()
	walls.normal_enabled = true
	walls.normal_texture = _bumps()
	walls.roughness_texture = _picture(Color(0, 1, 0), Color(0, 0.3, 0))
	walls.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	walls.metallic_texture = walls.roughness_texture # glTF keeps the two in one file.
	walls.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	walls.emission_enabled = true
	walls.emission = Color.WHITE
	walls.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	walls.emission_texture = _windows()
	var roof: StandardMaterial3D = StandardMaterial3D.new()
	roof.albedo_color = Color(0.6, 0.2, 0.15)
	for number: int in [1, 3]:
		var cottage: Node3D = Node3D.new()
		var tall: float = 4.0 if number == 1 else 7.0
		_box(cottage, Vector3(9.0, tall, 7.0), Vector3(0.0, tall * 0.5, 0.0), walls)
		var prism: PrismMesh = PrismMesh.new()
		for side: float in [-1.0, 1.0]: # Two halves, one of them mirrored.
			prism.size = Vector3(7.0, 2.0, 4.5)
			_part(cottage, prism, Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(Vector3(1.0, 1.0, side)), Vector3(side * 2.25, tall + 1.0, 0.0)), roof)
		_save_glb(cottage, "town/cottage" if number == 1 else "town/cottage_%d" % number)

	var villa: Node3D = Node3D.new()
	_box(villa, Vector3(14.0, 6.0, 10.0), Vector3(0.0, 3.0, 0.0), walls)
	_save_glb(villa, "wheel/villa")
	var bridge: Node3D = Node3D.new()
	_box(bridge, Vector3(5.0, 1.0, 30.0), Vector3(0.0, 0.5, 0.0), roof)
	_save_glb(bridge, "wheel/bridge")

	var tree: Node3D = Node3D.new()
	var leaves: StandardMaterial3D = StandardMaterial3D.new()
	leaves.albedo_color = Color(0.1, 0.35, 0.3)
	_box(tree, Vector3(0.6, 4.0, 0.6), Vector3(0.0, 2.0, 0.0), roof)
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 2.5
	cone.height = 9.0
	cone.radial_segments = 10
	_part(tree, cone, Transform3D(Basis.IDENTITY, Vector3(0.0, 7.5, 0.0)), leaves)
	_save_glb(tree, "tree/conifer")

	var city: Node3D = Node3D.new()
	_box(city, Vector3(40.0, 40.0, 60.0), Vector3.ZERO, walls)
	_box(city, Vector3(8.0, 100.0, 8.0), Vector3.ZERO, walls)
	_box(city, Vector3(100.0, 8.0, 8.0), Vector3.ZERO, walls)
	_save_glb(city, "city")

	var cap: Node3D = Node3D.new()
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = 900.0
	ring.outer_radius = 5000.0
	_part(cap, ring, Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.0, 0.1, 1.0)), Vector3.ZERO), roof)
	_save_glb(cap, "end_cap")

	var gate: Node3D = Node3D.new()
	_box(gate, Vector3(20.0, 300.0, 20.0), Vector3(-170.0, 0.0, 0.0), roof)
	_box(gate, Vector3(20.0, 300.0, 20.0), Vector3(170.0, 0.0, 0.0), roof)
	_save_glb(gate, "gate")

	var glider: Node3D = Node3D.new()
	_box(glider, Vector3(10.0, 0.2, 2.0), Vector3(0.0, 1.8, 0.0), roof)
	_box(glider, Vector3(0.5, 0.5, 1.8), Vector3(0.0, 1.0, 0.0), leaves)
	_save_glb(glider, "glider")
	ModelOverride.set_entry("glider", {"rotation": Vector3(0.0, 180.0, 0.0)})


func _box(to: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	_part(to, box, Transform3D(Basis.IDENTITY, at), material)


func _part(to: Node3D, shape: PrimitiveMesh, place: Transform3D, material: Material) -> void:
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, shape.get_mesh_arrays())
	mesh.surface_set_material(0, material)
	var part: MeshInstance3D = MeshInstance3D.new()
	part.mesh = mesh
	part.transform = place
	to.add_child(part)
	part.owner = to


func _save_glb(model: Node3D, id: String) -> void:
	var path: String = "%s/scenes/%s.glb" % [_FOLDER, id]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: GLTFDocument = GLTFDocument.new()
	var state: GLTFState = GLTFState.new()
	var error: Error = file.append_from_scene(model, state)
	if error == OK:
		error = file.write_to_filesystem(state, path)
	_check("made a stand-in for %s" % id, error == OK)
	model.free()


## Squares of two colours.
func _picture(a: Color, b: Color) -> ImageTexture:
	var image: Image = Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	for y: int in 64:
		for x: int in 64:
			@warning_ignore("integer_division")
			image.set_pixel(x, y, a if (x / 8 + y / 8) % 2 == 0 else b)
	return _texture(image)


func _bricks() -> ImageTexture:
	var image: Image = Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	for y: int in 256:
		for x: int in 256:
			@warning_ignore("integer_division")
			var joint: bool = y % 8 == 0 or (x + (y / 8 % 2) * 8) % 16 == 0
			@warning_ignore("integer_division")
			image.set_pixel(x, y, Color(0.75, 0.7, 0.62) if joint else Color(0.62, 0.36, 0.26).lightened(WayHash.unit((x + (y / 8 % 2) * 8) / 16, y / 8, 1) * 0.25))
	return _texture(image)


func _bumps() -> ImageTexture:
	var heights: Image = Image.create_empty(256, 256, false, Image.FORMAT_RGBA8)
	for y: int in 256:
		for x: int in 256:
			@warning_ignore("integer_division")
			heights.set_pixel(x, y, Color.BLACK if y % 8 == 0 or (x + (y / 8 % 2) * 8) % 16 == 0 else Color.WHITE)
	heights.bump_map_to_normal_map(2.0)
	return _texture(heights)


func _windows() -> ImageTexture:
	var image: Image = Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	for y: int in 256:
		for x: int in 256:
			if x % 42 > 14 and x % 42 < 30 and y % 64 > 20 and y % 64 < 44:
				image.set_pixel(x, y, Color(1.0, 0.8, 0.45))
	return _texture(image)


func _texture(image: Image) -> ImageTexture:
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _clear(folder: String) -> void:
	for sub: String in DirAccess.get_directories_at(folder) if DirAccess.dir_exists_absolute(folder) else PackedStringArray():
		_clear(folder.path_join(sub))
	if DirAccess.dir_exists_absolute(folder):
		for file: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
