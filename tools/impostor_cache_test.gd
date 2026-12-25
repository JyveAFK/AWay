extends SceneTree
## Checks the baked impostors kept on disk (WayTrees.cache_impostors, WayImpostorCache): a second start loads
## exactly what the first one baked, any change to a tree or the bake settings bakes again, and damaged files
## and blank renders are not used. Fails with an exit code. Needs a display (it renders).
## Run: godot --path . -s tools/impostor_cache_test.gd
## It warns that WayTrees is not under a WayWorld: only the baking is wanted here.

const FOLDER: String = "user://impostor_cache_test"

var _failed: bool = false


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _clear() -> void:
	for file: String in DirAccess.get_files_at(FOLDER):
		DirAccess.remove_absolute(FOLDER.path_join(file))


func _count() -> int:
	return DirAccess.get_files_at(FOLDER).size()


## Gives one tree its impostor as WayTrees does at the start.
func _start(kind: int, setting: String = "", value: Variant = null) -> Dictionary:
	var trees: WayTrees = WayTrees.new()
	trees.impostor_tile_size = 64 # Quicker than the usual size.
	trees._cache.folder = FOLDER
	if setting != "":
		trees.set(setting, value)
	root.add_child(trees)
	var began: int = Time.get_ticks_msec()
	await trees._bake(kind, WayTreeModels.make(kind))
	var out: Dictionary = {"ms": Time.get_ticks_msec() - began, "mesh": trees._far[kind], "material": trees._far_materials[kind]}
	trees.free()
	return out


func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.mesh == null or b.mesh == null or a.mesh.surface_get_arrays(0) != b.mesh.surface_get_arrays(0) or a.mesh.custom_aabb != b.mesh.custom_aabb:
		return false
	for uniform: Dictionary in (a.material as ShaderMaterial).shader.get_shader_uniform_list():
		var one: Variant = a.material.get_shader_parameter(uniform.name)
		var two: Variant = b.material.get_shader_parameter(uniform.name)
		if one is Texture2D and two is Texture2D:
			var x: Image = one.get_image()
			var y: Image = two.get_image()
			if x.get_size() != y.get_size() or x.get_format() != y.get_format() or x.has_mipmaps() != y.has_mipmaps() or x.get_data() != y.get_data():
				return false
		elif one != two:
			return false
	return true


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("WRONG: this test needs a display")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(FOLDER)
	_clear()
	await _test_starts()
	await _test_changes()
	await _test_bad_files()
	_test_keys()
	_clear()
	DirAccess.remove_absolute(FOLDER)
	print("IMPOSTOR CACHE TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


func _test_starts() -> void:
	for kind: int in 3:
		var first: Dictionary = await _start(kind)
		_check(first.mesh != null and _count() == kind + 1, "tree %d is baked and kept (%d ms)" % [kind, first.ms])
		var second: Dictionary = await _start(kind)
		_check(_same(first, second) and _count() == kind + 1, "the next start loads exactly the same (%d ms)" % second.ms)


func _test_changes() -> void:
	var changes: Dictionary = {
		"impostor_views": 6, "impostor_tile_size": 32, "impostor_layout": WayImpostor.Layout.TRIANGLES, "impostor_slices": 5,
		"impostor_triangles": 2, "impostor_collapse_empty": false, "impostor_blend": false, "impostor_normal_map": false}
	for setting: String in changes:
		var before: int = _count()
		var baked: Dictionary = await _start(WayTreePlacer.Kind.CONIFER, setting, changes[setting])
		var loaded: Dictionary = await _start(WayTreePlacer.Kind.CONIFER, setting, changes[setting])
		_check(_count() == before + 1 and _same(baked, loaded), "changing %s bakes again, once" % setting)
	_clear()
	await _start(WayTreePlacer.Kind.CONIFER, "cache_impostors", false)
	_check(_count() == 0, "with cache_impostors off nothing is kept")


func _test_bad_files() -> void:
	var good: Dictionary = await _start(WayTreePlacer.Kind.CONIFER)
	var path: String = FOLDER.path_join(DirAccess.get_files_at(FOLDER)[0])
	var whole: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var altered: PackedByteArray = whole.duplicate()
	altered[altered.size() - 50] ^= 255
	var damaged: Dictionary[String, PackedByteArray] = {
		"cut short": whole.slice(0, whole.size() - 100), "with one byte changed": altered, "that is empty": PackedByteArray()}
	for how: String in damaged:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(damaged[how])
		file.close()
		var mended: Dictionary = await _start(WayTreePlacer.Kind.CONIFER)
		_check(_same(good, mended) and FileAccess.get_file_as_bytes(path) == whole, "a file %s is baked again and replaced" % how)

	var cache: WayImpostorCache = WayImpostorCache.new()
	cache.folder = FOLDER
	var imp: WayImpostor = cache.load_impostor(path.get_file().get_basename())
	_clear()
	cache.max_mb = 0.0
	cache.save_impostor("one", imp)
	cache.save_impostor("two", imp)
	_check(DirAccess.get_files_at(FOLDER) == PackedStringArray(["two.bake"]), "over the size limit older files go, the newest stays")
	_clear()
	var atlas: Image = imp.atlas.get_image()
	atlas.clear_mipmaps()
	atlas.fill_rect(Rect2i(imp.tile_size * 3, imp.tile_size * 2, imp.tile_size, imp.tile_size), Color(0.0, 0.0, 0.0, 0.0))
	atlas.generate_mipmaps()
	imp.atlas = ImageTexture.create_from_image(atlas)
	cache.save_impostor("blank", imp)
	_check(_count() == 0, "a bake with a blank view is not kept")


func _test_keys() -> void:
	var cache: WayImpostorCache = WayImpostorCache.new()
	var picture: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	picture.fill(Color.OLIVE)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(picture)
	var mesh: SphereMesh = SphereMesh.new()
	mesh.material = material
	var keys: Array[String] = [cache.key(mesh, {})]
	var twin: SphereMesh = SphereMesh.new()
	twin.material = material.duplicate()
	_check(keys[0].length() == 64 and keys[0] == cache.key(twin, {}), "an equal tree has the same key")
	material.albedo_color = Color(1.0, 1.0, 0.99)
	keys.append(cache.key(mesh, {}))
	picture.set_pixel(3, 3, Color.RED)
	material.albedo_texture = ImageTexture.create_from_image(picture)
	keys.append(cache.key(mesh, {}))
	mesh.radius = 0.51
	keys.append(cache.key(mesh, {}))
	var different: bool = true
	for i: int in keys.size():
		different = different and keys.find(keys[i]) == i
	_check(different, "a new colour, texture pixel or shape each change the key")
	var own: ShaderMaterial = ShaderMaterial.new()
	own.shader = Shader.new()
	mesh.material = own
	_check(cache.key(mesh, {}).is_empty(), "a tree with its own shader is not kept")
