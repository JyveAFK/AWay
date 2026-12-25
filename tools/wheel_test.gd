extends SceneTree
## Checks Halcyon, the wheel station, in all four sizes: land once and without gaps all the way round, also while it is being made, the end meeting the start, what is
## drawn where it says it is, up towards the hub, level flight round it, walls, roof and river keeping you inside, and
## the title page opening it. Run: godot --headless --path . -s tools/wheel_test.gd   Options, after --: --width=16 for only that many kilometres across.

const _LONGEST: int = 60000 # Milliseconds.

var _failed: bool = false
var _wheel: WayWheel
var _camera: Camera3D


func _init() -> void:
	_run()


func _check(ok: bool, what: String) -> void:
	print("%s: %s" % ["ok" if ok else "WRONG", what])
	_failed = _failed or not ok


func _wait() -> void:
	var began: int = Time.get_ticks_msec()
	for i: int in 3:
		await process_frame
	while _wheel.is_loading() and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame


## Shown pieces in order must follow each other all the way round. Returns how many places are bare or drawn twice.
func _count_faults() -> int:
	var places: Array[Vector2] = []
	for key: Vector3i in _wheel._nodes:
		if _wheel._nodes[key].visible:
			places.append(Vector2(key.y, key.y + 1) / float(_wheel.settings.cells_around() << key.x))
	places.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var faults: int = 0
	var at: float = 0.0
	for place: Vector2 in places:
		faults += int(absf(place.x - at) > 1e-6)
		at = place.y
	return faults + int(absf(at - 1.0) > 1e-6)


## The largest gap in metres where shown pieces meet, over all points of their shared cuts.
func _find_worst_seam() -> float:
	var ends: Array = [{}, {}] # Place round the wheel -> points there, for where pieces begin and where they end.
	for key: Vector3i in _wheel._nodes:
		var cell: MeshInstance3D = _wheel._nodes[key]
		if not cell.visible:
			continue
		for surface: int in 3:
			var points: PackedVector3Array = cell.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			@warning_ignore("integer_division")
			var wide: int = points.size() / (_wheel.piece_cuts + 1)
			var finest: int = _wheel.settings.cells_around() << _wheel.get_levels()
			for end: int in 2:
				var place: int = ((key.y + end) << (_wheel.get_levels() - key.x)) % finest
				var part: PackedVector3Array = points.slice(0, wide) if end == 0 else points.slice(points.size() - wide)
				ends[end][Vector2i(place, surface)] = cell.transform * part
	var worst: float = 0.0
	for at: Vector2i in ends[0]:
		if not ends[1].has(at) or ends[1][at].size() != ends[0][at].size():
			return INF
		for i: int in ends[0][at].size():
			worst = maxf(worst, ends[0][at][i].distance_to(ends[1][at][i]))
	return worst


## The largest difference in metres between the points of the land and get_height() there.
func _find_worst_height() -> float:
	var worst: float = 0.0
	for key: Vector3i in _wheel._nodes:
		if not _wheel._nodes[key].visible or key.x < _wheel.get_levels():
			continue
		var points: PackedVector3Array = _wheel._nodes[key].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i: int in range(0, points.size(), 7):
			var p: Vector3 = _wheel._nodes[key].transform * points[i]
			# At the edge of a step either height is right, so a point 5 cm to one side may fit better.
			var off: float = INF
			for side: float in [-0.05, 0.0, 0.05]:
				off = minf(off, absf(_wheel.get_radius() - _wheel.radius_of(p) - _wheel.get_height(p + Vector3(0.0, 0.0, side))))
			worst = maxf(worst, off)
	return worst


func _try_size(kilometres: float) -> void:
	print("-- %.0f km across" % kilometres)
	var scene: Node = load("res://demo/wheel.tscn").instantiate()
	scene.get_node("Loading").free()
	_wheel = scene.get_node("Way")
	_wheel.settings = _wheel.settings.duplicate()
	_wheel.settings.width = kilometres * 1000.0
	_wheel.target_fps = 0
	_camera = scene.get_node("FlyCamera")
	root.add_child(scene)
	_camera.set_process(false)
	var s: WayWheelSettings = _wheel.settings
	var began: int = Time.get_ticks_msec()
	await _wait()
	print("   everything made in %.1f s, %d pieces" % [(Time.get_ticks_msec() - began) / 1000.0, _wheel.get_cell_count()])
	_check(not _wheel.is_loading() and _count_faults() == 0, "land everywhere once, all the way round")
	var seam: float = _find_worst_seam()
	_check(seam < 0.02, "all pieces meet, and the end meets the start, to within %.1f mm" % (seam * 1000.0))
	var off: float = _find_worst_height()
	_check(off < 0.1, "the land is drawn where it says it is, to within %.0f mm" % (off * 1000.0))
	_check(absf(s.land_at(-0.001, -s.radius(), 300.0) - s.land_at(0.001, -s.radius(), 300.0)) < 0.05, "heights meet at the join")
	print("   land %.2f km wide, river %.0f m, top terrace %.0f m up, %d and %d terraces" % [s.get_foot() / 500.0, s.river_half_width * s.get_section_scale() * 2.0,
		s.get_top_terrace(), WayWheelProfile.count_terraces(s, 0), WayWheelProfile.count_terraces(s, 1)])

	# Up, and flying level all the way round, at 45 places.
	var high: float = s.get_section() * 0.6
	var turned: float = 0.0
	var bare: int = 0
	var level: float = 0.0
	var leaning: float = 1.0 # How well up points at the hub, and the camera's own up with it.
	_camera.global_position = _wheel.point(0.0, _wheel.get_radius() - high, 0.0)
	_camera.global_basis = Basis.from_euler(Vector3(0.0, -PI * 0.5, 0.0))
	while turned < TAU:
		var up: Vector3 = _wheel.up_at(_camera.global_position)
		var on: float = TAU / 360.0 * (_wheel.get_radius() - high)
		_camera.fly(-_camera.global_basis.z * on, 0.1)
		turned += TAU / 360.0
		leaning = minf(leaning, minf(up.dot((_wheel.get_hub() - _camera.global_position).normalized()), _camera.global_basis.y.dot(_wheel.up_at(_camera.global_position))))
		level = maxf(level, absf(_wheel.get_radius() - _wheel.radius_of(_camera.global_position) - high))
		if roundi(turned / TAU * 360.0) % 8 == 0:
			await process_frame # Not waiting for the pieces: there must be land meanwhile.
			await process_frame
			bare += _count_faults()
	_check(level < 1.0, "flying level all the way round keeps its height to within %.2f m" % level)
	_check(leaning > 0.995, "up is towards the hub everywhere, for the camera too (%.4f)" % leaning)
	_check(bare == 0, "no gaps while the land is being made")

	# Trying to get out, everywhere across the land and at every height.
	for roof: bool in [false, true]:
		var node: WayWheelRoof = _wheel.get_node("Roof")
		node.roof = roof
		node.rebuild()
		var out: int = 0
		var highest: float = 0.0
		for a: int in 12:
			for i: int in 21:
				for j: int in 30:
					var up: float = lerpf(-60.0, s.radius() - 1.0, float(j) / 29.0) if not roof else lerpf(-60.0, s.get_rim() * 3.0, float(j) / 29.0)
					var p: Vector3 = _wheel.keep_inside(_wheel.point(TAU * float(a) / 12.0, _wheel.get_radius() - up, lerpf(-1.5, 1.5, float(i) / 20.0) * s.get_half_width()), 3.0)
					var h: float = _wheel.get_radius() - _wheel.radius_of(p)
					highest = maxf(highest, h)
					out += int(absf(p.z) > s.wall_at(maxf(h, s.get_top_terrace())) or h < _wheel.get_surface_height(p) + 2.9 or h > _wheel.get_ceiling(p))
		_check(out == 0, "%s: always inside the walls, above land and river, highest %.0f m" % ["with the roof" if roof else "open", highest])
		_check(highest < s.get_rim() + node.get_rise() if roof else highest > s.radius() - 10.0, "the roof stops you" if roof else "you can get to the hub")
	scene.free()


func _try_title() -> void:
	WayOptions.last_start.clear()
	var title: Control = load("res://demo/title.tscn").instantiate()
	root.add_child(title)
	title.get_node("%World").select(2)
	title.get_node("%World").item_selected.emit(2)
	title.get_node("%Size").select(2)
	title.get_node("%Size").item_selected.emit(2)
	title.get_node("%Roof").button_pressed = true
	title.get_node("%Seed").get_line_edit().text = "5" # Typed, without pressing Enter.
	title.start()
	var began: int = Time.get_ticks_msec()
	while (current_scene == null or root.get_children().any(func(n: Node) -> bool: return n is WayLoadingScreen)) and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
	var wheel: WayWheel = current_scene.get_node("Way") as WayWheel if current_scene != null else null
	if wheel != null:
		print("   %.0f m across, seed %d, roof %s" % [wheel.settings.width, wheel.settings.seed, wheel.get_node("Roof").roof])
	_check(wheel != null and wheel.settings.width == 16000.0 and wheel.settings.seed == 5 and wheel.get_node("Roof").roof, "the title page opens it with the size, seed and roof picked")
	if wheel != null:
		var camera: Camera3D = current_scene.get_node("FlyCamera")
		_check(wheel.get_altitude(camera.global_position) > 50.0 and wheel.get_room(camera.global_position) > 20.0, "the camera starts in the air, %.0f m up" % wheel.get_altitude(camera.global_position))
		_check(not paused and not wheel.is_loading(), "the loading screen went when it was ready")
		# The keys for what is not there yet must do no harm.
		for key: Key in [KEY_F, KEY_L, KEY_K, KEY_M, KEY_F3]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = key
			event.pressed = true
			root.push_input(event)
			await process_frame
			await process_frame
		_check(not camera.is_walking() and not camera.is_gliding(), "walking and gliding wait for later")
		var menu: Node = current_scene.get_node("Menu")
		menu.open()
		menu.back_to_title()
		for i: int in 5:
			await process_frame
		_check(current_scene != null and current_scene.get_node("%World").selected == 2 and current_scene.get_node("%Size").selected == 2 and current_scene.get_node("%Roof").button_pressed, "back on the title page, it is as you left it")


func _run() -> void:
	var sizes: Array[float] = [4.0, 8.0, 16.0, 32.0]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--width="):
			sizes = [float(a.trim_prefix("--width="))]
	for size: float in sizes:
		await _try_size(size)
	await _try_title()
	print("FAILED" if _failed else "all ok")
	quit(1 if _failed else 0)
