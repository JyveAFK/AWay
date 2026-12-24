extends SceneTree
## Checks the Ringworld: land all the way round with no holes, cells that meet, flying level round it, staying
## between the walls and below the roof, slowing down on the way there, the ridge and walkway at the foot of the walls, walls and roof that close all the way round, the world moving to keep you near the origin, the lakes' sheet at the right height, and
## the title page opening it. Run: godot --headless --path . -s tools/ring_test.gd

const _LONGEST: int = 120000 # Milliseconds.

var _failed: bool = false
var _way: WayRing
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
	while _way.is_loading() and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame


## Every place round the ring and across it must be covered by exactly one shown piece of land.
func _count_wrong_places() -> int:
	var wrong: int = 0
	var size: float = _way.settings.cell_size()
	var rows: int = _way.settings.cells_to_edge()
	for a: int in _way.settings.cells_around() * 8:
		for l: int in range(-rows * 8, rows * 8):
			var covers: int = 0
			var around: float = (float(a) + 0.5) / 8.0
			var along: float = (float(l) + 0.5) / 8.0
			var root_key: Vector3i = Vector3i(0, floori(around), floori(along))
			if _way._arch.has(root_key) and _way._arch[root_key].visible:
				covers += 1
			for level: int in _way.get_levels() + 1:
				var key: Vector3i = Vector3i(level, floori(around * float(1 << level)), floori(along * float(1 << level)))
				if _way._nodes.has(key) and _way._nodes[key].visible:
					covers += 1
			wrong += 1 if covers != 1 else 0
	print("   %d places of %.1f km looked at" % [_way.settings.cells_around() * 16 * rows * 8, size / 8000.0])
	return wrong


## The largest gap in metres between neighbouring cells of the same size, along the edge they share.
func _find_worst_seam() -> float:
	var worst: float = 0.0
	var n: int = _way.cell_resolution
	for key: Vector3i in _way._nodes:
		var beside: Vector3i = Vector3i(key.x, posmod(key.y + 1, _way.settings.cells_around() << key.x), key.z)
		if key.x < _way.get_levels() or not _way._nodes.has(beside):
			continue
		var one: PackedVector3Array = _way._nodes[key].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var other: PackedVector3Array = _way._nodes[beside].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for k: int in n + 1:
			var p: Vector3 = _way._nodes[key].transform * one[WayCellBuilder.edge_vertex(3, k, n)]
			var q: Vector3 = _way._nodes[beside].transform * other[WayCellBuilder.edge_vertex(2, k, n)]
			worst = maxf(worst, p.distance_to(q))
	return worst


func _run() -> void:
	var scene: Node = load("res://demo/ring.tscn").instantiate()
	scene.get_node("Loading").free()
	_way = scene.get_node("Way")
	_way.target_fps = 0
	_camera = scene.get_node("FlyCamera")
	root.add_child(scene)
	_camera.set_process(false)
	var began: int = Time.get_ticks_msec()
	await _wait()
	print("   everything made in %.1f s, %d cells near, %d in the arch" % [(Time.get_ticks_msec() - began) / 1000.0, _way.get_cell_count(), _way._arch.size()])
	_check(_way.is_arch_ready(), "the arch is finished")
	var half: float = _way.get_half_width()
	_check(absf(half * 2.0 - 50000.0) < 1000.0 and is_equal_approx(_way.get_radius(), 500000.0), "1,000 km across, with %.1f km of land from edge to edge" % (half / 500.0))
	_check(_count_wrong_places() == 0, "land everywhere once, all the way round")
	var seam: float = _find_worst_seam()
	_check(seam < 0.05, "the finest cells meet to within %.1f mm" % (seam * 1000.0))

	# A long flight straight ahead, at boost speed.
	var p: Vector3 = _camera.global_position
	var angle: float = _way.angle_of(p)
	var high: float = _way.get_radius() - _way.radius_of(p)
	var worst: float = 0.0
	var farthest: float = 0.0
	var tilt: float = 0.0
	for i: int in 1500:
		var ahead: Vector3 = _way.up_at(_camera.global_position)
		_camera.fly(Vector3(ahead.y, -ahead.x, 0.0) * 100.0, 1.0 / 60.0)
		_way._shift_origin(_camera)
		p = _camera.global_position
		worst = maxf(worst, absf(_way.get_radius() - _way.radius_of(p) - high))
		farthest = maxf(farthest, p.length())
		tilt = maxf(tilt, _camera.global_basis.x.angle_to(Vector3.BACK)) # Looking round the ring, the right-hand side is along it.
	var flown: float = angle_difference(angle, _way.angle_of(p)) * _way.get_radius()
	_check(absf(flown - 150000.0) < 1500.0, "flying ahead goes round the ring: %.1f km" % (flown / 1000.0))
	# Hills may push the camera up, but nothing may let it sink.
	_check(_way.get_altitude(p) > 0.0 and worst < 1500.0, "at much the same height: %.0f m off at most" % worst)
	_check(farthest < 15000.0, "never more than %.1f km from the scene's origin" % (farthest / 1000.0))
	_check(tilt < 0.01, "the view stays level")
	await _wait()
	_check(_count_wrong_places() == 0, "land everywhere once after the flight")

	# To the edges, the ground and all the way to the far side.
	for side: float in [-1.0, 1.0]:
		p = _way.keep_inside(_camera.global_position + Vector3(0.0, 0.0, side * 100000.0), 10.0)
		_check(absf(_way.get_along(p) - side * _way._most_along(10.0, _height(p))) < 1.0, "the edge of the land stops you, %.1f km from the middle" % (_way.get_along(p) / 1000.0))
	p = _way.keep_inside(_camera.global_position - _way.up_at(_camera.global_position) * 9000.0, 10.0)
	_check(absf(_way.get_radius() - _way.radius_of(p) - _way.get_surface_height(p) - 10.0) < 1.0, "the ground stops you")
	_test_limits()
	_test_foot()
	_test_walls(scene.get_node("Way/Walls"))
	_camera.global_position = _way.point(PI, _way.get_radius() - 3000.0, -_way.get_origin())
	await _wait()
	_check(_camera.global_position.length() < 15000.0 and absf(_way.get_radius() - _way.radius_of(_camera.global_position) - 3000.0) < 1.0, "on the far side the world has moved there")
	_check(_count_wrong_places() == 0, "land everywhere once over there, where the ring meets itself")

	# The lakes' sheet is where the land expects the water.
	var sheet: MeshInstance3D = _way.get_node("Water")._sheet
	var off: float = 0.0
	var points: PackedVector3Array = sheet.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i: int in range(0, points.size(), 7):
		off = maxf(off, absf(_way.get_radius() - _way.radius_of(sheet.global_transform * points[i]) - _way.settings.water_level))
	_check(off < 0.1, "the lakes are at the right height, to %.0f mm" % (off * 1000.0))
	scene.free()
	await _test_title()
	print("RING TEST %s" % ("FAILED" if _failed else "PASSED"))
	quit(1 if _failed else 0)


## How high above the tube wall a scene position is.
func _height(p: Vector3) -> float:
	return _way.get_radius() - _way.radius_of(p)


## Flies from the middle of the land, 1,500 m up, for some seconds at 2,400 m/s. Gives the heights or places along on the way.
func _fly(direction: Vector3, seconds: float, fps: int) -> Vector3:
	_camera.global_position = _way.point(0.3, _way.get_radius() - 1500.0, -_way.get_origin())
	for i: int in roundi(seconds * float(fps)):
		var up: Vector3 = _way.up_at(_camera.global_position)
		_camera.fly((up * direction.y + Vector3.BACK * direction.z) * 2400.0 / float(fps), 1.0 / float(fps))
	return _camera.global_position


func _test_limits() -> void:
	var walls: WayRingWalls = _way.get_node("Walls")
	var middle: Vector3 = _way.point(0.3, _way.get_radius(), -_way.get_origin())
	var roof: float = walls.get_roof_height()
	_check(_way.get_ceiling(middle) < roof - walls.rib_depth and _way.get_ceiling(middle) > roof - walls.rib_depth - 500.0, "the limit is just below the ribs of the roof")
	var early: float = _height(_fly(Vector3.UP, 2.0, 60))
	_check(absf(early - 6300.0) < 5.0, "climbing is at full speed well below the roof: %.0f m after 2 s" % early)
	var speeds: PackedFloat32Array = PackedFloat32Array()
	for seconds: float in [4.0, 5.0, 6.0, 8.0, 12.0]:
		speeds.append(_height(_fly(Vector3.UP, seconds + 0.1, 60)) - _height(_fly(Vector3.UP, seconds, 60)))
	var slower: bool = true
	for i: int in speeds.size() - 1:
		slower = slower and speeds[i + 1] < speeds[i]
	_check(slower and speeds[4] < 24.0, "then slower and slower: %.0f, %.0f, %.0f, %.0f and %.0f m in a tenth of a second" % [speeds[0], speeds[1], speeds[2], speeds[3], speeds[4]])
	var high: float = _height(_fly(Vector3.UP, 60.0, 60))
	_check(high <= _way.get_ceiling(middle) and high > _way.get_ceiling(middle) - 50.0, "a minute of climbing ends just below the roof, %.0f m up" % high)
	_check(absf(_height(_fly(Vector3.UP, 6.0, 20)) - _height(_fly(Vector3.UP, 6.0, 120))) < 5.0, "the same at 20 as at 120 frames a second")
	_camera.fly(-_way.up_at(_camera.global_position) * 100.0, 1.0 / 60.0)
	var top: float = _height(_fly(Vector3.UP, 20.0, 60))
	_camera.fly(-_way.up_at(_camera.global_position) * 100.0, 1.0 / 60.0)
	_check(absf(top - _height(_camera.global_position) - 100.0) < 1.0, "going back down is not slowed")
	for side: float in [-1.0, 1.0]:
		var along: float = _way.get_along(_fly(Vector3(0.0, 0.0, side), 60.0, 60)) * side
		var room: float = _way.get_half_width() - along
		_check(room > walls.rib_depth and room < walls.rib_depth + 500.0, "flying at a wall stops %.0f m from it" % room)
		var p: Vector3 = _fly(Vector3(0.0, 1.0, side * 0.7), 60.0, 60)
		_check(_height(p) <= _way.get_ceiling(p) and _height(p) > _way.get_surface_height(p) and _way.get_room(p) > 50.0, "flying up and sideways stays inside, %.0f m up" % _height(p))


## The ridge along the walls, the level walkway on it, and getting right up to the wall there.
func _test_foot() -> void:
	var s: WayRingSettings = _way.settings
	var walls: WayRingWalls = _way.get_node("Walls")
	var half: float = _way.get_half_width()
	var uneven: float = 0.0
	var steepest: float = 0.0
	var plants: float = 0.0
	var farms: float = 0.0
	for i: int in 400:
		var angle: float = TAU * float(i) / 400.0
		var wall: Vector2 = s.wall_point(angle * s.radius())
		var side: float = -1.0 if i % 2 == 0 else 1.0
		for share: float in [0.0, 0.5, 1.0]:
			uneven = maxf(uneven, absf(s.height(angle, side * (half - s.walkway_width * share)) - s.walkway_height))
		plants = maxf(plants, s.plant_share(side * (half - s.walkway_width)))
		farms = maxf(farms, s.settled_at(wall.x, wall.y, side * (half - s.ridge_width)))
		var last: float = s.walkway_height
		for k: int in range(1, 251): # Over the ridge and the rough ground, 10 m at a time.
			var h: float = s.height(angle, side * (half - float(k) * 10.0))
			steepest = maxf(steepest, absf(h - last) / 10.0)
			last = h
	_check(uneven < 0.05, "the walkway is level all the way round, to %.0f mm" % (uneven * 1000.0))
	_check(plants == 0.0 and farms == 0.0, "no trees on the walkway, no farms or towns on the ridge")
	_check(steepest < 2.5, "no cliffs between the land and the walkway: at most %.1f m up for each metre" % steepest)
	for side: float in [-1.0, 1.0]:
		for fps: int in [20, 60]:
			_camera.global_position = _way.point(0.3, _way.get_radius() - s.walkway_height - 20.0, side * (half - 1500.0) - _way.get_origin())
			for i: int in 10 * fps:
				_camera.fly(Vector3(0.0, 0.0, side * 300.0 / float(fps)), 1.0 / float(fps))
			var p: Vector3 = _camera.global_position
			var room: float = half - absf(_way.get_along(p))
			_check(room > 1.5 and room < 8.0 and absf(_height(p) - s.walkway_height - 20.0) < 30.0,
					"near the ground you get within %.1f m of the wall in 10 s, %.0f m above the walkway" % [room, _height(p) - s.walkway_height])
		# Straight up the wall from there: always clear of the ribs, and moving evenly.
		var jump: float = 0.0
		var least: float = INF
		for i: int in 60 * 60:
			var before: Vector3 = _camera.global_position
			_camera.fly(_way.up_at(before) * 5.0, 1.0 / 60.0)
			var p: Vector3 = _camera.global_position
			jump = maxf(jump, before.distance_to(p))
			least = minf(least, half - absf(_way.get_along(p)) - walls.rib_depth * _way.rib_share(_height(p)))
		_check(least > 1.5 and jump < 10.0, "climbing the wall from there eases you clear of the ribs, never nearer than %.1f m" % least)


## The pieces must meet, stand along the edges of the land, and reach from the ground to the roof.
func _test_walls(walls: WayRingWalls) -> void:
	var without_roof: int = walls._pieces[0].get_child_count()
	_check(not walls.roof and _way.get_ceiling(_camera.global_position) < INF, "the roof is off to begin with, and the limit stays")
	walls.roof = true
	walls.rebuild()
	var pieces: Array[Node3D] = walls._pieces
	var wide: float = float(WayRingWalls._RIBS) * walls._spacing
	var gap: float = 0.0
	for i: int in pieces.size():
		for up: float in [0.0, walls.wall_height, walls.get_roof_height()]:
			gap = maxf(gap, (pieces[i].transform * walls._at(wide, up, 20000.0)).distance_to(pieces[(i + 1) % pieces.size()].transform * walls._at(0.0, up, 20000.0)))
	_check(gap < 0.5, "the %d pieces of the walls and roof meet to within %.0f cm" % [pieces.size(), gap * 100.0])
	var low: float = INF
	var high: float = 0.0
	var off: float = 0.0
	for shown: MeshInstance3D in pieces[3].get_children():
		for point: Vector3 in shown.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = shown.global_transform * point
			low = minf(low, _height(p))
			high = maxf(high, _height(p))
			off = maxf(off, absf(_way.get_along(p)))
	_check(low < 0.0 and absf(high - walls.get_roof_height()) < 1.0 and absf(off - _way.get_half_width()) < 2.0, "they reach from the ground to %.0f m up, along the edges of the land" % high)
	_check(pieces[0].get_child_count() == without_roof + 2, "the roof can be put on")
	walls.roof = false
	walls.rebuild()


func _test_title() -> void:
	WayOptions.last_start.clear()
	var title: Control = load("res://demo/title.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await process_frame
	var world: OptionButton = title.get_node("%World")
	_check(world.item_count == 2 and world.selected == 0 and title.get_node("%SizeRow").visible, "the title page offers two worlds, and starts at the Way")
	world.select(1)
	world.item_selected.emit(1)
	_check(not title.get_node("%SizeRow").visible and not title.get_node("%EndCap").visible and title.get_node("%Clouds").is_visible_in_tree(), "the Ringworld hides what only the Way has")
	title.get_node("%Clouds").button_pressed = false
	title.get_node("%Trees").button_pressed = false
	title.get_node("%Seed").get_line_edit().text = "7" # Typed, without pressing Enter.
	title.start()
	var began: int = Time.get_ticks_msec()
	while (is_instance_valid(title) or paused) and Time.get_ticks_msec() - began < _LONGEST:
		await process_frame
	_check(current_scene.name == "Ringworld" and not paused, "Start opens it once it is made")
	_way = current_scene.get_node("Way")
	_check(_way.settings.seed == 7 and not _way.is_loading(), "with the seed picked, and everything made")
	_check(not _way.get_node("Clouds").enabled and _way.trees.get_placer() == null, "without the clouds and trees left out")
	var menu: CanvasLayer = current_scene.get_node("Menu")
	menu.open()
	_check(paused, "the menu pauses it")
	menu.back_to_title()
	for i: int in 5:
		await process_frame
	_check(current_scene.name == "Title" and current_scene.get_node("%World").selected == 1 and current_scene.get_node("%Seed").value == 7, "back at the title page, which remembers it")
	WayOptions.last_start.clear()
