extends SceneTree
## Checks that the tree settings can be changed while running, in the Way, on the Ringworld and on Halcyon: the land is made
## again without a hole or anything drawn twice, trees are models as far as asked for and no cell keeps what it held before.
## Also that trees thin out evenly, without a ring, and are gone before the cells that lack them take over.
## Run: godot --headless --path . -s tools/tree_settings_test.gd

const Cover: GDScript = preload("res://tools/cover_check.gd")
const _LONGEST: int = 120000 # Milliseconds.

var _failed: bool = false
var _way: WayWorld
var _trees: WayTrees
var _camera: Camera3D


func _init() -> void:
	_run()


func _run() -> void:
	_check_thinning()
	_way = WayWorld.new()
	_way.settings = WaySettings.new()
	await _try_out("The Way")
	_way = WayRing.new()
	_way.view_distance = 40000.0
	_way.settings = WayRing.make_settings()
	await _try_out("The Ringworld")
	_way = WayWheel.new()
	_way.settings = WayWheel.make_settings()
	await _try_out("Halcyon")
	print("TREE SETTINGS TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


func _try_out(what: String) -> void:
	print(what)
	_camera = Camera3D.new()
	_way.end_cap = false
	_way.target_fps = 0
	_trees = WayTrees.new()
	_way.add_child(_trees)
	root.add_child(_way)
	root.add_child(_camera)
	_way.target = _camera
	while not _trees.is_ready:
		await process_frame
	var card: QuadMesh = QuadMesh.new()
	for kind: int in 3: # Nothing can be baked without a display, so any mesh stands in for the impostors.
		_trees._far[kind] = card
		_trees._far_materials[kind] = ShaderMaterial.new()
	_camera.position = _way.point(0.0, _way.get_radius() - maxf(_way.settings.height(0.0, 0.0), 0.0) - 250.0, 0.0)
	await _finish("to begin with")

	var made: int = _way.get_build_count()
	_trees.tree_variety = 0.3
	_trees.tree_grow_rate = 0.4
	_trees.model_distance = 130.0
	await _finish("small changes")
	_check(_way.get_build_count() == made, "nothing is made again for changes that need no other trees")

	var few: int = _count_trees()
	_trees.tree_detail_boost = 2
	await _finish("more trees further out")
	_check(_count_trees() > few, "%d trees are now %d" % [few, _count_trees()])
	_trees.model_distance = 900.0
	await _finish("models up to 900 m")
	_trees.tree_draw = WayTrees.TreeDraw.IMPOSTORS_ONLY
	await _finish("impostors only")
	_trees.tree_draw = WayTrees.TreeDraw.MODELS_ONLY
	await _finish("models only")
	_trees.tree_draw = WayTrees.TreeDraw.MODELS_THEN_IMPOSTORS
	_trees.tree_max_cell_size = 500.0
	_trees.tree_detail_boost = 1
	_trees.model_distance = 140.0
	for i: int in 25: # Then again while that is being made.
		await process_frame
	_trees.tree_max_cell_size = 1500.0
	await _finish("trees less far, and changed again halfway")
	_way.queue_free()
	_camera.queue_free()
	await process_frame


## Waits until everything is made, looking for faults in every frame, then looks at what the cells hold.
func _finish(what: String) -> void:
	var began: int = Time.get_ticks_msec()
	var wrong: int = 0
	await create_timer(0.4).timeout # Changes wait for a moment.
	while Time.get_ticks_msec() - began < _LONGEST:
		wrong += _count_faults()
		if not _way.is_loading() and _trees._change_wait <= 0.0 and _way._results.is_empty():
			break
		await process_frame
	wrong += _count_faults()
	_check(wrong == 0 and not _way.is_loading(), "%s: no land is missing or drawn twice (%.1f s)" % [what, (Time.get_ticks_msec() - began) / 1000.0])
	var old: int = 0
	var bare: int = 0
	var missing: int = 0
	var extra: int = 0
	var placer: WayTreePlacer = _trees.get_placer()
	for key: Vector3i in _way._nodes:
		var cell: MeshInstance3D = _way._nodes[key]
		old += int(_way._is_old(cell, key))
		if not cell.visible:
			continue
		var models: int = 0
		var far: int = 0
		for child: Node in cell.get_children():
			if child is MultiMeshInstance3D:
				if child.multimesh.mesh is QuadMesh:
					far += 1
				else:
					models += 1
		if not placer.plants(key.x):
			extra += models + far
		elif models + far > 0:
			var close: bool = _way._cell_distance(key) < _trees.model_distance
			match _trees.tree_draw:
				WayTrees.TreeDraw.MODELS_THEN_IMPOSTORS:
					missing += int(far == 0 or (close and models != far))
				WayTrees.TreeDraw.MODELS_ONLY:
					missing += int(models == 0)
					extra += far
				WayTrees.TreeDraw.IMPOSTORS_ONLY:
					missing += int(far == 0)
					extra += models
		else:
			bare += 1
	_check(old + missing + extra == 0, "   %d cells from before, %d without what they need, %d with too much (%d without trees)" % [old, missing, extra, bare])


func _count_trees() -> int:
	var count: int = 0
	for key: Vector3i in _way._nodes:
		if _way._nodes[key].visible:
			for child: Node in _way._nodes[key].get_children():
				if child is MultiMeshInstance3D and child.multimesh.mesh is QuadMesh:
					count += child.multimesh.instance_count
	return count


func _count_faults() -> int:
	if _way is not WayWheel:
		var faults: Vector3i = Cover.find_faults(_way)
		return faults.x + faults.y
	var area: float = 0.0 # Pieces that show, as a share of the wheel.
	for key: Vector3i in _way._nodes:
		if _way._nodes[key].visible:
			area += 1.0 / float(_way.settings.cells_around() << key.x)
	return int(area > 0.0 and not is_equal_approx(area, 1.0)) if _way._nodes.has_all(_way._base.keys()) else 0


## Mirrors tree_keep() and tree_thin() in way_tree_fade.gdshaderinc, for a density_distance of 1.
func _thin(m: float, rank: float) -> float:
	var keep: float = minf(1.0 / (m * m), 1.0)
	var finest: bool = rank > 0.25
	var r: float = lerpf(0.25, 0.6, (rank - 0.25) / 0.75) if finest else rank
	return 1.0 - smoothstep(0.6 if finest else 0.25, 1.0, r / keep)


func _check_thinning() -> void:
	var code: String = FileAccess.get_file_as_string("res://addons/way/shaders/way_tree_fade.gdshaderinc")
	_check(code.contains("return min(near * near, 1.0);") and code.contains("mix(0.25, 0.6, (rank - 0.25) / 0.75)")
			and code.contains("smoothstep(finest ? 0.6 : 0.25, 1.0, r / tree_keep(m))"), "the shader thins as this test does")
	var steepest: float = 0.0
	var late: int = 0
	var before: float = 1.0
	for step: int in range(1, 101): # From 1 to 2 times the distance.
		var m: float = 1.0 + step * 0.01
		var share: float = 0.0
		for i: int in 400:
			share += _thin(m, (i + 0.5) / 400.0) / 400.0
		steepest = maxf(steepest, before - share)
		before = share
	for i: int in range(101, 401): # These are not in the next coarser cell, which can show from here.
		late += int(_thin(2.0, i / 400.0) > 0.001)
	_check(steepest < 0.05 and late == 0, "trees thin out evenly: at most %.1f%% go within a hundredth of the distance, and %d are late" % [steepest * 100.0, late])


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok
